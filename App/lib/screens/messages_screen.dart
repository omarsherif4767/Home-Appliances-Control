import 'package:material_ui/material_ui.dart';

import '../board_controller.dart';
import '../format.dart';
import '../theme.dart';
import '../ui.dart';

/// Every line sent to and received from the board, like a chat: the app's
/// lines are on the right, the board's on the left. Handy to check the
/// protocol and to send a command by hand (e.g. STATUS?).
class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key, required this.controller});

  final BoardController controller;

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  final TextEditingController _input = TextEditingController();

  /// TEMP arrives every second and would push everything else away.
  bool _hideTemp = true;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  /// The board knows only capital letters, so "lamp:1" is sent as "LAMP:1".
  void _send() {
    widget.controller.sendRaw(_input.text.toUpperCase());
    _input.clear();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final lines = c.traffic
            .where((l) => !_hideTemp || l.sent || !l.text.startsWith('TEMP:'))
            .toList();
        return Scaffold(
          appBar: AppBar(title: const Text('Messages')),
          body: Backdrop(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilterChip(
                          label: const Text('Hide TEMP'),
                          selected: _hideTemp,
                          onSelected: (hide) => setState(() => _hideTemp = hide),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.send_rounded),
                          label: const Text('STATUS?'),
                          onPressed: c.isConnected ? c.refresh : null,
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: lines.isEmpty
                      ? Center(
                          child: Text(
                            'No messages yet',
                            style: TextStyle(color: p.muted),
                          ),
                        )
                      : ListView.builder(
                          reverse: true, // newest at the bottom, starts there
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                          itemCount: lines.length,
                          itemBuilder: (context, i) =>
                              _Bubble(lines[lines.length - 1 - i]),
                        ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 12, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _input,
                            textCapitalization: TextCapitalization.characters,
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: InputDecoration(
                              hintText: 'Command, e.g. LAMP:1',
                              filled: true,
                              fillColor: p.card,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 14,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            onSubmitted: (_) => _send(),
                          ),
                        ),
                        const SizedBox(width: 10),
                        _SendButton(onPressed: c.isConnected ? _send : null),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Send',
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: diagonal(Palette.purple),
          boxShadow: glowShadow(Palette.purple),
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: const SizedBox(
              width: 52,
              height: 52,
              child: Icon(Icons.send_rounded, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

/// One line: right and purple when the app sent it, left and white when the
/// board did.
class _Bubble extends StatelessWidget {
  const _Bubble(this.line);

  final TrafficLine line;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final sent = line.sent;
    final textColor = sent ? Colors.white : p.ink;
    return Semantics(
      label: sent ? 'App' : 'Board',
      child: Align(
        alignment: sent ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: sent ? null : p.card,
            gradient: sent ? diagonal(Palette.purple) : null,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(sent ? 18 : 4),
              bottomRight: Radius.circular(sent ? 4 : 18),
            ),
            boxShadow: [
              BoxShadow(
                color: p.shadow,
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Text(
                line.text.isEmpty ? '(empty line)' : line.text,
                style: text.bodyMedium?.copyWith(
                  fontFamily: 'monospace',
                  color: textColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                formatTime(line.time),
                style: text.bodySmall?.copyWith(
                  color: textColor.withValues(alpha: 0.75),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
