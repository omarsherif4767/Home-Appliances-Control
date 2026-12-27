import 'dart:async';

import 'board_link.dart';

/// Pretends to be the TM4C123 board, so the app can be tried (and tested)
/// without hardware. It answers the same way as the firmware's app.c:
///   LAMP:x / PLUG:x / LIMIT:n -> `ACK:<the same line>`
///   STATUS?                   -> LAMP, PLUG, DOOR, TEMP and ALARM lines
///   anything else             -> `ERR:<the line>`
/// and it sends TEMP every second, DOOR on every change and ALARM when the
/// temperature crosses the limit, and VIB:1 for a knock.
class DemoBoard implements BoardLink {
  /// With [autoPlay] the demo runs by itself: the temperature rises and falls
  /// across the limit, the door opens and closes, and somebody knocks. The
  /// tests turn it off and drive the board with [setDoor], [knock] and
  /// [setTemperatureTenths].
  DemoBoard({this.autoPlay = true}) {
    if (autoPlay) {
      _clock = Timer.periodic(const Duration(seconds: 1), (_) => _everySecond());
    }
    // Like main.c, the board reports the door once when it starts.
    _later(() => _reply(doorOpen ? 'DOOR:OPEN' : 'DOOR:CLOSED'));
  }

  final bool autoPlay;

  // The "hardware" state, like the variables in app.c.
  bool lamp = false;
  bool plug = false;
  bool doorOpen = false;
  int limitC = 30; // APP_DEFAULT_LIMIT
  int temperatureTenths = 265; // 26.5 degrees C
  bool alarmOn = false;

  Timer? _clock;
  int _seconds = 0;
  int _step = 2; // demo temperature change per second, in tenths
  final List<Timer> _pending = [];
  final StreamController<String> _lines = StreamController<String>();

  @override
  String get name => 'Demo board (no hardware)';

  @override
  Stream<String> get lines => _lines.stream;

  /// The app sends a line. Answer a moment later, like a real Bluetooth link.
  @override
  void send(String line) => _later(() => _handleLine(line));

  @override
  Future<void> close() async {
    _clock?.cancel();
    for (final t in _pending) {
      t.cancel();
    }
    if (!_lines.isClosed) await _lines.close();
  }

  // ----- Controls for the tests -----

  /// Opens or closes the "door". Sends DOOR only when it changes.
  void setDoor(bool open) {
    if (open == doorOpen) return;
    doorOpen = open;
    _reply(open ? 'DOOR:OPEN' : 'DOOR:CLOSED');
  }

  /// Somebody knocks on the panel, like App_OnVibration in app.c.
  void knock() => _reply('VIB:1');

  /// A new temperature reading, like App_OnTemperature in app.c.
  void setTemperatureTenths(int tenths) {
    temperatureTenths = tenths;
    _reply('TEMP:${formatTenths(tenths)}');
    _updateAlarm();
  }

  // ----- The same logic as app.c -----

  void _handleLine(String line) {
    if (line == 'LAMP:1' || line == 'LAMP:0') {
      lamp = line.endsWith('1');
      _reply('ACK:$line');
    } else if (line == 'PLUG:1' || line == 'PLUG:0') {
      plug = line.endsWith('1');
      _reply('ACK:$line');
    } else if (line.startsWith('LIMIT:') &&
        RegExp(r'^-?[0-9]{1,3}$').hasMatch(line.substring(6))) {
      limitC = int.parse(line.substring(6));
      _reply('ACK:$line');
      _updateAlarm();
    } else if (line == 'STATUS?') {
      _reply(lamp ? 'LAMP:1' : 'LAMP:0');
      _reply(plug ? 'PLUG:1' : 'PLUG:0');
      _reply(doorOpen ? 'DOOR:OPEN' : 'DOOR:CLOSED');
      _reply('TEMP:${formatTenths(temperatureTenths)}');
      _reply(alarmOn ? 'ALARM:1' : 'ALARM:0');
    } else {
      _reply('ERR:$line');
    }
  }

  /// Alarm = temperature above the limit. ALARM is sent only on a change.
  void _updateAlarm() {
    final newAlarm = temperatureTenths > limitC * 10;
    if (newAlarm != alarmOn) {
      alarmOn = newAlarm;
      _reply(alarmOn ? 'ALARM:1' : 'ALARM:0');
    }
  }

  /// Demo only: temperature goes up and down between 26.0 and 33.0, and the
  /// door opens or closes every 12 seconds. A knock comes every 20 seconds.
  void _everySecond() {
    _seconds++;
    var next = temperatureTenths + _step;
    if (next >= 330 || next <= 260) _step = -_step;
    next = next.clamp(260, 330);
    setTemperatureTenths(next);
    if (_seconds % 12 == 0) setDoor(!doorOpen);
    if (_seconds % 20 == 0) knock();
  }

  void _reply(String line) {
    if (!_lines.isClosed) _lines.add(line);
  }

  void _later(void Function() action) {
    late final Timer timer;
    timer = Timer(const Duration(milliseconds: 60), () {
      _pending.remove(timer);
      action();
    });
    _pending.add(timer);
  }

  /// 275 -> "27.5", -15 -> "-1.5" (same as App_FormatTenths).
  static String formatTenths(int tenths) {
    final sign = tenths < 0 ? '-' : '';
    final value = tenths.abs();
    return '$sign${value ~/ 10}.${value % 10}';
  }
}
