import 'package:drone_spray_log/domain/geo.dart';
import 'package:drone_spray_log/domain/log.dart';
import 'package:drone_spray_log/domain/ops.dart';

/// A made-up field near Mandya: 0.0006° of latitude by 0.0007° of
/// longitude from (12.5200, 76.9000). Its exact WGS84 area, from the closed
/// form for a latitude/longitude rectangle on the ellipsoid, is
/// 5050.045 m² = 1.24789 acres → 1248 milli-acres.
const lat0 = 12.5200;
const lng0 = 76.9000;
const fieldM2 = 5050.04544145834;

final t0 = DateTime.utc(2026, 12, 28, 3, 30); // 09:00 IST

GeoFix fix(double dLat, double dLng, {double? acc = 3, bool mocked = false}) =>
    GeoFix(
      lat: lat0 + dLat,
      lng: lng0 + dLng,
      at: t0,
      accuracyM: acc,
      mocked: mocked,
    );

List<GeoFix> rectangle({double? acc = 3}) => [
  fix(0, 0, acc: acc),
  fix(0, 0.0007, acc: acc),
  fix(0.0006, 0.0007, acc: acc),
  fix(0.0006, 0, acc: acc),
];

JobDetails details({
  String farmer = 'Farmer A',
  int rate = 65000,
  String uin = 'UA-TEST-0001',
  String rpc = 'RPC-TEST-01',
}) => JobDetails(
  farmerName: farmer,
  farmerPhone: '',
  village: 'Village X',
  fieldName: 'East plot',
  crop: 'Paddy',
  workDate: '2026-12-28',
  ratePaisePerAcre: rate,
  droneUin: uin,
  pilotName: 'Pilot P',
  rpcNumber: rpc,
);

SortieEnd endOf(
  String jobId, {
  int area = 1248,
  int batteries = 2,
  int water = 10000,
  DateTime? at,
  List<TankProduct>? products,
  bool labelChecked = true,
}) => SortieEnd(
  jobId: jobId,
  endedAt: at ?? t0.add(const Duration(minutes: 14)),
  areaMilliAcres: area,
  batteries: batteries,
  waterMilliL: water,
  products:
      products ??
      const [
        TankProduct(
          name: 'Product A',
          regNo: 'REG-A',
          qtyMilli: 60000,
          unit: QtyUnit.ml,
        ),
      ],
  labelChecked: labelChecked,
);

/// Applies changes one at a time against the replayed log, as the app does.
class Book {
  final List<Entry> entries = [];
  var _n = 0;
  var now = t0;

  LogState get state => replay(entries);

  Ops get ops =>
      Ops(state, id: () => 'e${(++_n).toString().padLeft(4, '0')}', now: now);

  Entry add(Entry Function(Ops o) f) {
    final e = f(ops);
    entries.add(e);
    now = now.add(const Duration(minutes: 1));
    return e;
  }
}
