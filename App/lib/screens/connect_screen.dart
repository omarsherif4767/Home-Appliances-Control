import 'package:flutter/services.dart';
import 'package:flutter_blue_classic/flutter_blue_classic.dart';
import 'package:material_ui/material_ui.dart';

import '../art.dart';
import '../board_controller.dart';
import '../board_link.dart';
import '../demo_board.dart';
import '../motion.dart';
import '../theme.dart';
import '../ui.dart';
import 'door_log_screen.dart';

/// First screen. A floating 3D house on top; below it the board used last
/// time (or any paired HC-05) with a large Connect button. Other Bluetooth
/// devices are folded away. After connecting, the app switches to the home
/// screen.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key, required this.controller});

  final BoardController controller;

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final FlutterBlueClassic _bluetooth = FlutterBlueClassic();
  late final AppLifecycleListener _lifecycle;

  List<BluetoothDevice> _devices = [];
  bool _loading = true;
  bool _bluetoothOn = true;
  String? _problem;
  String? _lastAddress;
  String? _connectingAddress; // the device we are connecting to right now
  String? _failedAddress; // the device that did not answer last time

  @override
  void initState() {
    super.initState();
    // Coming back from Android's Bluetooth settings: the HC-05 may be paired
    // now, so read the list again without asking the user to tap Refresh.
    _lifecycle = AppLifecycleListener(onRestart: () {
      if (!_loading && _connectingAddress == null) _loadDevices();
    });
    _loadDevices();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Reads the paired devices. The last used board and the HC-05 go first.
  Future<void> _loadDevices() async {
    setState(() {
      _loading = true;
      _problem = null;
    });
    try {
      if (!await _bluetooth.isSupported) {
        _problem = 'This phone has no Bluetooth.';
        _devices = [];
      } else {
        _bluetoothOn = await _bluetooth.isEnabled;
        _devices = _bluetoothOn
            ? List.of(await _bluetooth.bondedDevices ?? <BluetoothDevice>[])
            : <BluetoothDevice>[];
        _lastAddress = await widget.controller.loadLastDevice();
        _devices.sort((a, b) => _rank(a).compareTo(_rank(b)));
      }
    } catch (_) {
      _problem = 'Could not read the Bluetooth devices. Allow the '
          '"Nearby devices" permission, then tap Refresh.';
      _devices = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  /// 0 = last used, 1 = looks like an HC-05, 2 = anything else.
  int _rank(BluetoothDevice device) {
    if (device.address == _lastAddress) return 0;
    if (_looksLikeBoard(device)) return 1;
    return 2;
  }

  bool _looksLikeBoard(BluetoothDevice device) {
    final name = (device.name ?? '').toUpperCase();
    return name.contains('HC-05') || name.contains('HC-06');
  }

  Future<void> _turnOnBluetooth() async {
    try {
      await _bluetooth.turnOn();
    } on PlatformException {
      // The user said no; the card stays.
    }
    await _loadDevices();
  }

  Future<void> _connect(BluetoothDevice device) async {
    HapticFeedback.selectionClick();
    setState(() {
      _connectingAddress = device.address;
      _failedAddress = null;
    });
    try {
      final link = await BluetoothBoardLink.connect(_bluetooth, device);
      await widget.controller.rememberDevice(device.address);
      widget.controller.attach(link); // the app now shows the home screen
    } catch (_) {
      _failedAddress = device.address; // the card explains what to check
    } finally {
      if (mounted) setState(() => _connectingAddress = null);
    }
  }

  String _title(BluetoothDevice device) =>
      (device.name == null || device.name!.isEmpty)
          ? device.address
          : device.name!;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final boards = _devices.where((d) => _rank(d) < 2).toList();
    final others = _devices.where((d) => _rank(d) == 2).toList();
    final canList = !_loading && _bluetoothOn && _problem == null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Home Appliances'),
        titleTextStyle: text.titleMedium?.copyWith(color: p.ink),
        actions: [
          IconButton(
            tooltip: 'Door log',
            icon: const Icon(Icons.history_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => DoorLogScreen(controller: widget.controller),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : _loadDevices,
          ),
        ],
      ),
      body: Backdrop(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                20 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                const Entrance(child: _Hero()),
                const SizedBox(height: 24),
                Entrance(
                  order: 1,
                  child: Text(
                    'Control your home\nwith one tap',
                    style: text.headlineMedium,
                  ),
                ),
                const SizedBox(height: 6),
                Entrance(
                  order: 1,
                  child: Text(
                    'Lamp, plug, door and temperature over Bluetooth.',
                    style: text.bodyLarge?.copyWith(color: p.muted),
                  ),
                ),
                const SizedBox(height: 22),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_problem != null)
                  _Notice(icon: Icons.error_outline_rounded, title: _problem!)
                else if (!_bluetoothOn)
                  _Notice(
                    icon: Icons.bluetooth_disabled_rounded,
                    title: 'Bluetooth is off',
                    button: GradientButton(
                      onPressed: _turnOnBluetooth,
                      child: const Text('Turn on Bluetooth'),
                    ),
                  ),
                if (canList) ...[
                  if (boards.isEmpty)
                    const Entrance(order: 2, child: _PairingSteps()),
                  for (final board in boards) ...[
                    Entrance(
                      order: 2,
                      child: _BoardCard(
                        name: _title(board),
                        address: board.address,
                        lastUsed: board.address == _lastAddress,
                        connecting: _connectingAddress == board.address,
                        failed: _failedAddress == board.address,
                        onConnect: _connectingAddress == null
                            ? () => _connect(board)
                            : null,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (others.isNotEmpty)
                    Entrance(
                      order: 3,
                      child: _otherDevices(others, boards.isEmpty),
                    ),
                ],
                const SizedBox(height: 10),
                Entrance(
                  order: 4,
                  child: TextButton.icon(
                    onPressed: _connectingAddress != null
                        ? null
                        : () => widget.controller.attach(DemoBoard()),
                    icon: const Icon(Icons.science_outlined),
                    label: const Text('Try the demo, no board needed'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Headphones, cars, ... Open at once only when no HC-05 was found, because
  /// then the board may have another name.
  Widget _otherDevices(List<BluetoothDevice> devices, bool open) {
    final p = Palette.of(context);
    return SoftCard(
      radius: 24,
      child: Theme(
        // No lines above and below the folding list.
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: ValueKey(open),
          initiallyExpanded: open,
          shape: const Border(),
          title: Text(
            'Other paired devices (${devices.length})',
            style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
          ),
          children: [
            for (final device in devices)
              ListTile(
                leading: const Icon(Icons.bluetooth_rounded),
                title: Text(_title(device)),
                subtitle: Text(
                  _failedAddress == device.address
                      ? 'Could not connect. Is this the board?'
                      : device.address,
                ),
                trailing: _connectingAddress == device.address
                    ? const _SmallSpinner()
                    : const Icon(Icons.chevron_right_rounded),
                onTap:
                    _connectingAddress == null ? () => _connect(device) : null,
              ),
          ],
        ),
      ),
    );
  }
}

/// A purple card with a floating 3D house and the appliances flying around
/// it, like the middle screen of the reference design.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 250,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          Widget floater(
            String art, {
            required double left,
            required double top,
            required double size,
            required double phase,
            double turn = 0.08,
          }) =>
              Positioned(
                left: left,
                top: top,
                child: Float(
                  height: 7,
                  seconds: 3.2 + phase,
                  phase: phase,
                  turn: turn,
                  child: ArtImage(art, size: size),
                ),
              );

          Widget sparkle(double left, double top, double size) => Positioned(
                left: left,
                top: top,
                child: Icon(
                  Icons.add_rounded,
                  size: size,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              );

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                top: 26,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: diagonal(Palette.purple),
                    borderRadius: BorderRadius.circular(36),
                    boxShadow: glowShadow(Palette.purple),
                  ),
                ),
              ),
              sparkle(w * 0.30, 52, 18),
              sparkle(w * 0.68, 70, 14),
              sparkle(w * 0.16, 190, 14),
              sparkle(w * 0.80, 200, 20),
              // The house, big, in the middle.
              Positioned(
                left: w / 2 - 80,
                top: 50,
                child: const Float(
                  height: 9,
                  seconds: 4,
                  turn: 0.02,
                  child: ArtImage(Art.house, size: 160),
                ),
              ),
              floater(Art.bulb, left: w * 0.04, top: 0, size: 64, phase: 0.1),
              floater(Art.plug, left: w * 0.80, top: 8, size: 56, phase: 0.45,
                  turn: -0.1),
              floater(Art.thermometer, left: w * 0.03, top: 150, size: 58,
                  phase: 0.7),
              floater(Art.vibration, left: w * 0.78, top: 140, size: 52,
                  phase: 0.25, turn: -0.06),
              floater(Art.bell, left: w * 0.27, top: 0, size: 38, phase: 0.9),
              floater(Art.bolt, left: w * 0.62, top: 194, size: 40, phase: 0.6),
            ],
          );
        },
      ),
    );
  }
}

