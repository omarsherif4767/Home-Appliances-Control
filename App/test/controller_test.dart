import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_appliances/board_controller.dart';
import 'package:home_appliances/board_link.dart';
import 'package:home_appliances/demo_board.dart';
import 'package:home_appliances/storage.dart';

/// A board that never answers (to test the "no reply" message).
class SilentLink implements BoardLink {
  final StreamController<String> _lines = StreamController<String>();
  final List<String> received = [];

  @override
  String get name => 'Silent';

  @override
  Stream<String> get lines => _lines.stream;

  @override
  void send(String line) => received.add(line);

  @override
  Future<void> close() => _lines.close();
}

/// A demo board that loses the next [toLose] LAMP commands on the way,
/// like a line garbled by noise.
class LossyBoard extends DemoBoard {
  LossyBoard() : super(autoPlay: false);

  int toLose = 0;

  @override
  void send(String line) {
    if (toLose > 0 && line.startsWith('LAMP')) {
      toLose--;
      return;
    }
    super.send(line);
  }
}

const reply = Duration(milliseconds: 300); // enough for the demo board to answer
const settle = Duration(seconds: 1); // the app waits this long after connecting

void main() {
  late MemoryStorage storage;
  late BoardController controller;
  late DemoBoard board;
  late List<AppAlert> alerts;

  /// Loads the saved data, connects to a demo board that does not run by
  /// itself, and waits for the first answers.
  void connect(FakeAsync async, {DemoBoard? using}) {
    controller = BoardController(storage);
    alerts = [];
    controller.alerts.listen(alerts.add);
    controller.load();
    async.flushMicrotasks();
    board = using ?? DemoBoard(autoPlay: false);
    controller.attach(board);
    async.elapse(settle + reply);
  }

  List<String> sent() =>
      controller.traffic.where((t) => t.sent).map((t) => t.text).toList();

  setUp(() => storage = MemoryStorage());

  test('on connect: waits, empty line, limit, state; logs nothing', () {
    fakeAsync((async) {
      controller = BoardController(storage);
      controller.attach(DemoBoard(autoPlay: false));
      async.elapse(const Duration(milliseconds: 900));
      expect(sent(), isEmpty); // still settling
      controller.disconnect();
      async.flushMicrotasks();

      connect(async);
      expect(sent(), ['', 'LIMIT:30', 'STATUS?']);
      expect(alerts, isEmpty); // the board's "ERR:" for the empty line is ignored
      expect(controller.isConnected, true);
      expect(controller.lamp, false);
      expect(controller.plug, false);
      expect(controller.doorOpen, false);
      expect(controller.temperature, 26.5);
      expect(controller.alarm, false);
      expect(controller.limitConfirmed, true);
      expect(controller.waitingFor, isEmpty);
      expect(controller.doorLog, isEmpty); // the start-up DOOR is not a change
    });
  });

  test('the saved limit is sent to the board on connect', () {
    fakeAsync((async) {
      storage.limit = 35;
      connect(async);
      expect(sent(), ['', 'LIMIT:35', 'STATUS?']);
      expect(board.limitC, 35);
      expect(controller.limitConfirmed, true);
    });
  });

  test('lamp and plug switch only after the board confirms (ACK)', () {
    fakeAsync((async) {
      connect(async);

      controller.setLamp(true);
      expect(controller.waitingFor, contains('LAMP'));
      expect(controller.lamp, false); // not confirmed yet
      async.elapse(reply);
      expect(board.lamp, true); // the relay
      expect(controller.lamp, true); // the app, after ACK:LAMP:1
      expect(controller.waitingFor, isEmpty);

      controller.setPlug(true);
      async.elapse(reply);
      expect(board.plug, true);
      expect(controller.plug, true);

      controller.setPlug(false);
      async.elapse(reply);
      expect(board.plug, false);
      expect(controller.plug, false);
      expect(alerts, isEmpty);
    });
  });

  test('every door change is saved with the time, STATUS? is not', () {
    fakeAsync((async) {
      connect(async);

      board.setDoor(true);
      async.elapse(reply);
      expect(controller.doorOpen, true);
      expect(controller.doorLog.length, 1);
      expect(controller.doorLog.first.opened, true);

      board.setDoor(false);
      async.elapse(reply);
      expect(controller.doorLog.length, 2);
      expect(controller.doorLog.first.opened, false); // newest first

      controller.refresh(); // STATUS? -> DOOR:CLOSED again: not a change
      async.elapse(reply);
      expect(controller.doorLog.length, 2);

      expect(storage.doorLog.length, 2); // saved on the phone
    });
  });

  test('the door log survives an app restart', () {
    fakeAsync((async) {
      connect(async);
      board.setDoor(true);
      async.elapse(reply);
      controller.disconnect();
      async.flushMicrotasks();

      final restarted = BoardController(storage);
      restarted.load();
      async.flushMicrotasks();
      expect(restarted.doorLog.length, 1);
      expect(restarted.doorLog.first.opened, true);
    });
  });

  test('alarm above the limit shows one alert, clears at the limit', () {
    fakeAsync((async) {
      connect(async); // limit 30

      board.setTemperatureTenths(305);
      async.elapse(reply);
      expect(controller.temperature, 30.5);
      expect(controller.alarm, true);
      expect(alerts.where((a) => a.isTemperature).length, 1);

      board.setTemperatureTenths(310); // still above: no second alert
      async.elapse(reply);
      expect(alerts.where((a) => a.isTemperature).length, 1);

      board.setTemperatureTenths(300); // equal to the limit is not above
      async.elapse(reply);
      expect(controller.alarm, false);
    });
  });

  test('every knock gives one message and is counted', () {
    fakeAsync((async) {
      connect(async);
      expect(controller.lastVibration, isNull);
      expect(controller.vibrationCount, 0);

      board.knock();
      async.elapse(reply);
      expect(controller.lastVibration, isNotNull);
      expect(controller.vibrationCount, 1);
      expect(alerts.single.isVibration, true);
      expect(alerts.single.message, startsWith('Vibration detected at '));

      controller.refresh(); // STATUS? says nothing about vibration
      async.elapse(reply);
      expect(controller.vibrationCount, 1);

      board.knock();
      async.elapse(reply);
      expect(controller.vibrationCount, 2);

      // A knock changes nothing else.
      expect(controller.lamp, false);
      expect(controller.plug, false);
      expect(controller.doorLog, isEmpty);
      expect(controller.alarm, false);

      controller.disconnect(); // the history stays
      async.flushMicrotasks();
      expect(controller.vibrationCount, 2);
    });
  });

  test('a higher limit clears the alarm and is saved', () {
    fakeAsync((async) {
      connect(async);
      board.setTemperatureTenths(305);
      async.elapse(reply);
      expect(controller.alarm, true);

      controller.setLimit(31);
      expect(controller.limitConfirmed, false);
      async.elapse(reply);
      expect(board.limitC, 31);
      expect(controller.limitConfirmed, true);
      expect(controller.alarm, false);
      expect(storage.limit, 31);
    });
  });

  test('a command the board does not know gives a message', () {
    fakeAsync((async) {
      connect(async);
      controller.sendRaw('HELLO');
      async.elapse(reply);
      expect(alerts.single.message, contains('HELLO'));
    });
  });

  test('no ACK: the command is sent once more, then the user is told', () {
    fakeAsync((async) {
      controller = BoardController(storage);
      alerts = [];
      controller.alerts.listen(alerts.add);
      final silent = SilentLink();
      controller.attach(silent);
      async.elapse(settle);
      expect(silent.received, ['', 'LIMIT:30', 'STATUS?']);

      int lampSends() => silent.received.where((l) => l == 'LAMP:1').length;
      controller.setLamp(true);
      async.elapse(const Duration(seconds: 1));
      expect(lampSends(), 1);
      async.elapse(const Duration(seconds: 1)); // 1.5 s passed: sent again
      expect(lampSends(), 2);
      expect(controller.waitingFor, contains('LAMP'));
      expect(alerts.where((a) => a.message.contains('LAMP:1')), isEmpty);
      async.elapse(const Duration(milliseconds: 1500)); // 3 s: give up
      expect(controller.waitingFor, isEmpty);
      expect(alerts.map((a) => a.message), contains(contains('LAMP:1')));
      controller.disconnect();
      async.flushMicrotasks();
    });
  });

  test('a command lost on the way is sent again and works, no message', () {
    fakeAsync((async) {
      final lossy = LossyBoard()..toLose = 1;
      connect(async, using: lossy);

      controller.setLamp(true);
      async.elapse(reply);
      expect(controller.lamp, false); // the first LAMP:1 never arrived
      async.elapse(const Duration(milliseconds: 1500));
      expect(lossy.lamp, true);
      expect(controller.lamp, true);
      expect(sent().where((l) => l == 'LAMP:1').length, 2);
      expect(alerts, isEmpty);
    });
  });

  test('noise errors from the board give no message', () {
    fakeAsync((async) {
      connect(async);
      controller.handleLine('ERR:'); // answer to an empty line
      controller.handleLine('ERR:RLAMP:1'); // a garbled command
      expect(alerts, isEmpty);
    });
  });

  test('every 10 s the app syncs again: lost lines and a board reset', () {
    fakeAsync((async) {
      storage.limit = 35;
      connect(async);
      controller.setLamp(true);
      async.elapse(reply);
      expect(controller.lamp, true);

      // The board resets (power dip): relay off, limit back to 30,
      // and it sends nothing about it.
      board.lamp = false;
      board.limitC = 30;
      // The door opens, but its DOOR:OPEN line is lost.
      board.doorOpen = true;

      async.elapse(const Duration(seconds: 10));
      expect(controller.lamp, false);
      expect(board.limitC, 35);
      expect(controller.limitConfirmed, true);
      expect(controller.doorOpen, true);
      expect(controller.doorLog.length, 1);
      expect(alerts, isEmpty);
    });
  });

  test('lost connection resets the state and tells the user', () {
    fakeAsync((async) {
      connect(async);
      board.close(); // like the board losing power
      async.flushMicrotasks();
      expect(controller.isConnected, false);
      expect(controller.lamp, isNull);
      expect(controller.temperature, isNull);
      expect(alerts.single.message, contains('lost'));
    });
  });

  test('disconnect on purpose gives no message', () {
    fakeAsync((async) {
      connect(async);
      controller.disconnect();
      async.flushMicrotasks();
      expect(controller.isConnected, false);
      expect(alerts, isEmpty);
    });
  });

  test('demo board runs by itself: TEMP every second, door every 12 s', () {
    fakeAsync((async) {
      controller = BoardController(storage);
      controller.attach(DemoBoard());
      async.elapse(const Duration(seconds: 30));
      final temps = controller.traffic
          .where((t) => !t.sent && t.text.startsWith('TEMP:'))
          .length;
      expect(temps, greaterThanOrEqualTo(29));
      expect(controller.doorLog.length, 2);
      controller.disconnect();
      async.flushMicrotasks();
    });
  });
}
