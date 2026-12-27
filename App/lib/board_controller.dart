import 'dart:async';

import 'package:flutter/foundation.dart';

import 'board_link.dart';
import 'door_event.dart';
import 'format.dart';
import 'protocol.dart';
import 'storage.dart';

/// One line in the Messages screen (sent or received).
class TrafficLine {
  TrafficLine({required this.sent, required this.text}) : time = DateTime.now();

  final bool sent;
  final String text;
  final DateTime time;
}

/// Something the screen must tell the user (a pop-up or a short message).
class AppAlert {
  const AppAlert(
    this.message, {
    this.isTemperature = false,
    this.isVibration = false,
  });

  final String message;

  /// true for the temperature alarm (shown as a pop-up with vibration).
  final bool isTemperature;

  /// true for a knock or a shake (short message, and the phone vibrates).
  final bool isVibration;
}

/// The brain of the app. It keeps what we know about the board, turns
/// button presses into commands, and turns the board's lines into state.
/// Screens listen to it (ChangeNotifier) and rebuild when it changes.
class BoardController extends ChangeNotifier {
  BoardController(
    this._storage, {
    this.replyTimeout = const Duration(milliseconds: 1500),
    this.settleTime = const Duration(seconds: 1),
    this.syncInterval = const Duration(seconds: 10),
  });

  static const int defaultLimit = 30; // same as APP_DEFAULT_LIMIT
  static const int maxDoorLog = 500;
  static const int maxTraffic = 200;

  final AppStorage _storage;

  /// How long to wait for an ACK. With no ACK the command is sent once
  /// more; with no ACK again the user is told.
  final Duration replyTimeout;

  /// Wait this long after the link opens before sending anything.
  /// Bytes sent at the very first moment can be lost or garbled.
  final Duration settleTime;

  /// How often the app sends LIMIT and STATUS? again, so it stays in step
  /// with the board even if a line was lost or the board was reset.
  final Duration syncInterval;

  BoardLink? _link;
  StreamSubscription<String>? _subscription;
  bool _closingOnPurpose = false;
  Timer? _startTimer;
  Timer? _syncTimer;

  // ----- What we know about the board (null = not known yet) -----
  bool? lamp;
  bool? plug;
  bool? doorOpen;
  double? temperature;
  DateTime? temperatureTime;
  bool alarm = false;

  /// The limit the user chose. Saved on the phone and sent on every connect.
  int limit = defaultLimit;

  /// true once the board answered `ACK:LIMIT:<limit>`.
  bool limitConfirmed = false;

  /// Commands sent but not confirmed yet: "LAMP", "PLUG", "LIMIT".
  final Set<String> waitingFor = {};
  final Map<String, Timer> _timeouts = {};

  /// Door openings and closings, newest first.
  final List<DoorEvent> doorLog = [];

  /// The latest knock or shake (phone's clock), and how many since the app
  /// was opened. Kept when the connection drops, because it is history.
  DateTime? lastVibration;
  int vibrationCount = 0;

  /// Last lines sent and received, newest last.
  final List<TrafficLine> traffic = [];

  final StreamController<AppAlert> _alerts =
      StreamController<AppAlert>.broadcast();

  /// Messages for the user. The home screen shows them.
  Stream<AppAlert> get alerts => _alerts.stream;

  bool get isConnected => _link != null;
  String get deviceName => _link?.name ?? '';

  /// true when no TEMP arrived for 3 seconds (the board sends one every second).
  bool get temperatureIsOld =>
      temperatureTime == null ||
      DateTime.now().difference(temperatureTime!) > const Duration(seconds: 3);

  /// Reads the saved limit and door log. Call once when the app starts.
  Future<void> load() async {
    limit = await _storage.loadLimit() ?? defaultLimit;
    doorLog
      ..clear()
      ..addAll(await _storage.loadDoorLog());
    notifyListeners();
  }

  // ----- Connecting -----

  /// The Bluetooth address of the board used last time (shown first).
  Future<String?> loadLastDevice() => _storage.loadLastDevice();

  Future<void> rememberDevice(String address) =>
      _storage.saveLastDevice(address);

