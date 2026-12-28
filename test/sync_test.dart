import 'dart:convert';

import 'package:drone_spray_log/domain/billing.dart';
import 'package:drone_spray_log/domain/geo.dart';
import 'package:drone_spray_log/domain/log.dart';
import 'package:drone_spray_log/domain/sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

Book phone(String prefix) {
  final b = Book();
  b.add((o) => o.openJob('$prefix-J', details(farmer: 'Farmer $prefix')));
  b.add((o) => o.startSortie('$prefix-J', '$prefix-S'));
  return b;
}

void main() {
  test('export → import on another phone adds exactly the new entries', () {
    final a = phone('A');
    final other = Book()
      ..entries.addAll([
        Entry(
          id: 'b1',
          kind: EntryKind.job,
          subject: 'B-J',
          recordedAt: t0,
          data: details(farmer: 'Farmer B').toJson(),
        ),
      ]);
    final text = exportLog(a.entries, t0);
    final r = merge(other.entries, readExport(text));
    expect(r.added, 2);
    expect(r.alreadyHad, 0);
    expect(replay(r.merged).jobs.length, 2);
  });

  test('importing the same file twice adds nothing the second time', () {
    final a = phone('A');
    final text = exportLog(a.entries, t0);
    final once = merge(const [], readExport(text)).merged;
    final twice = merge(once, readExport(text));
    expect(twice.added, 0);
    expect(twice.alreadyHad, 2);
    expect(twice.merged.length, 2);
  });

  test('a same id with different content refuses the whole import', () {
    final a = phone('A');
    final text = exportLog(a.entries, t0).replaceFirst('Farmer A', 'Farmer Z');
    expect(() => merge(a.entries, readExport(text)), throwsFormatException);
  });

  test(
    'a cut-off, empty, foreign or miscounted file is refused, not read as empty',
    () {
      final text = exportLog(phone('A').entries, t0);
      expect(
        () => readExport(text.substring(0, text.length ~/ 2)),
        throwsFormatException,
      );
      expect(() => readExport(''), throwsFormatException);
      expect(() => readExport('{"hello":1}'), throwsFormatException);
      expect(() => readExport(exportLog(const [], t0)), throwsFormatException);
      expect(
        () => readExport(text.replaceFirst('"count": 2', '"count": 3')),
        throwsFormatException,
      );
    },
  );

  test(
    'both phones correcting the same job separately is flagged after merge',
    () {
      final a = phone('A');
      final base = [...a.entries];
      final orig = a.state.job('A-J')!.entryId;
      final onA = Entry(
        id: 'x1',
        kind: EntryKind.job,
        subject: 'A-J',
        recordedAt: t0.add(const Duration(hours: 1)),
        data: details(rate: 70000).toJson(),
        supersedes: [orig],
        reason: 'A',
      );
      final onB = Entry(
        id: 'x2',
        kind: EntryKind.job,
        subject: 'A-J',
        recordedAt: t0.add(const Duration(hours: 2)),
        data: details(rate: 60000).toJson(),
        supersedes: [orig],
        reason: 'B',
      );
      final merged = merge([
        ...base,
        onA,
      ], readExport(exportLog([...base, onB], t0))).merged;
      expect(billFor(replay(merged).job('A-J')!).isDraft, isTrue);
    },
  );

  test('a wrong-typed field is refused on import and never crashes replay', () {
    final a = Book();
    a.add((o) => o.openJob('J1', details()));
    a.add(
      (o) => o.setBoundary(
        'J1',
        Boundary.fromMeasure(measureBoundary(rectangle())),
      ),
    );
    final raw = jsonDecode(exportLog(a.entries, t0)) as Map<String, Object?>;
    final points =
        ((raw['entries'] as List)[1] as Map)['data']['points'] as List;
    (points[0] as Map)['lat'] = '12.52'; // still valid JSON, wrong type
    final text = jsonEncode(raw);
    expect(() => readExport(text), throwsFormatException);

    // A log already holding such an entry opens, and says what is wrong.
    final bad = Entry.fromJson((raw['entries'] as List)[1]);
    final s = replay([a.entries[0], bad]);
    expect(s.job('J1')!.boundary, isNull);
    expect(s.problems.single, contains('could not be read'));
  });
}
