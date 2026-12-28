import 'dates.dart';
import 'fixed.dart';
import 'geo.dart';
import 'log.dart';

/// The running sortie-and-chemical logbook.
///
/// THE COLUMN LAYOUT IN THIS FILE IS THIS TOOL'S OWN WORKING LAYOUT. It is
/// not a form prescribed by DGCA, CIB&RC or any subsidy scheme; check what
/// your auditor asks for before handing it over. Every column the logbook
/// exports is defined here and nowhere else.
const String layoutNotice =
    'This is this app\'s own working layout, not a prescribed DGCA, CIB&RC '
    'or subsidy form. Check the current requirements before you submit it.';

/// Same thing typed two ways ("Coragen", "coragen ", "CORA-GEN") gives the
/// same key: case, spaces and punctuation removed.
String nameKey(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

class SortieRow {
  SortieRow(this.job, this.sortie, this.reasons);
  final JobView job;
  final SortieView sortie;

  /// Why this sortie was corrected, oldest first; empty if never corrected.
  final List<String> reasons;

  SortieEnd get end => sortie.end!;
  int get minutes => minutesBetween(sortie.start.startedAt, end.endedAt);

  /// Batteries per acre in hundredths (`2 batteries / 1.6 ac` → 125).
  int get batteriesPerAcreE2 =>
      mulDivRound(end.batteries, 100000, end.areaMilliAcres);

  /// Water per acre in thousandths of a litre.
  int get waterPerAcreMilliL =>
      mulDivRound(end.waterMilliL, 1000, end.areaMilliAcres);

  /// Each product's dose per acre, thousandths of its unit.
  int dosePerAcreMilli(TankProduct p) =>
      mulDivRound(p.qtyMilli, 1000, end.areaMilliAcres);
}

class ChemicalTotal {
  ChemicalTotal(this.key);
  final String key;

  /// Every spelling seen, so look-alikes are visible beside the total.
  final Set<String> spellings = {};
  final Set<String> regNos = {};
  int mlMilli = 0;
  int gMilli = 0;
  int uses = 0;
  int usesWithoutRegNo = 0;
  int areaMilliAcres = 0;

  String get displayName => spellings.first;

  /// Problems an auditor would ask about.
  List<String> get flags => [
    if (spellings.length > 1)
      'typed ${spellings.length} ways (${spellings.join(' / ')}); '
          'counted as one product',
    if (regNos.length > 1)
      'more than one registration no. (${regNos.join(', ')}); check they '
          'are the same product',
    if (usesWithoutRegNo > 0)
      'registration no. missing on $usesWithoutRegNo of $uses use(s)',
  ];
}

class Logbook {
  Logbook(this.rows, this.chemicals, this.openSorties);
  final List<SortieRow> rows;
  final List<ChemicalTotal> chemicals;
  final int openSorties;

  int get totalMilliAcres => rows.fold(0, (a, r) => a + r.end.areaMilliAcres);
  int get totalBatteries => rows.fold(0, (a, r) => a + r.end.batteries);
  int get labelUncheckedCount => rows.where((r) => !r.end.labelChecked).length;

  /// Hundredths, over every logged sortie; null with nothing logged.
  int? get batteriesPerAcreE2 => totalMilliAcres == 0
      ? null
      : mulDivRound(totalBatteries, 100000, totalMilliAcres);
}

Logbook logbookOf(LogState s) {
  final reasons = <String, List<String>>{};
  for (final e in s.entries) {
    if (e.isCorrection) {
      reasons.putIfAbsent(e.subject, () => []).add(e.reason);
    }
  }
  final rows = <SortieRow>[];
  var open = 0;
  for (final j in s.jobs) {
    for (final so in j.sorties) {
      if (so.open) {
        open++;
      } else {
        rows.add(SortieRow(j, so, reasons[so.id] ?? const []));
      }
    }
  }
  rows.sort((a, b) {
    final c = a.sortie.start.startedAt.compareTo(b.sortie.start.startedAt);
    return c != 0 ? c : a.sortie.id.compareTo(b.sortie.id);
  });
  final chem = <String, ChemicalTotal>{};
  for (final r in rows) {
    for (final p in r.end.products) {
      final t = chem.putIfAbsent(
        nameKey(p.name),
        () => ChemicalTotal(nameKey(p.name)),
      );
      t.spellings.add(p.name.trim());
      if (p.regNo.trim().isEmpty) {
        t.usesWithoutRegNo++;
      } else {
        t.regNos.add(p.regNo.trim());
      }
      if (p.unit == QtyUnit.ml) {
        t.mlMilli += p.qtyMilli;
      } else {
        t.gMilli += p.qtyMilli;
      }
      t.uses++;
      t.areaMilliAcres += r.end.areaMilliAcres;
    }
  }
  final chemicals = chem.values.toList()
    ..sort(
      (a, b) =>
          a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
    );
  return Logbook(rows, chemicals, open);
}

/// Keeps a spreadsheet from running a cell as a formula.
String _cell(String v) {
  var s = v;
  if (s.isNotEmpty && '=+-@'.contains(s[0])) s = "'$s";
  if (s.contains(RegExp(r'[",\n\r]'))) s = '"${s.replaceAll('"', '""')}"';
  return s;
}

const List<String> sortieColumns = [
  'sortie_no',
  'work_date',
  'start_ist',
  'end_ist',
  'minutes',
  'drone_uin',
  'pilot',
  'rpc_no',
  'farmer',
  'village',
  'field',
  'crop',
  'field_centre_lat_lng',
  'field_area_acres',
  'field_area_method',
  'sortie_area_acres',
  'batteries',
  'batteries_per_acre',
  'water_litres',
  'water_l_per_acre',
  'product',
  'cibrc_reg_no',
  'qty',
  'unit',
  'dose_per_acre',
  'label_checked_for_drone_use_by_operator',
  'corrected_reason',
  'job_id',
  'sortie_id',
];

/// One line per product per sortie (a tank mix of three products is three
/// lines sharing a sortie number).
String sortieCsv(Logbook book) {
  final out = StringBuffer()..writeln(sortieColumns.join(','));
  for (var i = 0; i < book.rows.length; i++) {
    final r = book.rows[i];
    final d = r.job.details;
    final b = r.job.boundary;
    String centre = '';
    if (b != null && b.points.isNotEmpty) {
      final lat =
          b.points.map((p) => p.lat).reduce((a, c) => a + c) / b.points.length;
      final lng =
          b.points.map((p) => p.lng).reduce((a, c) => a + c) / b.points.length;
      centre = formatLatLng(lat, lng);
    }
    for (final p in r.end.products) {
      final cells = [
        '${i + 1}',
        d.workDate,
        stampOf(r.sortie.start.startedAt),
        stampOf(r.end.endedAt),
        '${r.minutes}',
        d.droneUin,
        d.pilotName,
        d.rpcNumber,
        d.farmerName,
        d.village,
        d.fieldName,
        d.crop,
        centre,
        b == null ? '' : formatFixed(b.milliAcres, milli, minFraction: 3),
        b == null ? 'none' : b.method.name,
        formatFixed(r.end.areaMilliAcres, milli, minFraction: 3),
        '${r.end.batteries}',
        formatFixed(r.batteriesPerAcreE2, 2, minFraction: 2),
        formatMilli(r.end.waterMilliL),
        formatMilli(r.waterPerAcreMilliL),
        p.name,
        p.regNo,
        formatMilli(p.qtyMilli),
        p.unit.name,
        formatMilli(r.dosePerAcreMilli(p)),
        r.end.labelChecked ? 'yes' : 'NO',
        r.reasons.join(' | '),
        r.job.id,
        r.sortie.id,
      ];
      out.writeln(cells.map(_cell).join(','));
    }
  }
  return out.toString();
}

const List<String> chemicalColumns = [
  'product',
  'spellings_seen',
  'cibrc_reg_nos',
  'uses',
  'total_ml',
  'total_g',
  'area_treated_acres',
  'flags',
];

String chemicalCsv(Logbook book) {
  final out = StringBuffer()..writeln(chemicalColumns.join(','));
  for (final c in book.chemicals) {
    out.writeln(
      [
        c.displayName,
        c.spellings.join(' / '),
        c.regNos.join(' / '),
        '${c.uses}',
        formatMilli(c.mlMilli),
        formatMilli(c.gMilli),
        formatFixed(c.areaMilliAcres, milli, minFraction: 3),
        c.flags.join('; '),
      ].map(_cell).join(','),
    );
  }
  return out.toString();
}
