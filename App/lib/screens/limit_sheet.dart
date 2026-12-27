import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../art.dart';
import '../board_controller.dart';
import '../format.dart';
import '../motion.dart';
import '../theme.dart';
import '../ui.dart';

/// Opens the panel where the user chooses the temperature limit.
Future<void> showLimitSheet(BuildContext context, BoardController controller) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true, // lets the panel move above the keyboard
    useSafeArea: true,
    builder: (_) => _LimitSheet(controller: controller),
  );
}

class _LimitSheet extends StatefulWidget {
  const _LimitSheet({required this.controller});

  final BoardController controller;

  @override
  State<_LimitSheet> createState() => _LimitSheetState();
}

class _LimitSheetState extends State<_LimitSheet> {
  static const int minLimit = 0;
  static const int maxLimit = 150; // LM35 range

  /// Quick values, each with its own colour (like the chips in the design).
  static const List<(int, List<Color>)> quickLimits = [
    (20, Palette.teal),
    (25, Palette.pink),
    (30, Palette.orange),
    (35, Palette.purple),
    (40, Palette.hot),
  ];

  late final TextEditingController _input =
      TextEditingController(text: '${widget.controller.limit}');

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  /// The typed limit, or null if it is empty or out of range.
  int? get _value {
    final typed = int.tryParse(_input.text);
    if (typed == null || typed < minLimit || typed > maxLimit) return null;
    return typed;
  }

  void _show(int celsius) => setState(() {
        _input.text = '${celsius.clamp(minLimit, maxLimit)}';
      });

  void _step(int delta) {
    HapticFeedback.selectionClick();
    _show((_value ?? widget.controller.limit) + delta);
  }

  void _set(int celsius) {
    widget.controller.setLimit(celsius);
    Navigator.of(context).pop();
  }

  /// One line that says what the chosen limit will do.
  String _hint(int? limit) {
    final now = widget.controller.temperature;
    if (limit == null) return 'Enter a whole number from $minLimit to $maxLimit.';
    if (now == null) return 'The alert comes when it is warmer than this.';
    final reading = 'It is ${formatTemperature(now)} °C now';
    return now > limit
        ? '$reading, so the alert will start right away.'
        : '$reading, so there is no alert yet.';
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final value = _value;
    final willAlarm = value != null &&
        widget.controller.temperature != null &&
        widget.controller.temperature! > value;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom, // the keyboard
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: Float(
              height: 5,
              seconds: 2.4,
              turn: 0.12,
              child: ArtImage(Art.bell, size: 76),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Alert me above',
            style: text.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _StepButton(
                tooltip: 'Lower',
                icon: Icons.remove_rounded,
                onPressed: value == minLimit ? null : () => _step(-1),
              ),
              const SizedBox(width: 14),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 170),
                  child: TextField(
                    controller: _input,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(3),
                    ],
                    style: text.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: p.ink,
                    ),
                    decoration: InputDecoration(
                      suffixText: '°C',
                      filled: true,
                      fillColor: p.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              _StepButton(
                tooltip: 'Higher',
                icon: Icons.add_rounded,
                onPressed: value == maxLimit ? null : () => _step(1),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (quick, colors) in quickLimits)
                _QuickPill(
                  label: '$quick°',
                  colors: colors,
                  selected: value == quick,
                  onTap: () => _show(quick),
                ),
            ],
          ),
          const SizedBox(height: 14),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(
              _hint(value),
              key: ValueKey(_hint(value)),
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(
                color: value == null || willAlarm
                    ? Theme.of(context).colorScheme.error
                    : p.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 20),
          GradientButton(
            onPressed: value == null ? null : () => _set(value),
            child: const Text('Set limit'),
          ),
        ],
      ),
    );
  }
}

/// A large round − or + button.
class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Pressable(
      enabled: onPressed != null,
      child: IconButton(
        tooltip: tooltip,
        iconSize: 30,
        style: IconButton.styleFrom(
          backgroundColor: p.background,
          foregroundColor: Theme.of(context).colorScheme.primary,
          minimumSize: const Size(58, 58),
        ),
        onPressed: onPressed,
        icon: Icon(icon),
      ),
    );
  }
}

/// One quick value. Chosen = filled with its gradient.
class _QuickPill extends StatelessWidget {
  const _QuickPill({
    required this.label,
    required this.colors,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final List<Color> colors;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Pressable(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            gradient: diagonal(
              selected
                  ? colors
                  : [
                      colors.first.withValues(alpha: 0.22),
                      colors.last.withValues(alpha: 0.22),
                    ],
            ),
            shadows: selected ? glowShadow(colors) : null,
          ),
          child: Material(
            type: MaterialType.transparency,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected ? Colors.white : p.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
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
