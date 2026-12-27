// Text protocol between the app and the TM4C123 board (from the project spec).
// Every message is one ASCII line that ends with '\n', sent at 9600 baud
// through the HC-05. VIB:1 is our own extra; the rest is the spec.

/// Lines the app sends to the board.
class Commands {
  static String lamp(bool on) => on ? 'LAMP:1' : 'LAMP:0';
  static String plug(bool on) => on ? 'PLUG:1' : 'PLUG:0';
  static String limit(int celsius) => 'LIMIT:$celsius';
  static const String status = 'STATUS?';
}

/// What kind of line the board sent.
enum MessageKind {
  temperature, // TEMP:27.5
  door, //        DOOR:OPEN or DOOR:CLOSED
  alarm, //       ALARM:1 or ALARM:0
  lamp, //        LAMP:1 or LAMP:0   (reply to STATUS?, or inside an ACK)
  plug, //        PLUG:1 or PLUG:0   (reply to STATUS?, or inside an ACK)
  limit, //       LIMIT:30           (only inside an ACK)
  vibration, //   VIB:1              (a knock or a shake; sent once per shake)
  ack, //         ACK:<the command the board received>
  error, //       ERR:<a line the board did not understand>
  unknown,
}

/// One line from the board, split into its meaning.
class BoardMessage {
  const BoardMessage(this.kind, {this.number, this.isOn, this.text = ''});

  final MessageKind kind;

  /// The temperature in degrees C (TEMP), or the limit (LIMIT).
  final double? number;

  /// Door open, alarm on, lamp on or plug on.
  final bool? isOn;

  /// The command inside ACK: or ERR:, or the whole line when unknown.
  final String text;

  /// Turns one line (without the '\n') into a BoardMessage.
  /// Example: "TEMP:27.5" -> kind temperature, number 27.5
  static BoardMessage parse(String line) {
    final colon = line.indexOf(':');
    if (colon < 0) {
      return BoardMessage(MessageKind.unknown, text: line);
    }
    final key = line.substring(0, colon);
    final value = line.substring(colon + 1);

    switch (key) {
      case 'TEMP':
        final celsius = double.tryParse(value);
        if (celsius != null) {
          return BoardMessage(MessageKind.temperature, number: celsius);
        }
      case 'DOOR':
        if (value == 'OPEN') {
          return const BoardMessage(MessageKind.door, isOn: true);
        }
        if (value == 'CLOSED') {
          return const BoardMessage(MessageKind.door, isOn: false);
        }
      case 'ALARM':
        final on = _bit(value);
        if (on != null) return BoardMessage(MessageKind.alarm, isOn: on);
      case 'LAMP':
        final on = _bit(value);
        if (on != null) return BoardMessage(MessageKind.lamp, isOn: on);
      case 'PLUG':
        final on = _bit(value);
        if (on != null) return BoardMessage(MessageKind.plug, isOn: on);
      case 'LIMIT':
        final celsius = int.tryParse(value);
        if (celsius != null) {
          return BoardMessage(MessageKind.limit, number: celsius.toDouble());
        }
      case 'VIB':
        if (value == '1') return const BoardMessage(MessageKind.vibration);
      case 'ACK':
        return BoardMessage(MessageKind.ack, text: value);
      case 'ERR':
        return BoardMessage(MessageKind.error, text: value);
    }
    return BoardMessage(MessageKind.unknown, text: line);
  }

  /// "1" -> true, "0" -> false, anything else -> null.
  static bool? _bit(String value) {
    if (value == '1') return true;
    if (value == '0') return false;
    return null;
  }
}

/// Bluetooth delivers bytes in pieces, for example "TEM" then "P:27.5\nDOOR:OP".
/// LineAssembler keeps the unfinished part until its '\n' arrives, and hands
/// back only complete lines. '\r' is ignored, like the firmware does.
/// The board only sends plain text, so any other byte (0x00, 0xFF, ...) is
/// noise on the wires and is dropped.
class LineAssembler {
  static const int maxLength = 64;

  final StringBuffer _partial = StringBuffer();
  bool _tooLong = false;

  /// Adds received text. Returns the lines it completed (maybe none).
  List<String> add(String chunk) {
    final lines = <String>[];
    for (var i = 0; i < chunk.length; i++) {
      final c = chunk[i];
      if (c == '\n') {
        if (!_tooLong && _partial.isNotEmpty) lines.add(_partial.toString());
        _partial.clear();
        _tooLong = false;
      } else if (!_isText(c)) {
        continue; // '\r' and noise
      } else if (_partial.length < maxLength) {
        _partial.write(c);
      } else {
        _tooLong = true; // garbage or a lost '\n': drop this whole line
      }
    }
    return lines;
  }

  /// Printable ASCII: ' ' (0x20) to '~' (0x7E).
  static bool _isText(String c) {
    final code = c.codeUnitAt(0);
    return code >= 0x20 && code <= 0x7E;
  }
}
