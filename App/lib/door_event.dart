/// One door opening or closing, stamped with the phone's clock.
class DoorEvent {
  const DoorEvent({required this.opened, required this.time});

  final bool opened;
  final DateTime time;

  /// Saved as text, e.g. "OPEN|2026-12-06T14:32:05.000"
  String encode() => '${opened ? 'OPEN' : 'CLOSED'}|${time.toIso8601String()}';

  /// Reads the text back. Returns null if it is damaged.
  static DoorEvent? decode(String text) {
    final parts = text.split('|');
    if (parts.length != 2) return null;
    final time = DateTime.tryParse(parts[1]);
    if (time == null) return null;
    if (parts[0] == 'OPEN') return DoorEvent(opened: true, time: time);
    if (parts[0] == 'CLOSED') return DoorEvent(opened: false, time: time);
    return null;
  }
}
