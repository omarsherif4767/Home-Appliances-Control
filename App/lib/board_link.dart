import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_blue_classic/flutter_blue_classic.dart';

import 'paced_sender.dart';
import 'protocol.dart';

/// A connection to the board: complete text lines in, text lines out.
/// BluetoothBoardLink is the real one (HC-05). DemoBoard (demo_board.dart)
/// pretends to be the board so the app can be tried without hardware.
abstract class BoardLink {
  /// Shown in the app bar, e.g. "HC-05".
  String get name;

  /// Every complete line from the board, without the '\n'.
  /// The stream ends when the connection is lost.
  Stream<String> get lines;

  /// Sends one line. The '\n' is added here.
  void send(String line);

  Future<void> close();
}

/// The real link: Bluetooth Classic serial (SPP) to the HC-05.
class BluetoothBoardLink implements BoardLink {
  BluetoothBoardLink._(this.name, this._connection) {
    final input = _connection.input;
    if (input == null) {
      _finish();
    } else {
      _input = input.listen(
        _onBytes,
        onDone: _finish, // the HC-05 went away (board off, out of range)
        onError: (Object _) => _finish(),
      );
    }
  }

  /// Opens the serial channel to a paired device. The plugin uses the
  /// standard serial-port UUID 00001101-0000-1000-8000-00805F9B34FB,
  /// which is the one the HC-05 offers.
  static Future<BluetoothBoardLink> connect(
    FlutterBlueClassic bluetooth,
    BluetoothDevice device,
  ) async {
    final connection = await bluetooth.connect(device.address);
    if (connection == null || !connection.isConnected) {
      throw StateError('Could not open the Bluetooth connection');
    }
    final name = (device.name == null || device.name!.isEmpty)
        ? device.address
        : device.name!;
    return BluetoothBoardLink._(name, connection);
  }

  @override
  final String name;

  final BluetoothConnection _connection;
  StreamSubscription<Uint8List>? _input;
  final LineAssembler _assembler = LineAssembler();
  late final PacedSender _sender = PacedSender(_write);
  final StreamController<String> _lines = StreamController<String>();

  @override
  Stream<String> get lines => _lines.stream;

  /// Bytes from the HC-05 -> text -> complete lines.
  void _onBytes(Uint8List bytes) {
    final text = ascii.decode(bytes, allowInvalid: true);
    for (final line in _assembler.add(text)) {
      if (!_lines.isClosed) _lines.add(line);
    }
  }

  @override
  void send(String line) => _sender.send(line);

  void _write(String text) {
    if (!_connection.isConnected) {
      _finish();
      return;
    }
    _connection.output.add(ascii.encode(text));
  }

  @override
  Future<void> close() async {
    _sender.stop();
    await _input?.cancel();
    await _connection.close();
    _finish();
  }

  void _finish() {
    _sender.stop();
    if (!_lines.isClosed) _lines.close();
  }
}
