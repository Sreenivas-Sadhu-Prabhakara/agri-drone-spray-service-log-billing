import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/log.dart';

/// What was found on the device at start-up.
class Loaded {
  const Loaded(this.entries, this.settings, {this.problem, this.unreadable});
  final List<Entry> entries;
  final Map<String, String> settings;

  /// Set when the saved log could not be read. The app then refuses to
  /// write, so the only copy is never overwritten with an empty log.
  final String? problem;
  final String? unreadable;
}

/// Reads and writes the log on the phone, as one JSON document under one
/// key. No server, no sync, no socket.
class LogRepository {
  LogRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a device that would not hand over storage.
  LogRepository.unavailable() : _prefs = null;

  static const String logKey = 'drone_spray_log.entries.v1';
  static const String settingsKey = 'drone_spray_log.settings.v1';

  /// Where an unreadable log is copied aside, untouched.
  static const String quarantineKey = 'drone_spray_log.entries.unreadable';

  final SharedPreferences? _prefs;
  bool get isPersistent => _prefs != null;

  Future<Loaded> load() async {
    final prefs = _prefs;
    if (prefs == null) return const Loaded([], {});
    final settings = <String, String>{};
    try {
      final s = prefs.getString(settingsKey);
      if (s != null) {
        final m = jsonDecode(s);
        if (m is Map) {
          m.forEach((k, v) => settings['$k'] = '$v');
        }
      }
    } on FormatException {
      // Settings are only defaults for new jobs; losing them loses no record.
    }
    final raw = prefs.getString(logKey);
    if (raw == null) return Loaded(const [], settings);
    try {
      final list = jsonDecode(raw);
      if (list is! List) throw const FormatException('not a list');
      return Loaded([for (final e in list) Entry.fromJson(e)], settings);
    } on FormatException catch (e) {
      await prefs.setString(quarantineKey, raw);
      return Loaded(
        const [],
        settings,
        problem:
            'The saved log on this phone could not be read (${e.message}). '
            'Nothing has been changed or deleted: a copy is kept aside. The '
            'app will not record anything until this is sorted out. Copy '
            'the unreadable data below and keep it safe.',
        unreadable: raw,
      );
    }
  }

  /// False if the platform refused to store it.
  Future<bool> saveEntries(List<Entry> entries) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.setString(
      logKey,
      jsonEncode([for (final e in entries) e.toJson()]),
    );
  }

  Future<bool> saveSettings(Map<String, String> s) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.setString(settingsKey, jsonEncode(s));
  }
}
