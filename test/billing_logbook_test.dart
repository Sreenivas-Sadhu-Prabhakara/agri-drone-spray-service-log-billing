import 'package:drone_spray_log/domain/billing.dart';
import 'package:drone_spray_log/domain/geo.dart';
import 'package:drone_spray_log/domain/log.dart';
import 'package:drone_spray_log/domain/logbook.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

Book jobWithBoundary({List<GeoFix>? pts, Boundary? typed}) {
  final b = Book();
  b.add((o) => o.openJob('J1', details()));
  b.add(
    (o) => o.setBoundary(
      'J1',
      typed ?? Boundary.fromMeasure(measureBoundary(pts ?? rectangle())),
    ),
  );
  return b;
}

void sortie(Book b, String id, SortieEnd Function(DateTime start) end) {
  b.add((o) => o.startSortie('J1', id));
  final start = b.state.job('J1')!.sorties.last.start.startedAt;
  b.add((o) => o.endSortie(id, end(start)));
}

void main() {
  test('no field area → no amount and a draft, never a ₹0 bill', () {
    final b = Book();
    b.add((o) => o.openJob('J1', details()));
    final bill = billFor(b.state.job('J1')!);
    expect(bill.amountPaise, isNull);
    expect(bill.balancePaise, isNull);
    expect(bill.isDraft, isTrue);
    expect(billText(bill, operatorName: ''), contains('NOT RECORDED'));
    expect(billText(bill, operatorName: ''), startsWith('*** DRAFT'));
  });

  test('a mocked GPS point makes the bill a draft', () {
    final r = rectangle();
    final b = jobWithBoundary(
      pts: [...r.take(3), fix(0.0006, 0, mocked: true)],
    );
    final bill = billFor(b.state.job('J1')!);
    expect(bill.isDraft, isTrue);
    expect(bill.notes.any((n) => n.message.contains('mock-location')), isTrue);
  });

  test('a typed area bills but says it carries no measurement', () {
    final b = jobWithBoundary(
      typed: const Boundary(method: AreaMethod.typed, milliAcres: 2000),
    );
    final bill = billFor(b.state.job('J1')!);
    expect(bill.amountPaise, 130000);
    expect(bill.notes.any((n) => n.message.contains('typed in')), isTrue);
  });

  test(
    'sorties adding to more than the field (beyond the GPS band) are flagged',
    () {
      final b = jobWithBoundary();
      // Field 1.248 ac ± 0.211 ac; sorties 0.8 + 0.7 = 1.5 ac > 1.459.
      sortie(
        b,
        'S1',
        (s) => endOf('J1', area: 800, at: s.add(const Duration(minutes: 9))),
      );
      sortie(
        b,
        'S2',
        (s) => endOf('J1', area: 700, at: s.add(const Duration(minutes: 9))),
      );
      final bill = billFor(b.state.job('J1')!);
      expect(bill.sortieMilliAcres, 1500);
      expect(bill.notes.any((n) => n.message.contains('more than')), isTrue);
      expect(bill.amountPaise, 81120); // still the field area
    },
  );

  test('sorties within the GPS band raise nothing', () {
    final b = jobWithBoundary();
    sortie(
      b,
      'S1',
      (s) => endOf('J1', area: 1300, at: s.add(const Duration(minutes: 9))),
    );
    final bill = billFor(b.state.job('J1')!);
    expect(bill.notes, isEmpty);
    expect(bill.isDraft, isFalse);
  });

  test(
    'the bill text shows the points, the band, the sum and the rounding',
    () {
      final b = jobWithBoundary();
      sortie(
        b,
        'S1',
        (s) => endOf('J1', at: s.add(const Duration(minutes: 9))),
      );
      final t = billText(billFor(b.state.job('J1')!), operatorName: 'Op');
      expect(t, contains('Field area: 1.248 acres (0.5050 ha)'));
      expect(t, contains('4 points, ± 0.211 ac from GPS accuracy'));
      expect(t, contains('1. 12.520000, 76.900000 ±3 m'));
      expect(t, contains('₹650.00 × 1.248 acres = ₹811.20'));
      expect(t, contains('Balance due: ₹811.20'));
      expect(t, isNot(contains('DRAFT')));
    },
  );

  test('logbook: dose, water and batteries per acre are exact', () {
    final b = jobWithBoundary();
    sortie(
      b,
      'S1',
      (s) => endOf(
        'J1',
        area: 1600,
        batteries: 2,
        water: 16000,
        at: s.add(const Duration(minutes: 12)),
        products: const [
          TankProduct(
            name: 'Product A',
            regNo: 'REG-A',
            qtyMilli: 150000,
            unit: QtyUnit.ml,
          ),
          TankProduct(
            name: 'Product B',
            regNo: '',
            qtyMilli: 100000,
            unit: QtyUnit.g,
          ),
        ],
      ),
    );
    final book = logbookOf(b.state);
    final r = book.rows.single;
    expect(r.minutes, 12);
    expect(r.batteriesPerAcreE2, 125); // 2 / 1.6 = 1.25
    expect(r.waterPerAcreMilliL, 10000); // 16 L / 1.6 ac = 10 L/ac
    expect(
      r.dosePerAcreMilli(r.end.products.first),
      93750,
    ); // 150/1.6 = 93.75 ml/ac
    final csv = sortieCsv(book).trim().split('\n');
    expect(csv.length, 3); // header + one line per product
    expect(csv[1], contains('UA-TEST-0001'));
    expect(csv[1], contains(',93.75,'));
    expect(csv[2], contains(',Product B,,100,g,62.5,'));
  });

  test('chemicals typed two ways are one total, with both spellings shown', () {
    final b = jobWithBoundary();
    sortie(
      b,
      'S1',
      (s) => endOf(
        'J1',
        area: 600,
        at: s.add(const Duration(minutes: 5)),
        products: const [
          TankProduct(
            name: 'Product A',
            regNo: 'REG-A',
            qtyMilli: 50000,
            unit: QtyUnit.ml,
          ),
        ],
      ),
    );
    sortie(
      b,
      'S2',
      (s) => endOf(
        'J1',
        area: 600,
        at: s.add(const Duration(minutes: 5)),
        products: const [
          TankProduct(
            name: 'product-a ',
            regNo: '',
            qtyMilli: 40000,
            unit: QtyUnit.ml,
          ),
          TankProduct(
            name: 'Product A',
            regNo: 'REG-A',
            qtyMilli: 5000,
            unit: QtyUnit.g,
          ),
        ],
      ),
    );
    final c = logbookOf(b.state).chemicals.single;
    expect(c.mlMilli, 90000);
    expect(c.gMilli, 5000); // ml and g are never added together
    expect(c.uses, 3);
    expect(c.flags.join(), contains('typed 2 ways'));
    expect(c.flags.join(), contains('missing on 1 of 3'));
    expect(
      chemicalCsv(logbookOf(b.state)),
      contains('Product A,Product A / product-a,REG-A,3,90,5,1.800,'),
    );
  });

  test('label check not stated shows as NO in the log, never blank', () {
    final b = jobWithBoundary();
    sortie(
      b,
      'S1',
      (s) => endOf(
        'J1',
        labelChecked: false,
        at: s.add(const Duration(minutes: 5)),
      ),
    );
    final book = logbookOf(b.state);
    expect(book.labelUncheckedCount, 1);
    expect(sortieCsv(book), contains(',NO,'));
  });

  test('a corrected sortie carries its reason into the logbook', () {
    final b = jobWithBoundary();
    sortie(b, 'S1', (s) => endOf('J1', at: s.add(const Duration(minutes: 5))));
    final start = b.state.job('J1')!.sorties.single.start.startedAt;
    b.add(
      (o) => o.endSortie(
        'S1',
        endOf('J1', area: 1200, at: start.add(const Duration(minutes: 5))),
        reason: 'Typo in area',
      ),
    );
    expect(sortieCsv(logbookOf(b.state)), contains('Typo in area'));
  });

  test('a cell starting with = is not run as a formula', () {
    final b = Book();
    b.add((o) => o.openJob('J1', details(farmer: '=HYPERLINK("x")')));
    b.add((o) => o.startSortie('J1', 'S1'));
    final start = b.state.job('J1')!.sorties.single.start.startedAt;
    b.add(
      (o) => o.endSortie(
        'S1',
        endOf('J1', at: start.add(const Duration(minutes: 5))),
      ),
    );
    expect(sortieCsv(logbookOf(b.state)), contains('"\'=HYPERLINK(""x"")"'));
  });

  test('open sorties are counted, not logged as done', () {
    final b = jobWithBoundary();
    b.add((o) => o.startSortie('J1', 'S1'));
    final book = logbookOf(b.state);
    expect(book.rows, isEmpty);
    expect(book.openSorties, 1);
  });
}
