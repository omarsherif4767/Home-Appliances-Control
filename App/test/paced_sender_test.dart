import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_appliances/paced_sender.dart';

void main() {
  test('an empty line goes first, the command follows after the pause', () {
    fakeAsync((async) {
      final written = <String>[];
      PacedSender(written.add).send('LAMP:1');
      expect(written, ['\n']);
      async.elapse(const Duration(milliseconds: 99));
      expect(written, ['\n']);
      async.elapse(const Duration(milliseconds: 1));
      expect(written, ['\n', 'LAMP:1\n']);
      async.elapse(const Duration(seconds: 5));
      expect(written, ['\n', 'LAMP:1\n']); // nothing more
    });
  });

  test('lines sent together keep their order, each with its own pause', () {
    fakeAsync((async) {
      final written = <String>[];
      final times = <int>[];
      final sender = PacedSender((text) {
        written.add(text);
        times.add(async.elapsed.inMilliseconds);
      });
      sender
        ..send('')
        ..send('LIMIT:30')
        ..send('STATUS?');
      async.elapse(const Duration(seconds: 1));
      expect(written, ['\n', '\n', 'LIMIT:30\n', '\n', 'STATUS?\n']);
      expect(times, [0, 100, 200, 300, 400]);
    });
  });

  test('a board that loses the first thing after a switch gets every command',
      () {
    fakeAsync((async) {
      final received = <String>[];
      var loseNext = false;
      final sender = PacedSender((text) {
        if (loseNext) {
          loseNext = false;
          return;
        }
        if (text == '\n') return;
        received.add(text);
        loseNext = true; // the relay switched: the next thing will be lost
      });
      const commands = ['PLUG:1', 'PLUG:0', 'LAMP:1', 'LAMP:0'];
      for (final command in commands) {
        sender.send(command);
        async.elapse(const Duration(seconds: 3));
      }
      commands.forEach(sender.send); // and again, all at once
      async.elapse(const Duration(seconds: 3));
      final lines = commands.map((c) => '$c\n');
      expect(received, [...lines, ...lines]);
    });
  });

  test('a connection lost while writing stops everything', () {
    fakeAsync((async) {
      var writes = 0;
      late final PacedSender sender;
      sender = PacedSender((_) {
        writes++;
        sender.stop(); // what the Bluetooth link does when it is closed
      });
      sender.send('LAMP:1');
      async.elapse(const Duration(seconds: 1));
      expect(writes, 1);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('stop forgets what was not sent yet', () {
    fakeAsync((async) {
      final written = <String>[];
      final sender = PacedSender(written.add)..send('LAMP:1');
      sender.stop();
      async.elapse(const Duration(seconds: 1));
      expect(written, ['\n']);
      expect(async.pendingTimers, isEmpty);
    });
  });
}
