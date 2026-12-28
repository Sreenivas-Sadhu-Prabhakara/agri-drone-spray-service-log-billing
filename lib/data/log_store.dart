import 'dart:math';

import 'package:flutter/foundation.dart';

import '../domain/log.dart';
import '../domain/ops.dart';
import 'log_repository.dart';

/// Holds the log the app is showing. Every change is a new entry: it is
/// written to the phone first, and only once the write succeeded does the
/// app show it. All rules live in `lib/domain`.
class LogStore extends ChangeNotifier {
  LogStore(this._repository, [Loaded? loaded])
    : _entries = loaded?.entries ?? const [],
      settings = Map.of(loaded?.settings ?? const {}),
      loadProblem = loaded?.problem,
      unreadable = loaded?.unreadable {
    _state = replay(_entries);
  }

  final LogRepository _repository;
  List<Entry> _entries;
  late LogState _state;
  LogState get state => _state;
  List<Entry> get entries => _entries;

  final Map<String, String> settings;
  final String? loadProblem;
  final String? unreadable;

  bool get isPersistent => _repository.isPersistent;

  /// Clock and id source; tests replace the clock.
  DateTime Function() clock = () => DateTime.now().toUtc();
  final Random _rnd = Random.secure();

  /// Unique across phones, so two exports can be merged.
  String newId(String prefix) {
    final stamp = clock().microsecondsSinceEpoch.toRadixString(36);
    final r = List.generate(
      6,
      (_) => _rnd.nextInt(36).toRadixString(36),
    ).join();
    return '$prefix-$stamp-$r';
  }

  /// Builds one entry against the current state and appends it. Returns the
  /// refusal message, or null when it was saved.
  Future<String?> append(Entry Function(Ops ops) build) async {
    if (loadProblem != null) {
      return 'Recording is stopped: the saved log could not be read.';
    }
    final Entry e;
    try {
      e = build(Ops(_state, id: () => newId('e'), now: clock()));
    } on LogException catch (x) {
      return x.message;
    }
    return _commit([..._entries, e]);
  }

  /// Replaces the whole list (an import that only added entries).
  Future<String?> appendAll(List<Entry> merged) {
    if (loadProblem != null) {
      return Future.value(
        'Recording is stopped: the saved log could not be read.',
      );
    }
    return _commit(merged);
  }

  Future<String?> _commit(List<Entry> next) async {
    if (!isPersistent) {
      return 'This phone gave the app no storage, so nothing can be kept.';
    }
    if (!await _repository.saveEntries(next)) {
      return 'This phone would not store the change. Nothing was recorded.';
    }
    _entries = List.unmodifiable(next);
    _state = replay(_entries);
    notifyListeners();
    return null;
  }

  Future<void> saveSettings(Map<String, String> s) async {
    settings
      ..clear()
      ..addAll(s);
    await _repository.saveSettings(settings);
    notifyListeners();
  }
}
