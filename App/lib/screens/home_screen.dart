import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../art.dart';
import '../board_controller.dart';
import '../format.dart';
import '../motion.dart';
import '../theme.dart';
import '../ui.dart';
import 'door_log_screen.dart';
import 'limit_sheet.dart';
import 'messages_screen.dart';

/// Main screen while connected. A bar at the bottom switches between Home,
/// Door log and Messages; the round button in its middle turns everything
/// off; "More" holds Refresh and Disconnect.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.controller});

  final BoardController controller;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0; // 0 = Home, 1 = Door log, 2 = Messages

  void _openTab(int tab) => setState(() => _tab = tab);

  /// The relays keep their state after disconnecting. If something is on,
  /// say so first, because the app can no longer switch it off.
  Future<void> _disconnect() async {
    final c = widget.controller;
    final on = [if (c.lamp == true) 'lamp', if (c.plug == true) 'plug'];
    if (on.isNotEmpty) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('The ${on.join(' and ')} will stay on'),
          content: const Text(
            'After you disconnect, the app cannot switch anything off '
            'until you connect again.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Stay connected'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Disconnect'),
            ),
          ],
        ),
      );
      if (yes != true) return;
    }
    await c.disconnect();
  }

  /// The round button: switches off whatever is on.
  void _allOff() {
    final c = widget.controller;
    HapticFeedback.mediumImpact();
    if (c.lamp != true && c.plug != true) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('The lamp and the plug are already off.'),
          ),
        );
      return;
    }
    if (c.lamp == true) c.setLamp(false);
    if (c.plug == true) c.setPlug(false);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final pages = [
          _HomeTab(controller: c, onOpenLog: () => _openTab(1)),
          DoorLogScreen(controller: c),
          MessagesScreen(controller: c),
        ];
        return Scaffold(
          extendBody: true, // the page runs under the floating bar
          body: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.02),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: KeyedSubtree(key: ValueKey(_tab), child: pages[_tab]),
          ),
          bottomNavigationBar: _BottomBar(
            tab: _tab,
            onTab: _openTab,
            anythingOn: c.lamp == true || c.plug == true,
            onAllOff: _allOff,
            menu: [
              (Icons.refresh, 'Refresh', c.refresh),
              (Icons.link_off, 'Disconnect', _disconnect),
            ],
          ),
        );
      },
    );
  }
}

/// The Home page: temperature, lamp and plug, door and vibration.
class _HomeTab extends StatefulWidget {
  const _HomeTab({required this.controller, required this.onOpenLog});

  final BoardController controller;
  final VoidCallback onOpenLog;

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // Redraw every second so "No data" shows up if TEMP stops, and so the
    // vibration card calms down by itself.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// Pulling the page down asks the board for its state.
  Future<void> _refresh() async {
    widget.controller.refresh();
    await Future<void>.delayed(const Duration(milliseconds: 600));
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Backdrop(
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              // One scrolling column (not a lazy list): the page is short,
              // and every card is built once, so each entrance plays once.
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  // Room for the floating bar and Android's own bar.
                  24 + MediaQuery.paddingOf(context).bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Entrance(order: 0, child: _Header(controller: c)),
                    const SizedBox(height: 20),
                    Entrance(order: 1, child: _TemperatureCard(controller: c)),
                    const SizedBox(height: 28),
                    const Entrance(order: 2, child: _SectionTitle('Devices')),
                    const SizedBox(height: 12),
                    Entrance(order: 3, child: _Appliances(controller: c)),
                    const SizedBox(height: 10),
                    const Entrance(order: 3, child: _WallSwitchNote()),
                    const SizedBox(height: 26),
                    const Entrance(order: 4, child: _SectionTitle('Sensors')),
                    const SizedBox(height: 12),
                    Entrance(
                      order: 5,
                      child: _Sensors(
                        controller: c,
                        onOpenLog: widget.onOpenLog,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Good evening / My Home" and the connection pill.
class _Header extends StatelessWidget {
  const _Header({required this.controller});

  final BoardController controller;

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_greeting(), style: text.titleSmall?.copyWith(color: p.muted)),
        Text('My Home', style: text.headlineMedium),
      ],
    );
    // With large text the pill goes under the title, so the title can stay
    // on one line.
    if (isLargeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          const SizedBox(height: 10),
          _LinkPill(controller: controller),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: title),
        const SizedBox(width: 12),
        Flexible(child: _LinkPill(controller: controller)),
      ],
    );
  }
}

