import 'dart:convert';

import 'log.dart';

/// "Sync later", without a server: export the whole log from one phone as a
/// file, import it on another (or on the same phone after a reinstall).
/// Import only ever ADDS entries it has not seen; it never overwrites,
/// edits or deletes one. Two phones do not sync by themselves.
const String exportFormat = 'openmsme-drone-spray-log';
const int exportVersion = 1;

String exportLog(List<Entry> entries, DateTime now) =>
    const JsonEncoder.withIndent(' ').convert({
      'format': exportFormat,
      'version': exportVersion,
      'exportedAt': now.toUtc().toIso8601String(),
      'count': entries.length,
      'entries': [for (final e in entries) e.toJson()],
    });

class MergeResult {
  const MergeResult(this.merged, this.added, this.alreadyHad);
  final List<Entry> merged;
  final int added;
  final int alreadyHad;
}

/// Reads an exported file; throws [FormatException] for anything that is not
/// a complete, readable export. An export holding no entries is refused
/// too, so a cut-off or empty file can never look like "nothing to add".
List<Entry> readExport(String text) {
  final t = text.trim();
  if (t.isEmpty) throw const FormatException('The text is empty.');
  final Object? raw;
  try {
    raw = jsonDecode(t);
  } on FormatException {
    throw const FormatException(
      'This is not a complete export. It may have been cut off when copied.',
    );
  }
  if (raw is! Map || raw['format'] != exportFormat) {
    throw const FormatException('This is not a Drone Spray Log export.');
  }
  if (raw['version'] != exportVersion) {
    throw FormatException(
      'This export is version ${raw['version']}; this app reads version '
      '$exportVersion. Update the app on this phone first.',
    );
  }
  final list = raw['entries'];
  if (list is! List) throw const FormatException('The export has no entries.');
  if (raw['count'] != list.length) {
    throw FormatException(
      'The export says it holds ${raw['count']} entries but ${list.length} '
      'are here. It is incomplete; export it again.',
    );
  }
  if (list.isEmpty) {
    throw const FormatException('The export holds no entries.');
  }
  final entries = [for (final e in list) Entry.fromJson(e)];
  for (final e in entries) {
    try {
      checkPayload(e);
    } on FormatException catch (x) {
      throw FormatException(
        'Entry ${e.id} in the export cannot be read (${x.message}). The file '
        'is damaged or was edited.',
      );
    }
  }
  return entries;
}

/// Adds every entry of [incoming] that [mine] does not already hold. An id
/// present on both sides with different content is refused outright,
/// nothing merged: that is a damaged or altered file, not new work.
MergeResult merge(List<Entry> mine, List<Entry> incoming) {
  final have = {for (final e in mine) e.id: e};
  final add = <Entry>[];
  var dup = 0;
  final seen = <String>{};
  for (final e in incoming) {
    if (!seen.add(e.id)) {
      throw FormatException('Entry ${e.id} appears twice in the export.');
    }
    final mineE = have[e.id];
    if (mineE == null) {
      add.add(e);
    } else if (mineE.canonical == e.canonical) {
      dup++;
    } else {
      throw FormatException(
        'Entry ${e.id} is in both logs with different content. Nothing was '
        'imported. The file may have been edited.',
      );
    }
  }
  return MergeResult([...mine, ...add], add.length, dup);
}