  /// Starts using a new connection (Bluetooth or demo).
  void attach(BoardLink link) {
    _link = link;
    _closingOnPurpose = false;
    _clearBoardState();
    _subscription = link.lines.listen(handleLine, onDone: _onLinkClosed);
    notifyListeners();

    // Give the link a moment to settle, then start talking.
    _startTimer = Timer(settleTime, () {
      // An empty line ends any half line the board may hold from noise
      // while connecting. The board answers "ERR:", which is ignored.
      _send('');
      // The board goes back to its default limit (30) after every reset,
      // so send the user's limit first, then ask for the full state.
      _sendAndWait('LIMIT', Commands.limit(limit));
      refresh();
      _syncTimer = Timer.periodic(syncInterval, (_) => _sync());
    });
  }

  /// Runs every [syncInterval]. LIMIT again in case the board was reset
  /// (it forgets the limit), and STATUS? in case a line was lost.
  /// The STATUS? reply corrects the lamp, plug, door and alarm.
  void _sync() {
    if (!waitingFor.contains('LIMIT')) _send(Commands.limit(limit));
    refresh();
  }

  Future<void> disconnect() async {
    final link = _link;
    if (link == null) return;
    _closingOnPurpose = true;
    await link.close();
    _onLinkClosed();
  }

  void _onLinkClosed() {
    if (_link == null) return; // already handled
    final lost = !_closingOnPurpose;
    _subscription?.cancel();
    _subscription = null;
    _link = null;
    _stopTimers();
    waitingFor.clear();
    _clearBoardState();
    notifyListeners();
    if (lost) _alert('Connection to the board was lost.');
  }

  void _clearBoardState() {
    lamp = null;
    plug = null;
    doorOpen = null;
    temperature = null;
    temperatureTime = null;
    alarm = false;
    limitConfirmed = false;
  }

  // ----- Buttons -----

  void refresh() => _send(Commands.status);

  void setLamp(bool on) => _sendAndWait('LAMP', Commands.lamp(on));

  void setPlug(bool on) => _sendAndWait('PLUG', Commands.plug(on));

  void setLimit(int celsius) {
    limit = celsius;
    limitConfirmed = false;
    _storage.saveLimit(celsius);
    _sendAndWait('LIMIT', Commands.limit(celsius));
  }

  /// Sends any text (from the Messages screen). Useful for testing.
  void sendRaw(String line) {
    final text = line.trim();
    if (text.isNotEmpty) _send(text);
  }

  Future<void> clearDoorLog() async {
    doorLog.clear();
    await _storage.saveDoorLog(doorLog);
    notifyListeners();
  }

  // ----- Lines from the board -----

  void handleLine(String line) {
    _addTraffic(sent: false, text: line);
    final message = BoardMessage.parse(line);

    switch (message.kind) {
      case MessageKind.temperature:
        temperature = message.number;
        temperatureTime = DateTime.now();
      case MessageKind.door:
        _onDoor(message.isOn!);
      case MessageKind.alarm:
        _onAlarm(message.isOn!);
      case MessageKind.lamp:
        lamp = message.isOn;
      case MessageKind.plug:
        plug = message.isOn;
      case MessageKind.vibration:
        _onVibration();
      case MessageKind.ack:
        _onAck(message.text);
      case MessageKind.error:
        _onError(message.text);
      case MessageKind.limit:
      case MessageKind.unknown:
        break;
    }
    notifyListeners();
  }

  /// A DOOR line. Only a change is an opening or a closing: the first DOOR
  /// after connecting (doorOpen == null) and the STATUS? reply only tell us
  /// the current state.
  void _onDoor(bool open) {
    if (doorOpen != null && doorOpen != open) {
      doorLog.insert(0, DoorEvent(opened: open, time: DateTime.now()));
      if (doorLog.length > maxDoorLog) doorLog.removeLast();
      _storage.saveDoorLog(doorLog);
    }
    doorOpen = open;
  }

