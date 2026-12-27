import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Small animation helpers. Each one stops moving when the phone's
/// "Remove animations" accessibility setting is on.

bool _still(BuildContext context) => MediaQuery.disableAnimationsOf(context);

/// Moves its child gently up and down (and tilts it a little), forever,
/// like the floating objects in the reference design.
class Float extends StatefulWidget {
  const Float({
    super.key,
    required this.child,
    this.height = 6,
    this.seconds = 3,
    this.phase = 0,
    this.turn = 0,
    this.enabled = true,
  });

  final Widget child;

  /// How far it moves up and down, in pixels.
  final double height;

  /// Time for one full up-and-down.
  final double seconds;

  /// 0..1: where in the movement it starts, so objects do not move together.
  final double phase;

  /// How far it tilts, in radians.
  final double turn;

  /// false = stand still.
  final bool enabled;

  @override
  State<Float> createState() => _FloatState();
}

class _FloatState extends State<Float> with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (widget.seconds * 1000).round()),
  );

  void _startOrStop() {
    if (widget.enabled && !_still(context)) {
      if (!_time.isAnimating) _time.repeat();
    } else {
      _time.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startOrStop();
  }

  @override
  void didUpdateWidget(Float old) {
    super.didUpdateWidget(old);
    _startOrStop();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _time,
      child: widget.child,
      builder: (context, child) {
        final wave = math.sin((_time.value + widget.phase) * 2 * math.pi);
        return Transform.translate(
          offset: Offset(0, -widget.height * wave),
          child: Transform.rotate(angle: widget.turn * wave, child: child),
        );
      },
    );
  }
}

/// Fades its child in and slides it up once, when the screen opens.
/// A higher [order] starts a little later, so the cards arrive one by one.
class Entrance extends StatefulWidget {
  const Entrance({super.key, required this.child, this.order = 0});

  final Widget child;
  final int order;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  static const _each = 70; // ms between two cards
  static const _move = 450; // ms for one card

  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _move + _each * widget.order),
  );

  // The delay is the first part of the controller's time, so no timer runs.
  late final Animation<double> _curve = CurvedAnimation(
    parent: _time,
    curve: Interval(
      _each * widget.order / (_move + _each * widget.order),
      1,
      curve: Curves.easeOutCubic,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_still(context)) {
      _time.value = 1;
    } else if (_time.isDismissed) {
      _time.forward();
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curve,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.12), end: Offset.zero)
            .animate(_curve),
        child: widget.child,
      ),
    );
  }
}

/// Shakes its child left and right each time [trigger] changes (a knock).
class Shake extends StatefulWidget {
  const Shake({super.key, required this.trigger, required this.child});

  final Object? trigger;
  final Widget child;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (widget.trigger != old.trigger && !_still(context)) {
      _time.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _time,
      child: widget.child,
      builder: (context, child) {
        final t = _time.value;
        // 4 quick swings that get smaller.
        final swing = math.sin(t * math.pi * 8) * (1 - t);
        return Transform.translate(
          offset: Offset(7 * swing, 0),
          child: Transform.rotate(angle: 0.12 * swing, child: child),
        );
      },
    );
  }
}

/// A soft round light behind its child that slowly grows and shrinks
/// ("breathes") while [on]. Used for the lamp and for alarms.
class Glow extends StatefulWidget {
  const Glow({
    super.key,
    required this.on,
    required this.color,
    required this.size,
    required this.child,
  });

  final bool on;
  final Color color;

  /// Diameter of the light.
  final double size;
  final Widget child;

  @override
  State<Glow> createState() => _GlowState();
}

class _GlowState extends State<Glow> with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  void _startOrStop() {
    if (widget.on && !_still(context)) {
      if (!_time.isAnimating) _time.repeat(reverse: true);
    } else {
      _time.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startOrStop();
  }

  @override
  void didUpdateWidget(Glow old) {
    super.didUpdateWidget(old);
    _startOrStop();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The child decides the size; the light is centred on it and spills
    // over its edges.
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: AnimatedOpacity(
            opacity: widget.on ? 1 : 0,
            duration: const Duration(milliseconds: 400),
            child: AnimatedBuilder(
              animation: _time,
              builder: (context, _) {
                final d = widget.size * (0.85 + 0.2 * _time.value);
                return OverflowBox(
                  minWidth: d,
                  maxWidth: d,
                  minHeight: d,
                  maxHeight: d,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          widget.color.withValues(alpha: 0.85),
                          widget.color.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

/// Shrinks a little while a finger is on it, so a tap feels physical.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(widget.enabled),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.95 : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