/// "● HC-05 / Connected". The board sends TEMP every second, so when TEMP
/// stops, the dot and the words change.
class _LinkPill extends StatelessWidget {
  const _LinkPill({required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final starting = controller.temperatureTime == null;
    final ok = !controller.temperatureIsOld;
    final String state;
    if (ok) {
      state = 'Connected';
    } else if (starting) {
      state = 'Waiting...';
    } else {
      state = 'No data';
    }
    final dot = ok ? p.good : p.careful;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(22),
        boxShadow: softShadow(p),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Glow(
              on: ok,
              color: dot.withValues(alpha: 0.5),
              size: 22,
              child: Icon(Icons.circle, size: 10, color: dot),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    controller.deviceName,
                    style: text.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(state, style: text.bodySmall?.copyWith(color: p.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) =>
      Text(title, style: Theme.of(context).textTheme.titleLarge);
}

/// The temperature on a teal card, with a 3D thermometer that sticks out of
/// it. Above the limit the card turns red and a flame appears. The card
/// keeps its size, so nothing below it moves.
class _TemperatureCard extends StatelessWidget {
  const _TemperatureCard({required this.controller});

  static const double _art = 118;

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = controller;
    final hot = c.alarm;
    final colors = hot ? Palette.hot : Palette.teal;
    final t = c.temperature;
    final old = c.temperatureIsOld;

    return Padding(
      padding: const EdgeInsets.only(top: 22), // room for the thermometer
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 450),
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(22, 18, 18, 20),
            decoration: BoxDecoration(
              gradient: diagonal(colors),
              borderRadius: BorderRadius.circular(32),
              boxShadow: glowShadow(colors),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Text stays left of the thermometer.
                Padding(
                  padding: const EdgeInsets.only(right: _art - 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OneLine(
                        hot ? 'Temperature above the limit' : 'Temperature',
                        style: text.titleSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      _Reading(celsius: t, faded: old),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _LimitChip(controller: c, textColor: colors.last),
              ],
            ),
          ),
          Positioned(
            top: -26,
            right: 6,
            child: IgnorePointer(
              child: Float(
                height: 6,
                seconds: 3.4,
                turn: 0.05,
                child: SizedBox(
                  width: _art,
                  height: _art,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const ArtImage(Art.thermometer, size: _art),
                      Positioned(
                        right: -6,
                        bottom: -2,
                        child: AnimatedScale(
                          scale: hot ? 1 : 0,
                          duration: const Duration(milliseconds: 600),
                          curve: hot ? Curves.elasticOut : Curves.easeIn,
                          child: const Float(
                            height: 3,
                            seconds: 0.9,
                            turn: 0.08,
                            child: ArtImage(Art.fire, size: 48),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The big number. It counts smoothly from the old reading to the new one.
class _Reading extends StatelessWidget {
  const _Reading({required this.celsius, required this.faded});

  final double? celsius;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final big = Theme.of(context).textTheme.displayMedium?.copyWith(
      color: Colors.white.withValues(alpha: faded ? 0.6 : 1),
      fontWeight: FontWeight.w800,
      letterSpacing: -1,
      // Every digit has the same width, so the number does not jump.
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget number(double? value) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        value == null ? '--.- °C' : '${formatTemperature(value)} °C',
        style: big,
        maxLines: 1,
      ),
    );
    final t = celsius;
    if (t == null) return number(null);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: t),
      duration: const Duration(milliseconds: 250),
      builder: (context, value, _) => number(value),
    );
  }
}

/// "Alert above 30 °C": opens the limit panel. The icon shows if the board
/// has confirmed the limit (bell), is still being asked (spinner) or has
/// not answered (warning).
class _LimitChip extends StatelessWidget {
  const _LimitChip({required this.controller, required this.textColor});

  final BoardController controller;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final waiting = c.waitingFor.contains('LIMIT');

    final Widget icon;
    final String state;
    if (c.limitConfirmed) {
      icon = const ArtImage(Art.bell, size: 24);
      state = 'Change the limit';
    } else if (waiting) {
      icon = SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2, color: textColor),
      );
      state = 'Sending the limit to the board';
    } else {
      icon = Icon(Icons.sync_problem, size: 20, color: textColor);
      state = 'The board has not confirmed the limit';
    }

    return Tooltip(
      message: state,
      child: Material(
        color: Colors.white,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showLimitSheet(context, c),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 16, 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  icon,
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Alert above ${c.limit} °C',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The lamp and plug tiles: side by side, or one under the other when the
/// text is large.
class _Appliances extends StatelessWidget {
  const _Appliances({required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final lamp = _ApplianceTile(
      art: Art.bulb,
      title: 'Lamp',
      isOn: c.lamp,
      waiting: c.waitingFor.contains('LAMP'),
      gradient: Palette.warm,
      onText: Palette.onWarm,
      glow: const Color(0xFFFFF3B0),
      onChanged: c.setLamp,
    );
    final plug = _ApplianceTile(
      art: Art.plug,
      title: 'Plug',
      isOn: c.plug,
      waiting: c.waitingFor.contains('PLUG'),
      gradient: Palette.purple,
      onText: Colors.white,
      glow: const Color(0xFFD9CCFF),
      badge: Art.bolt,
      onChanged: c.setPlug,
    );
    if (isLargeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [lamp, const SizedBox(height: 14), plug],
      );
    }
    return Row(
      children: [
        Expanded(child: lamp),
        const SizedBox(width: 14),
        Expanded(child: plug),
      ],
    );
  }
}

/// One appliance. The whole tile is the button. It fills with colour only
/// after the board confirmed (ACK), not when it is pressed. While it is on,
/// the 3D picture glows and floats; while it is off, it is grey and still.
class _ApplianceTile extends StatelessWidget {
  const _ApplianceTile({
    required this.art,
    required this.title,
    required this.isOn,
    required this.waiting,
    required this.gradient,
    required this.onText,
    required this.glow,
    required this.onChanged,
    this.badge,
  });

  final String art;
  final String title;
  final bool? isOn; // null = not known yet
  final bool waiting;
  final List<Color> gradient;
  final Color onText;
  final Color glow;
  final String? badge; // small picture that pops up while on
  final ValueChanged<bool> onChanged;

  void _change(bool on) {
    HapticFeedback.selectionClick();
    onChanged(on);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final on = isOn == true;
    final canTap = isOn != null && !waiting;
    final fg = on ? onText : p.ink;

    final String state;
    if (waiting) {
      state = 'Switching...';
    } else if (isOn == null) {
      state = 'Checking...';
    } else {
      state = on ? 'On' : 'Off';
    }

    return Pressable(
      enabled: canTap,
      child: MergeSemantics(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            // Off = a plain card; the two colours are the same.
            gradient: diagonal(on ? gradient : [p.card, p.card]),
            borderRadius: BorderRadius.circular(28),
            boxShadow: on ? glowShadow(gradient) : softShadow(p),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: canTap ? () => _change(!on) : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
                    child: LayoutBuilder(
                      builder: (context, box) {
                        // Smaller picture on a narrow phone.
                        final size = (box.maxWidth - 58).clamp(44.0, 78.0);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _ApplianceArt(
                                  art: art,
                                  size: size,
                                  on: on,
                                  glow: glow,
                                  badge: badge,
                                ),
                                const Spacer(),
                                SizedBox(
                                  width: 48,
                                  height: 30,
                                  child: FittedBox(
                                    child: _switch(on, canTap, fg),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              title,
                              style: text.titleMedium?.copyWith(color: fg),
                            ),
                            // Always one line: "Switching..." shrinks a
                            // little instead of making the tile taller.
                            OneLine(
                              state,
                              style: text.headlineSmall?.copyWith(color: fg),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  // The space is always there, so the tile keeps its size.
                  SizedBox(
                    height: 4,
                    child: waiting
                        ? LinearProgressIndicator(
                            color: fg,
                            backgroundColor: Colors.transparent,
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// On a coloured tile the switch uses the tile's colours, and it keeps
  /// them while it waits, so it does not flash grey before the ACK.
  Widget _switch(bool on, bool canTap, Color fg) {
    if (!on) return Switch(value: false, onChanged: canTap ? _change : null);
    return Switch(
      value: true,
      onChanged: canTap ? _change : null,
      thumbColor: WidgetStatePropertyAll(gradient.first),
      trackColor: WidgetStatePropertyAll(fg),
      trackOutlineColor: WidgetStatePropertyAll(fg),
    );
  }
}

class _ApplianceArt extends StatelessWidget {
  const _ApplianceArt({
    required this.art,
    required this.size,
    required this.on,
    required this.glow,
    this.badge,
  });

  final String art;
  final double size;
  final bool on;
  final Color glow;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Glow(
            on: on,
            color: glow,
            size: size * 1.6,
            child: Float(
              enabled: on,
              height: 4,
              seconds: 2.6,
              turn: 0.04,
              child: ArtImage(art, size: size, dim: !on),
            ),
          ),
          if (badge != null)
            Positioned(
              right: -size * 0.12,
              top: -size * 0.08,
              child: AnimatedScale(
                scale: on ? 1 : 0,
                duration: const Duration(milliseconds: 600),
                curve: on ? Curves.elasticOut : Curves.easeIn,
                child: Float(
                  height: 3,
                  seconds: 1.2,
                  phase: 0.3,
                  turn: 0.1,
                  child: ArtImage(badge!, size: size * 0.45),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The board has no input that reads the wall switch, so the app cannot
/// show it.
class _WallSwitchNote extends StatelessWidget {
  const _WallSwitchNote();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        'The wall switch can light the lamp even when it shows Off here.',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Palette.of(context).muted),
      ),
    );
  }
}

/// The door and vibration cards: side by side, or one under the other when
/// the text is large.
class _Sensors extends StatelessWidget {
  const _Sensors({required this.controller, required this.onOpenLog});

  final BoardController controller;
  final VoidCallback onOpenLog;

  @override
  Widget build(BuildContext context) {
    final door = _DoorCard(controller: controller, onOpenLog: onOpenLog);
    final vibration = _VibrationCard(controller: controller);
    if (isLargeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [door, const SizedBox(height: 14), vibration],
      );
    }
    // Both cards as tall as the taller one.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: door),
          const SizedBox(width: 14),
          Expanded(child: vibration),
        ],
      ),
    );
  }
}

/// The common look of the door and vibration cards.
class _SensorCard extends StatelessWidget {
  const _SensorCard({
    required this.art,
    required this.title,
    required this.state,
    required this.stateColor,
    required this.note,
    this.corner,
    this.onTap,
  });

  final Widget art;
  final String title;
  final String state;
  final Color stateColor;
  final String note;
  final Widget? corner;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    return Pressable(
      enabled: onTap != null,
      child: SoftCard(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [art, const Spacer(), ?corner],
              ),
              const SizedBox(height: 10),
              Text(title, style: text.titleSmall?.copyWith(color: p.muted)),
              OneLine(
                state,
                style: text.titleLarge?.copyWith(color: stateColor),
              ),
              const SizedBox(height: 2),
              Text(
                note,
                style: text.bodySmall?.copyWith(color: p.muted),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Door open or closed and the last change. Tapping it opens the log.
class _DoorCard extends StatelessWidget {
  const _DoorCard({required this.controller, required this.onOpenLog});

  final BoardController controller;
  final VoidCallback onOpenLog;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    final open = controller.doorOpen;
    final last = controller.doorLog.isEmpty ? null : controller.doorLog.first;

    return _SensorCard(
      art: DoorArt(open: open == true, size: 58),
      title: 'Door',
      state: open == null ? 'Checking...' : (open ? 'Open' : 'Closed'),
      stateColor: open == null ? p.muted : (open ? p.careful : p.good),
      note: last == null
          ? 'No openings or closings saved yet'
          : '${last.opened ? 'Opened' : 'Closed'} ${formatWhen(last.time)}',
      onTap: onOpenLog,
      corner: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Log',
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: primary, fontWeight: FontWeight.w700),
          ),
          Icon(Icons.chevron_right, color: primary, size: 20),
        ],
      ),
    );
  }
}

/// Extra feature: the vibration sensor. The board sends VIB:1 once per shake,
/// so the card shakes and glows for a few seconds and then keeps the time.
class _VibrationCard extends StatelessWidget {
  const _VibrationCard({required this.controller});

  static const Duration _showFor = Duration(seconds: 5);

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final last = controller.lastVibration;
    final count = controller.vibrationCount;
    final justNow = last != null && DateTime.now().difference(last) < _showFor;

    return _SensorCard(
      art: Shake(
        trigger: count,
        child: Glow(
          on: justNow,
          color: Palette.hot.first,
          size: 84,
          child: const ArtImage(Art.vibration, size: 58),
        ),
      ),
      title: 'Vibration',
      state: justNow ? 'Knock detected' : 'Nothing now',
      stateColor: justNow ? Theme.of(context).colorScheme.error : p.ink,
      note: last == null
          ? 'No knocks since the app was opened'
          : 'Last ${formatWhen(last)} · $count in total',
    );
  }
}

/// The floating bar at the bottom.
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.tab,
    required this.onTab,
    required this.anythingOn,
    required this.onAllOff,
    required this.menu,
  });

  final int tab;
  final ValueChanged<int> onTab;
  final bool anythingOn;
  final VoidCallback onAllOff;
  final List<(IconData, String, VoidCallback)> menu;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      child: SizedBox(
        height: 92,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            Container(
              height: 66,
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(26),
                boxShadow: softShadow(p),
              ),
              child: Row(
                children: [
                  _NavItem(
                    icon: Icons.home_rounded,
                    label: 'Home',
                    selected: tab == 0,
                    onTap: () => onTab(0),
                  ),
                  _NavItem(
                    icon: Icons.history_rounded,
                    label: 'Door log',
                    selected: tab == 1,
                    onTap: () => onTab(1),
                  ),
                  const SizedBox(width: 76), // the round button
                  _NavItem(
                    icon: Icons.forum_rounded,
                    label: 'Messages',
                    selected: tab == 2,
                    onTap: () => onTab(2),
                  ),
                  Expanded(
                    child: PopupMenuButton<VoidCallback>(
                      tooltip: 'More',
                      onSelected: (action) => action(),
                      itemBuilder: (_) => [
                        for (final (icon, label, action) in menu)
                          PopupMenuItem<VoidCallback>(
                            value: action,
                            child: Row(
                              children: [
                                Icon(icon),
                                const SizedBox(width: 12),
                                Text(label),
                              ],
                            ),
                          ),
                      ],
                      child: const _NavLook(
                        icon: Icons.more_horiz_rounded,
                        label: 'More',
                        selected: false,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 0,
              child: _PowerButton(anythingOn: anythingOn, onTap: onAllOff),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkResponse(
          onTap: onTap,
          radius: 32,
          child: _NavLook(icon: icon, label: label, selected: selected),
        ),
      ),
    );
  }
}

/// Icon and label of one place in the bar. The chosen one is purple and has
/// a small dot.
class _NavLook extends StatelessWidget {
  const _NavLook({
    required this.icon,
    required this.label,
    required this.selected,
  });

  final IconData icon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final color = selected ? Theme.of(context).colorScheme.primary : p.muted;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedScale(
            scale: selected ? 1.15 : 1,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutBack,
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(height: 2),
          OneLine(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// The big round button in the middle of the bar: everything off. It glows
/// while the lamp or the plug is on.
class _PowerButton extends StatelessWidget {
  const _PowerButton({required this.anythingOn, required this.onTap});

  final bool anythingOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'All off',
      child: Semantics(
        button: true,
        label: 'All off',
        child: Glow(
          on: anythingOn,
          color: Palette.teal.first.withValues(alpha: 0.7),
          size: 96,
          child: Pressable(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: diagonal(Palette.teal),
                boxShadow: glowShadow(Palette.teal),
                border: Border.all(color: Palette.of(context).card, width: 4),
              ),
              child: Material(
                type: MaterialType.transparency,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  child: const SizedBox(
                    width: 64,
                    height: 64,
                    child: Icon(
                      Icons.power_settings_new_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