  /// An ALARM line. The board decides the alarm (temperature > limit);
  /// the app shows a pop-up when it turns on.
  void _onAlarm(bool on) {
    if (on && !alarm) {
      final reading =
          temperature == null ? '' : ' (${formatTemperature(temperature!)} °C)';
      _alert(
        'Temperature is above the $limit °C limit$reading.',
        isTemperature: true,
      );
    }
    alarm = on;
  }

  /// VIB:1. The board sends it once per shake, so every line is a new one.
  void _onVibration() {
    final now = DateTime.now();
    lastVibration = now;
    vibrationCount++;
    _alert('Vibration detected at ${formatTime(now)}.', isVibration: true);
  }

  /// `ACK:<command>`. The command inside is read with the same parser,
  /// e.g. ACK:LAMP:1 -> lamp is on.
  void _onAck(String command) {
    final inner = BoardMessage.parse(command);
    switch (inner.kind) {
      case MessageKind.lamp:
        lamp = inner.isOn;
        _stopWaiting('LAMP');
      case MessageKind.plug:
        plug = inner.isOn;
        _stopWaiting('PLUG');
      case MessageKind.limit:
        if (inner.number?.toInt() == limit) limitConfirmed = true;
        _stopWaiting('LIMIT');
      default:
        break;
    }
  }

  /// `ERR:<line>`. The board echoes a line it did not understand.
  /// - "ERR:" (empty) answers the empty line sent on connect, or noise.
  /// - A garbled command (noise on the wires, e.g. "ERR:RLAMP:1") is
  ///   handled by sending the command again when its ACK does not come.
  /// So the user is told only when the board rejects a line the app
  /// really sent, e.g. something typed on the Messages screen.
  void _onError(String text) {
    if (text.isEmpty) return;
    final recent = traffic.reversed.take(30);
    if (recent.any((t) => t.sent && t.text == text)) {
      _alert('The board did not understand "$text".');
    }
  }

  // ----- Sending -----

  bool _send(String line) {
    final link = _link;
    if (link == null) return false;
    link.send(line);
    _addTraffic(sent: true, text: line);
    return true;
  }

  /// Sends a command and expects its ACK within [replyTimeout].
  /// No ACK: the command may have been lost, so it is sent once more.
  /// Still no ACK: the user is told.
  void _sendAndWait(String key, String line, {bool isRetry = false}) {
    if (!_send(line)) return;
    waitingFor.add(key);
    _timeouts[key]?.cancel();
    _timeouts[key] = Timer(replyTimeout, () {
      _timeouts.remove(key);
      if (!waitingFor.contains(key)) return;
      if (!isRetry) {
        _sendAndWait(key, line, isRetry: true);
        return;
      }
      waitingFor.remove(key);
      _alert(_noReplyMessage(key, line));
      notifyListeners();
    });
    notifyListeners();
  }

  /// The ACK may be lost although the command arrived, so the app cannot
  /// know the result. It tells the user to look.
  String _noReplyMessage(String key, String line) {
    final String advice;
    switch (key) {
      case 'LAMP':
        advice = 'Look at the lamp, then try again.';
      case 'PLUG':
        advice = 'The plug may still have power. Try again.';
      default:
        advice = 'The limit may not be set. Try again.';
    }
    return 'No reply from the board to $line. $advice';
  }

  void _stopTimers() {
    _startTimer?.cancel();
    _startTimer = null;
    _syncTimer?.cancel();
    _syncTimer = null;
    for (final timer in _timeouts.values) {
      timer.cancel();
    }
    _timeouts.clear();
  }

  void _stopWaiting(String key) {
    waitingFor.remove(key);
    _timeouts.remove(key)?.cancel();
  }

  void _addTraffic({required bool sent, required String text}) {
    traffic.add(TrafficLine(sent: sent, text: text));
    if (traffic.length > maxTraffic) traffic.removeAt(0);
  }

  void _alert(
    String message, {
    bool isTemperature = false,
    bool isVibration = false,
  }) {
    if (!_alerts.isClosed) {
      _alerts.add(AppAlert(
        message,
        isTemperature: isTemperature,
        isVibration: isVibration,
      ));
    }
  }

  @override
  void dispose() {
    _stopTimers();
    _subscription?.cancel();
    _alerts.close();
    super.dispose();
  }
}
