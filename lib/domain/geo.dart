import 'dart:math' as math;

import 'fixed.dart';

/// One reading from the phone's location service, frozen when it was taken.
/// Coordinates are WGS84 degrees; accuracy is the horizontal radius in metres
/// the platform reports. Coordinates are measurements, so they are doubles;
/// the area worked out from them is rounded once, to whole milli-acres,
/// before any money touches it.
class GeoFix {
  const GeoFix({
    required this.lat,
    required this.lng,
    required this.at,
    this.accuracyM,
    this.mocked = false,
  });

  final double lat;
  final double lng;

  /// When the fix was taken, UTC.
  final DateTime at;

  /// Null when the platform gave no accuracy figure.
  final double? accuracyM;

  /// True when Android says the position came from a mock-location app.
  final bool mocked;

  Map<String, Object?> toJson() => {
    'lat': lat,
    'lng': lng,
    'at': at.toUtc().toIso8601String(),
    'accuracyM': accuracyM,
    'mocked': mocked,
  };

  static GeoFix fromJson(Map<String, Object?> json) => GeoFix(
    lat: (json['lat'] as num).toDouble(),
    lng: (json['lng'] as num).toDouble(),
    at: DateTime.parse(json['at'] as String).toUtc(),
    accuracyM: (json['accuracyM'] as num?)?.toDouble(),
    mocked: json['mocked'] as bool? ?? false,
  );
}

bool isValidCoordinate(double lat, double lng) =>
    lat.isFinite &&
    lng.isFinite &&
    lat >= -90 &&
    lat <= 90 &&
    lng >= -180 &&
    lng <= 180 &&
    // 0,0 is in the Gulf of Guinea; for a field in India it only means "no fix".
    !(lat == 0 && lng == 0);

// WGS84 ellipsoid.
const double _a = 6378137.0;
const double _e2 = 0.00669437999014;

/// Consecutive points closer than this are one point (the operator stood
/// still and tapped twice). Metres.
const double samePointM = 0.5;

/// What a walked boundary measures, or why it measures nothing.
class BoundaryMeasure {
  const BoundaryMeasure({
    required this.points,
    required this.areaM2,
    required this.perimeterM,
    required this.problem,
    required this.meanAccuracyM,
    required this.mockedCount,
  });

  /// The points actually used, after near-duplicates were dropped.
  final List<GeoFix> points;
  final double areaM2;
  final double perimeterM;

  /// Null when the boundary is usable; otherwise the plain reason it is not.
  final String? problem;

  /// Null when any point had no accuracy figure.
  final double? meanAccuracyM;
  final int mockedCount;

  bool get ok => problem == null;

  /// The area, rounded half up to whole milli-acres (≈ 4 m²): the only
  /// rounding between the GPS and the bill.
  int get milliAcres => (areaM2 * 1000 * acreM2Den / acreM2Num).round();

  /// A rough band, perimeter × mean accuracy: how far GPS error alone could
  /// move the area. Null when accuracy is unknown for some point.
  double? get uncertaintyM2 {
    final acc = meanAccuracyM;
    return acc == null ? null : perimeterM * acc;
  }

  int? get uncertaintyMilliAcres {
    final u = uncertaintyM2;
    return u == null ? null : (u * 1000 * acreM2Den / acreM2Num).round();
  }
}

