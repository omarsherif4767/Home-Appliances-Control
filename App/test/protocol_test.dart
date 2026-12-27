import 'package:flutter_test/flutter_test.dart';
import 'package:home_appliances/demo_board.dart';
import 'package:home_appliances/door_event.dart';
import 'package:home_appliances/protocol.dart';

void main() {
  group('Commands (app -> board)', () {
    test('match the spec exactly', () {
      expect(Commands.lamp(true), 'LAMP:1');
      expect(Commands.lamp(false), 'LAMP:0');
      expect(Commands.plug(true), 'PLUG:1');
      expect(Commands.plug(false), 'PLUG:0');
      expect(Commands.limit(30), 'LIMIT:30');
      expect(Commands.status, 'STATUS?');
    });
  });

  group('BoardMessage.parse (board -> app)', () {
    test('TEMP', () {
      final m = BoardMessage.parse('TEMP:27.5');
      expect(m.kind, MessageKind.temperature);
      expect(m.number, 27.5);
      expect(BoardMessage.parse('TEMP:-1.5').number, -1.5);
      expect(BoardMessage.parse('TEMP:abc').kind, MessageKind.unknown);
    });

    test('DOOR', () {
      expect(BoardMessage.parse('DOOR:OPEN').isOn, true);
      expect(BoardMessage.parse('DOOR:CLOSED').isOn, false);
      expect(BoardMessage.parse('DOOR:AJAR').kind, MessageKind.unknown);
    });

    test('ALARM, LAMP, PLUG', () {
      expect(BoardMessage.parse('ALARM:1').kind, MessageKind.alarm);
      expect(BoardMessage.parse('ALARM:1').isOn, true);
      expect(BoardMessage.parse('ALARM:0').isOn, false);
      expect(BoardMessage.parse('LAMP:1').kind, MessageKind.lamp);
      expect(BoardMessage.parse('PLUG:0').kind, MessageKind.plug);
      expect(BoardMessage.parse('PLUG:0').isOn, false);
      expect(BoardMessage.parse('LAMP:2').kind, MessageKind.unknown);
    });

    test('VIB (our extra)', () {
      expect(BoardMessage.parse('VIB:1').kind, MessageKind.vibration);
      expect(BoardMessage.parse('VIB:0').kind, MessageKind.unknown);
      expect(BoardMessage.parse('VIB:').kind, MessageKind.unknown);
    });

    test('ACK and ERR keep the command', () {
      final ack = BoardMessage.parse('ACK:LAMP:1');
      expect(ack.kind, MessageKind.ack);
      expect(ack.text, 'LAMP:1');
      expect(BoardMessage.parse('ACK:LIMIT:35').text, 'LIMIT:35');
      final err = BoardMessage.parse('ERR:HELLO');
      expect(err.kind, MessageKind.error);
      expect(err.text, 'HELLO');
    });

    test('garbage is unknown', () {
      expect(BoardMessage.parse('').kind, MessageKind.unknown);
      expect(BoardMessage.parse('hello').kind, MessageKind.unknown);
      expect(BoardMessage.parse('XYZ:1').kind, MessageKind.unknown);
    });
  });

  group('LineAssembler', () {
    test('joins pieces and splits lines', () {
      final a = LineAssembler();
      expect(a.add('TEM'), isEmpty);
      expect(a.add('P:27.5\r\nDOOR:OP'), ['TEMP:27.5']);
      expect(a.add('EN\n'), ['DOOR:OPEN']);
    });

    test('several lines in one piece, empty lines skipped', () {
      final a = LineAssembler();
      expect(a.add('ACK:LAMP:1\n\nTEMP:20.0\n'), ['ACK:LAMP:1', 'TEMP:20.0']);
    });

    test('noise bytes are dropped, the line is kept', () {
      final a = LineAssembler();
      expect(a.add('\x00TEMP:2\xff3.5\x1b\n'), ['TEMP:23.5']);
    });

    test('a line that is far too long is dropped', () {
      final a = LineAssembler();
      expect(a.add('${'X' * 100}\nTEMP:21.0\n'), ['TEMP:21.0']);
    });
  });

  group('DoorEvent', () {
    test('saves and reads back', () {
      final e = DoorEvent(opened: true, time: DateTime(2026, 12, 6, 14, 32, 5));
      final back = DoorEvent.decode(e.encode())!;
      expect(back.opened, true);
      expect(back.time, e.time);
    });

    test('damaged text gives null', () {
      expect(DoorEvent.decode('nonsense'), isNull);
      expect(DoorEvent.decode('AJAR|2026-12-06T14:32:05'), isNull);
    });
  });

  group('DemoBoard.formatTenths (same as App_FormatTenths)', () {
    test('values', () {
      expect(DemoBoard.formatTenths(275), '27.5');
      expect(DemoBoard.formatTenths(300), '30.0');
      expect(DemoBoard.formatTenths(5), '0.5');
      expect(DemoBoard.formatTenths(-15), '-1.5');
    });
  });
}
