import 'package:shared_preferences/shared_preferences.dart';

import 'door_event.dart';

/// What the app keeps on the phone between runs:
/// the temperature limit, the door log and the last board it connected to.
abstract class AppStorage {
  Future<int?> loadLimit();
  Future<void> saveLimit(int celsius);

  Future<List<DoorEvent>> loadDoorLog();
  Future<void> saveDoorLog(List<DoorEvent> events);

  Future<String?> loadLastDevice();
  Future<void> saveLastDevice(String address);
}

/// The real storage: Android's SharedPreferences (small key/value file).
class PrefsStorage implements AppStorage {
  static const _limitKey = 'limit';
  static const _doorLogKey = 'door_log';
  static const _lastDeviceKey = 'last_device';

  final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  @override
  Future<int?> loadLimit() => _prefs.getInt(_limitKey);

  @override
  Future<void> saveLimit(int celsius) => _prefs.setInt(_limitKey, celsius);

  @override
  Future<List<DoorEvent>> loadDoorLog() async {
    final lines = await _prefs.getStringList(_doorLogKey) ?? <String>[];
    return lines.map(DoorEvent.decode).whereType<DoorEvent>().toList();
  }

  @override
  Future<void> saveDoorLog(List<DoorEvent> events) =>
      _prefs.setStringList(_doorLogKey, events.map((e) => e.encode()).toList());

  @override
  Future<String?> loadLastDevice() => _prefs.getString(_lastDeviceKey);

  @override
  Future<void> saveLastDevice(String address) =>
      _prefs.setString(_lastDeviceKey, address);
}

/// Storage in memory only. Used by the tests.
class MemoryStorage implements AppStorage {
  int? limit;
  List<DoorEvent> doorLog = [];
  String? lastDevice;

  @override
  Future<int?> loadLimit() async => limit;

  @override
  Future<void> saveLimit(int celsius) async {
    limit = celsius;
  }

  @override
  Future<List<DoorEvent>> loadDoorLog() async => List.of(doorLog);

  @override
  Future<void> saveDoorLog(List<DoorEvent> events) async {
    doorLog = List.of(events);
  }

  @override
  Future<String?> loadLastDevice() async => lastDevice;

  @override
  Future<void> saveLastDevice(String address) async {
    lastDevice = address;
  }
}
