import 'package:drone_spray_log/domain/geo.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  test('a walked rectangle matches the exact ellipsoid area', () {
    final m = measureBoundary(rectangle());
    expect(m.ok, isTrue);
    // Tangent-plane shoelace vs the closed-form ellipsoid area: within 0.1 m².
    expect(m.areaM2, closeTo(fieldM2, 0.1));
    expect(m.milliAcres, 1248);
  });

  test('the same field walked the other way round gives the same area', () {
    expect(measureBoundary(rectangle().reversed.toList()).milliAcres, 1248);
  });

  test('closing on the first point and double taps change nothing', () {
    final r = rectangle();
    final m = measureBoundary([r[0], r[0], r[1], r[2], r[2], r[3], r[0]]);
    expect(m.points.length, 4);
    expect(m.milliAcres, 1248);
  });

  test('a crossed (bow-tie) outline is refused, not measured small', () {
    final r = rectangle();
    final m = measureBoundary([r[0], r[1], r[3], r[2]]);
    expect(m.ok, isFalse);
    expect(m.problem, contains('crosses itself'));
  });

  test('fewer than 3 distinct corners measure nothing', () {
    final r = rectangle();
    final m = measureBoundary([r[0], r[1], r[1]]);
    expect(m.ok, isFalse);
    expect(m.problem, contains('2 distinct points'));
  });

  test('points on one line enclose no area', () {
    final m = measureBoundary([fix(0, 0), fix(0, 0.0003), fix(0, 0.0007)]);
    expect(m.ok, isFalse);
  });

  test('no position (0,0) is refused', () {
    final m = measureBoundary([...rectangle(), GeoFix(lat: 0, lng: 0, at: t0)]);
    expect(m.problem, contains('no valid position'));
  });

  test('the accuracy band is perimeter × mean accuracy', () {
    final m = measureBoundary(rectangle(acc: 3));
    // Perimeter 284.917 m × 3 m = 854.75 m² = 211 milli-acres.
    expect(m.perimeterM, closeTo(284.917, 0.01));
    expect(m.uncertaintyMilliAcres, 211);
  });

  test('one point without accuracy makes the band unknown, not zero', () {
    final r = rectangle();
    final m = measureBoundary([...r.take(3), fix(0.0006, 0, acc: null)]);
    expect(m.uncertaintyMilliAcres, isNull);
  });

  test('mocked points are counted', () {
    final r = rectangle();
    final m = measureBoundary([...r.take(3), fix(0.0006, 0, mocked: true)]);
    expect(m.mockedCount, 1);
  });
}
