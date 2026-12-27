import 'package:material_ui/material_ui.dart';

import '../art.dart';
import '../board_controller.dart';
import '../door_event.dart';
import '../format.dart';
import '../motion.dart';
import '../theme.dart';
import '../ui.dart';

/// Every door opening and closing, newest first, with the phone's time,
/// grouped by day. The list is saved on the phone, so it is still there
/// after a restart.
class DoorLogScreen extends StatelessWidget {
  const DoorLogScreen({super.key, required this.controller});

  final BoardController controller;

  Future<void> _confirmClear(BuildContext context) async {
    final count = controller.doorLog.length;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete the door log?'),
        content: Text(
          count == 1
              ? 'The saved event will be removed. This cannot be undone.'
              : 'All $count saved events will be removed. '
                    'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes == true) await controller.clearDoorLog();
  }

  /// Splits the events (newest first) into one list per day.
  static List<List<DoorEvent>> _byDay(List<DoorEvent> events) {
    final days = <List<DoorEvent>>[];
    for (final event in events) {
      if (days.isEmpty || !isSameDay(days.last.first.time, event.time)) {
        days.add([event]);
      } else {
        days.last.add(event);
      }
    }
    return days;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final events = controller.doorLog;
        final days = _byDay(events);
        final now = DateTime.now();
        return Scaffold(
          appBar: AppBar(
            title: const Text('Door log'),
            actions: [
              IconButton(
                tooltip: 'Delete all',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: events.isEmpty ? null : () => _confirmClear(context),
              ),
            ],
          ),
          body: Backdrop(
            child: events.isEmpty
                ? const _EmptyLog()
                : Entrance(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 600),
                        child: ListView.builder(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            4,
                            16,
                            24 + MediaQuery.paddingOf(context).bottom,
                          ),
                          itemCount: days.length,
                          itemBuilder: (context, i) => _Day(
                            title: formatDayTitle(days[i].first.time, now),
                            events: days[i],
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        );
      },
    );
  }
}

/// One day: its title and a white card with that day's events.
class _Day extends StatelessWidget {
  const _Day({required this.title, required this.events});

  final String title;
  final List<DoorEvent> events;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 10),
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: primary, fontWeight: FontWeight.w800),
            ),
          ),
          SoftCard(
            radius: 24,
            child: Column(
              children: [
                for (var i = 0; i < events.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 72),
                  _EventRow(events[i]),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow(this.event);

  final DoorEvent event;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 18, 8),
      child: Row(
        children: [
          DoorArt(open: event.opened, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              event.opened ? 'Opened' : 'Closed',
              style: text.titleMedium?.copyWith(
                color: event.opened ? p.careful : p.good,
              ),
            ),
          ),
          Text(
            formatTime(event.time),
            style: text.titleMedium?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyLog extends StatelessWidget {
  const _EmptyLog();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Float(
              height: 8,
              seconds: 3,
              child: ArtImage(Art.door, size: 120),
            ),
            const SizedBox(height: 20),
            Text('Nothing saved yet', style: text.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'While the app is connected, every opening and closing '
              'of the door appears here with its time.',
              textAlign: TextAlign.center,
              style: text.bodyLarge?.copyWith(color: p.muted),
            ),
          ],
        ),
      ),
    );
  }
}
