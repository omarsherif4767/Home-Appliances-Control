import 'dart:async';
import 'dart:collection';

/// Sends lines one at a time, each with an empty line ("wake-up") before it.
///
/// Why: when a relay switches a motor, the noise can make the board misread
/// the next thing it receives, even seconds later. Only the first thing is
/// lost. So an empty line goes first and takes the damage, and the command
/// after it arrives safely. Measured on the real board with a fan:
/// 10 of 12 commands worked without the empty line, 12 of 12 with it.
///
///   "\n"  -> pause -> "LAMP:1\n" -> pause -> "\n" -> pause -> "STATUS?\n"
///
/// The board answers an empty line with "ERR:", which the app ignores.
class PacedSender {
  PacedSender(this._write);

  /// After an empty line: lets the board finish reading it.
  /// After a command: lets the relay finish switching.
  static const Duration pause = Duration(milliseconds: 100);

  final void Function(String text) _write;
  final Queue<String> _waiting = Queue<String>();
  Timer? _timer;

  void send(String line) {
    _waiting.add(line);
    if (_timer == null) _next();
  }

  void _next() {
    _timer = null;
    if (_waiting.isEmpty) return;
    final line = _waiting.removeFirst();
    // The timer is set before writing: if the connection is gone, _write
    // calls stop(), and stop() must find the timer to cancel it.
    _timer = Timer(pause, () {
      if (line.isEmpty) return _next(); // the empty line was all there was
      _timer = Timer(pause, _next);
      _write('$line\n');
    });
    _write('\n');
  }

  /// Forgets everything that was not sent yet.
  void stop() {
    _waiting.clear();
    _timer?.cancel();
    _timer = null;
  }
}