/// Measures the polygon closed by [raw] (the last point joins the first).
/// Projects onto a plane tangent at the mean latitude using the WGS84 radii
/// of curvature there, then applies the shoelace formula. Over a farm field
/// (under ~2 km across) the projection error is far below GPS error.
BoundaryMeasure measureBoundary(List<GeoFix> raw) {
  final pts = <GeoFix>[];
  for (final p in raw) {
    if (!isValidCoordinate(p.lat, p.lng)) {
      return _bad(raw, 'A point has no valid position (${p.lat}, ${p.lng}).');
    }
    if (pts.isNotEmpty && _dist(pts.last, p) < samePointM) continue;
    pts.add(p);
  }
  // A walk that ends where it started: drop the repeated first point.
  while (pts.length > 1 && _dist(pts.first, pts.last) < samePointM) {
    pts.removeLast();
  }
  if (pts.length < 3) {
    return _bad(
      pts,
      'Mark at least 3 separate corners. ${pts.length} distinct '
      '${pts.length == 1 ? 'point' : 'points'} so far.',
    );
  }
  final xy = _project(pts);
  var twice = 0.0;
  var perim = 0.0;
  for (var i = 0; i < xy.length; i++) {
    final p = xy[i];
    final q = xy[(i + 1) % xy.length];
    twice += p.$1 * q.$2 - q.$1 * p.$2;
    perim += math.sqrt(math.pow(q.$1 - p.$1, 2) + math.pow(q.$2 - p.$2, 2));
  }
  final crossing = _firstCrossing(xy);
  double? meanAcc;
  if (pts.every((p) => p.accuracyM != null)) {
    meanAcc = pts.map((p) => p.accuracyM!).reduce((a, b) => a + b) / pts.length;
  }
  final mocked = pts.where((p) => p.mocked).length;
  String? problem;
  if (crossing != null) {
    problem =
        'The boundary crosses itself (side ${crossing.$1 + 1} crosses side '
        '${crossing.$2 + 1}). Points must be marked in order around the '
        'field; a crossed outline gives a wrong area.';
  } else if (twice.abs() / 2 < 1) {
    problem = 'The points enclose no area: they lie on one line.';
  }
  return BoundaryMeasure(
    points: pts,
    areaM2: twice.abs() / 2,
    perimeterM: perim,
    problem: problem,
    meanAccuracyM: meanAcc,
    mockedCount: mocked,
  );
}

BoundaryMeasure _bad(List<GeoFix> pts, String why) => BoundaryMeasure(
  points: pts,
  areaM2: 0,
  perimeterM: 0,
  problem: why,
  meanAccuracyM: null,
  mockedCount: pts.where((p) => p.mocked).length,
);

double _rad(double d) => d * math.pi / 180;

List<(double, double)> _project(List<GeoFix> pts) {
  final lat0 = _rad(pts.map((p) => p.lat).reduce((a, b) => a + b) / pts.length);
  final lng0 = pts.first.lng;
  final s2 = math.pow(math.sin(lat0), 2);
  final n = _a / math.sqrt(1 - _e2 * s2); // prime vertical radius
  final m = _a * (1 - _e2) / math.pow(1 - _e2 * s2, 1.5); // meridional
  return [
    for (final p in pts)
      (n * math.cos(lat0) * _rad(p.lng - lng0), m * (_rad(p.lat) - lat0)),
  ];
}

double _dist(GeoFix a, GeoFix b) {
  final xy = _project([a, b]);
  return math.sqrt(
    math.pow(xy[1].$1 - xy[0].$1, 2) + math.pow(xy[1].$2 - xy[0].$2, 2),
  );
}

/// The first pair of non-adjacent sides that cross or touch, or null.
(int, int)? _firstCrossing(List<(double, double)> xy) {
  final n = xy.length;
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      // Sides sharing a corner are allowed to meet there.
      if (j == i + 1 || (i == 0 && j == n - 1)) continue;
      if (_segmentsMeet(xy[i], xy[(i + 1) % n], xy[j], xy[(j + 1) % n])) {
        return (i, j);
      }
    }
  }
  return null;
}

bool _segmentsMeet(
  (double, double) p1,
  (double, double) p2,
  (double, double) p3,
  (double, double) p4,
) {
  double cross((double, double) o, (double, double) a, (double, double) b) =>
      (a.$1 - o.$1) * (b.$2 - o.$2) - (a.$2 - o.$2) * (b.$1 - o.$1);
  bool onSeg((double, double) p, (double, double) q, (double, double) r) =>
      math.min(p.$1, r.$1) <= q.$1 &&
      q.$1 <= math.max(p.$1, r.$1) &&
      math.min(p.$2, r.$2) <= q.$2 &&
      q.$2 <= math.max(p.$2, r.$2);
  final d1 = cross(p3, p4, p1);
  final d2 = cross(p3, p4, p2);
  final d3 = cross(p1, p2, p3);
  final d4 = cross(p1, p2, p4);
  if (((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) &&
      ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))) {
    return true;
  }
  if (d1 == 0 && onSeg(p3, p1, p4)) return true;
  if (d2 == 0 && onSeg(p3, p2, p4)) return true;
  if (d3 == 0 && onSeg(p1, p3, p2)) return true;
  if (d4 == 0 && onSeg(p1, p4, p2)) return true;
  return false;
}

/// `12.971600, 77.594600`.
String formatLatLng(double lat, double lng) =>
    '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}';