/// The board with a large Connect button. If it did not answer, the card
/// says what to check and stays until the next try.
class _BoardCard extends StatelessWidget {
  const _BoardCard({
    required this.name,
    required this.address,
    required this.lastUsed,
    required this.connecting,
    required this.failed,
    required this.onConnect,
  });

  final String name;
  final String address;
  final bool lastUsed;
  final bool connecting;
  final bool failed;
  final VoidCallback? onConnect;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final error = Theme.of(context).colorScheme.error;
    return SoftCard(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    gradient: diagonal(Palette.teal),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: glowShadow(Palette.teal),
                  ),
                  child: const Icon(
                    Icons.developer_board_rounded,
                    size: 30,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: text.headlineSmall),
                      Text(
                        lastUsed ? 'Used last time · $address' : address,
                        style: text.bodySmall?.copyWith(color: p.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              alignment: Alignment.topCenter,
              child: failed
                  ? Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Could not connect. Check that:',
                            style: text.titleSmall?.copyWith(color: error),
                          ),
                          const SizedBox(height: 4),
                          const _Step('•',
                              'the board has power and the HC-05 LED blinks fast'),
                          const _Step(
                              '•', 'no other phone or laptop is connected to it'),
                          const _Step('•', 'you are within a few metres'),
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            const SizedBox(height: 20),
            GradientButton(
              onPressed: onConnect,
              child: connecting
                  ? const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _SmallSpinner(color: Colors.white),
                        SizedBox(width: 12),
                        Text('Connecting...'),
                      ],
                    )
                  : Text(failed ? 'Try again' : 'Connect'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown only when no HC-05 is paired: how to pair it once.
class _PairingSteps extends StatelessWidget {
  const _PairingSteps();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SoftCard(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Float(
              height: 4,
              seconds: 2.8,
              child: ArtImage(Art.phone, size: 56),
            ),
            const SizedBox(height: 12),
            Text('Pair the board once', style: text.headlineSmall),
            const SizedBox(height: 12),
            const _Step('1.', 'Power the board. The HC-05 LED blinks fast.'),
            const _Step('2.', 'Open Android Settings > Bluetooth and pair '
                '"HC-05". The PIN is 1234 or 0000.'),
            const _Step('3.', 'Come back here. The board appears by itself.'),
          ],
        ),
      ),
    );
  }
}

/// A number or a dot, then text that stays in its own column.
class _Step extends StatelessWidget {
  const _Step(this.mark, this.text);

  final String mark;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(mark, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ],
        ),
      );
}

/// A problem the user has to solve first, with the button that solves it.
class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.title, this.button});

  final IconData icon;
  final String title;
  final Widget? button;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: colors.onErrorContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(color: colors.onErrorContainer),
                ),
              ),
            ],
          ),
          if (button != null) ...[const SizedBox(height: 16), button!],
        ],
      ),
    );
  }
}

class _SmallSpinner extends StatelessWidget {
  const _SmallSpinner({this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2, color: color),
      );
}
