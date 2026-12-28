import 'dart:convert';

import 'package:drone_spray_log/domain/billing.dart';
import 'package:drone_spray_log/domain/geo.dart';
import 'package:drone_spray_log/domain/log.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// One job, a GPS boundary, one sortie, one payment.
Book sampleBook() {
  final b = Book();
  b.add((o) => o.openJob('J1', details()));
  b.add(
    (o) =>
        o.setBoundary('J1', Boundary.fromMeasure(measureBoundary(rectangle()))),
  );
  b.add((o) => o.startSortie('J1', 'S1'));
  b.add(
    (o) =>
        o.endSortie('S1', endOf('J1', at: t0.add(const Duration(minutes: 20)))),
  );
  b.add(
    (o) => o.recordPayment(
      'P1',
      const Payment(
        jobId: 'J1',
        amountPaise: 50000,
        paidOn: '2026-12-28',
        method: 'UPI',
        note: '',
      ),
    ),
  );
  return b;
}

void main() {
  test('a job replays into a bill: ₹650 × 1.248 ac = ₹811.20, ₹311.20 due', () {
    final bill = billFor(sampleBook().state.job('J1')!);
    expect(bill.billedMilliAcres, 1248);
    expect(bill.amountPaise, 81120);
    expect(bill.paidPaise, 50000);
    expect(bill.balancePaise, 31120);
    expect(bill.isDraft, isFalse);
  });

  test('replay order does not change the totals (late correction too)', () {
    final b = sampleBook();
    b.add(
      (o) =>
          o.correctJob('J1', details(rate: 70000), 'Agreed ₹700 with farmer'),
    );
    final inOrder = billFor(b.state.job('J1')!);
    expect(inOrder.amountPaise, 87360); // 700 × 1.248
    for (final order in [
      b.entries.reversed.toList(),
      [...b.entries]..shuffle(),
    ]) {
      final j = replay(order).job('J1')!;
      expect(billFor(j).amountPaise, 87360);
      expect(billFor(j).balancePaise, 37360);
    }
  });

  test('a correction keeps the original in the log and needs a reason', () {
    final b = sampleBook();
    expect(
      () => b.add((o) => o.correctJob('J1', details(rate: 70000), ' ')),
      throwsA(isA<LogException>()),
    );
    final c = b.add(
      (o) => o.correctJob('J1', details(rate: 70000), 'Rate agreed'),
    );
    expect(b.entries.where((e) => e.kind == EntryKind.job).length, 2);
    expect(c.supersedes, [b.entries.first.id]);
    expect(b.state.job('J1')!.corrections, 1);
  });

  test('re-walking the boundary supersedes the old area, with a reason', () {
    final b = sampleBook();
    final half = [
      fix(0, 0),
      fix(0, 0.00035),
      fix(0.0006, 0.00035),
      fix(0.0006, 0),
    ];
    final bd = Boundary.fromMeasure(measureBoundary(half));
    expect(
      () => b.add((o) => o.setBoundary('J1', bd)),
      throwsA(isA<LogException>()),
    );
    b.add((o) => o.setBoundary('J1', bd, reason: 'Only half was sprayed'));
    expect(b.state.job('J1')!.boundary!.milliAcres, 624);
  });

  test('the rate and drone are snapshots in the job, not live settings', () {
    final b = sampleBook();
    final raw = b.entries.first.data;
    expect(raw['ratePaisePerAcre'], 65000);
    expect(raw['droneUin'], 'UA-TEST-0001');
    expect(raw['rpcNumber'], 'RPC-TEST-01');
  });

  test('a job cannot be created without drone UIN or pilot RPC', () {
    final b = Book();
    expect(
      () => b.add((o) => o.openJob('J', details(uin: ''))),
      throwsA(isA<LogException>()),
    );
    expect(
      () => b.add((o) => o.openJob('J', details(rpc: ' '))),
      throwsA(isA<LogException>()),
    );
  });

  test('voiding a job that still has sorties and payments names them', () {
    final b = sampleBook();
    expect(
      () => b.add((o) => o.voidRecord('J1', 'wrong farmer')),
      throwsA(
        isA<LogException>().having(
          (e) => e.message,
          'message',
          allOf(contains('1 sortie(s)'), contains('1 payment(s)')),
        ),
      ),
    );
  });

  test('voiding a payment removes it from the bill but not from the log', () {
    final b = sampleBook();
    b.add((o) => o.voidRecord('P1', 'Entered twice'));
    expect(billFor(b.state.job('J1')!).paidPaise, 0);
    expect(
      b.entries.any((e) => e.subject == 'P1' && e.kind == EntryKind.payment),
      isTrue,
    );
  });

  test('voiding a sortie takes both its start and end out', () {
    final b = sampleBook();
    b.add((o) => o.voidRecord('S1', 'Test flight, not spraying'));
    final j = b.state.job('J1')!;
    expect(j.sorties, isEmpty);
    expect(j.problems, isEmpty);
  });

  test(
    'only one open sortie per job; an open sortie makes the bill a draft',
    () {
      final b = sampleBook();
      b.add((o) => o.startSortie('J1', 'S2'));
      expect(
        () => b.add((o) => o.startSortie('J1', 'S3')),
        throwsA(isA<LogException>()),
      );
      expect(billFor(b.state.job('J1')!).isDraft, isTrue);
    },
  );

  test('a sortie cannot end before it started', () {
    final b = Book();
    b.add((o) => o.openJob('J1', details()));
    b.add((o) => o.startSortie('J1', 'S1'));
    expect(
      () => b.add(
        (o) => o.endSortie(
          'S1',
          endOf('J1', at: t0.subtract(const Duration(minutes: 1))),
        ),
      ),
      throwsA(isA<LogException>()),
    );
  });

  test(
    'correcting an ended sortie needs a reason and replaces its figures',
    () {
      final b = sampleBook();
      final fixd = endOf(
        'J1',
        area: 1200,
        at: t0.add(const Duration(minutes: 20)),
      );
      expect(
        () => b.add((o) => o.endSortie('S1', fixd)),
        throwsA(isA<LogException>()),
      );
      b.add((o) => o.endSortie('S1', fixd, reason: 'Controller showed 1.2 ac'));
      final s = b.state.job('J1')!.sorties.single;
      expect(s.end!.areaMilliAcres, 1200);
      expect(s.corrected, isTrue);
    },
  );

  test('a payment over the balance is refused', () {
    final b = sampleBook();
    expect(
      () => b.add(
        (o) => o.recordPayment(
          'P2',
          const Payment(
            jobId: 'J1',
            amountPaise: 31121,
            paidOn: '2026-12-28',
            method: '',
            note: '',
          ),
        ),
      ),
      throwsA(isA<LogException>()),
    );
  });

  test('two separate corrections of one record (two phones) make a draft', () {
    final b = sampleBook();
    final base = b.state;
    final orig = base.job('J1')!.entryId;
    b.entries.add(
      Entry(
        id: 'phoneA',
        kind: EntryKind.job,
        subject: 'J1',
        recordedAt: t0.add(const Duration(hours: 1)),
        data: details(rate: 70000).toJson(),
        supersedes: [orig],
        reason: 'A',
      ),
    );
    b.entries.add(
      Entry(
        id: 'phoneB',
        kind: EntryKind.job,
        subject: 'J1',
        recordedAt: t0.add(const Duration(hours: 2)),
        data: details(rate: 60000).toJson(),
        supersedes: [orig],
        reason: 'B',
      ),
    );
    final bill = billFor(b.state.job('J1')!);
    expect(bill.isDraft, isTrue);
    expect(bill.notes.first.message, contains('2 different versions'));

    // One more correction settles it: it supersedes both versions.
    final c = b.add(
      (o) => o.correctJob('J1', details(rate: 70000), 'Settled: 700'),
    );
    expect(c.supersedes.toSet(), {'phoneA', 'phoneB'});
    final settled = billFor(b.state.job('J1')!);
    expect(settled.isDraft, isFalse);
    expect(settled.amountPaise, 87360);
  });

  test('an entry that survives a JSON round trip is identical', () {
    final b = sampleBook();
    for (final e in b.entries) {
      expect(Entry.fromJson(jsonDecode(e.canonical)).canonical, e.canonical);
    }
  });

  test('a damaged entry is refused, not read as blank', () {
    expect(
      () => Entry.fromJson({'id': 'x', 'kind': 'job'}),
      throwsFormatException,
    );
    expect(
      () => Entry.fromJson({
        'id': 'x',
        'kind': 'nope',
        'subject': 's',
        'recordedAt': '2026-01-01T00:00:00Z',
        'data': {},
      }),
      throwsFormatException,
    );
  });
}
