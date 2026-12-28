import 'dart:convert';

import 'dates.dart';
import 'geo.dart';

/// Thrown when a change is refused; [message] is shown to the operator.
class LogException implements Exception {
  const LogException(this.message);
  final String message;
  @override
  String toString() => message;
}

enum EntryKind {
  job('job'),
  boundary('boundary'),
  sortieStart('sortie-start'),
  sortieEnd('sortie-end'),
  payment('payment'),
  voided('void');

  const EntryKind(this.wire);
  final String wire;

  static EntryKind parse(Object? s) => values.firstWhere(
    (k) => k.wire == s,
    orElse: () => throw FormatException('unknown entry kind "$s"'),
  );
}

/// One line of the append-only log. Nothing in the app edits or deletes an
/// entry: a correction is a new entry naming the entries it [supersedes],
/// with a [reason]. Every total is worked out by replaying the entries.
class Entry {
  const Entry({
    required this.id,
    required this.kind,
    required this.subject,
    required this.recordedAt,
    required this.data,
    this.supersedes = const [],
    this.reason = '',
  });

  /// Unique, made on the device that recorded it.
  final String id;
  final EntryKind kind;

  /// The thing this entry is about: a job, sortie or payment id. A
  /// correction keeps the subject of what it corrects.
  final String subject;

  /// When the app wrote it (UTC), set by the app, never typed. Any date the
  /// operator states (the work date, a payment date) lives in [data].
  final DateTime recordedAt;
  final List<String> supersedes;
  final String reason;
  final Map<String, Object?> data;

  bool get isCorrection => supersedes.isNotEmpty;

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.wire,
    'subject': subject,
    'recordedAt': recordedAt.toUtc().toIso8601String(),
    if (supersedes.isNotEmpty) 'supersedes': supersedes,
    if (reason.isNotEmpty) 'reason': reason,
    'data': data,
  };

  /// Strict: anything missing or of the wrong type is a [FormatException],
  /// so a damaged file is refused instead of read as fewer entries.
  static Entry fromJson(Object? raw) {
    if (raw is! Map) throw const FormatException('entry is not an object');
    final id = raw['id'];
    final subject = raw['subject'];
    final at = raw['recordedAt'];
    final data = raw['data'];
    if (id is! String || id.isEmpty) throw const FormatException('entry id');
    if (subject is! String || subject.isEmpty) {
      throw FormatException('entry $id has no subject');
    }
    if (at is! String) throw FormatException('entry $id has no recordedAt');
    if (data is! Map) throw FormatException('entry $id has no data');
    final sup = raw['supersedes'] ?? const <Object?>[];
    if (sup is! List || sup.any((s) => s is! String)) {
      throw FormatException('entry $id supersedes is not a list of ids');
    }
    final reason = raw['reason'] ?? '';
    if (reason is! String) throw FormatException('entry $id reason');
    return Entry(
      id: id,
      kind: EntryKind.parse(raw['kind']),
      subject: subject,
      recordedAt: DateTime.parse(at).toUtc(),
      data: Map<String, Object?>.from(data),
      supersedes: List<String>.from(sup),
      reason: reason,
    );
  }

  /// Same content, byte for byte, as JSON.
  String get canonical => jsonEncode(toJson());
}

// ---------------------------------------------------------------- payloads

String _s(Map<String, Object?> d, String k) {
  final v = d[k];
  if (v is! String) throw FormatException('"$k" missing');
  return v;
}

int _i(Map<String, Object?> d, String k) {
  final v = d[k];
  if (v is! int) throw FormatException('"$k" is not a whole number');
  return v;
}

/// Who the job is for, and the figures the bill and the logbook are read
/// against. Rate, drone and pilot are copied into each job, so changing your
/// defaults later never rewrites a past bill or log line.
class JobDetails {
  const JobDetails({
    required this.farmerName,
    required this.farmerPhone,
    required this.village,
    required this.fieldName,
    required this.crop,
    required this.workDate,
    required this.ratePaisePerAcre,
    required this.droneUin,
    required this.pilotName,
    required this.rpcNumber,
  });

  final String farmerName;
  final String farmerPhone;
  final String village;
  final String fieldName;
  final String crop;

  /// yyyy-mm-dd the operator says the work was done.
  final String workDate;
  final int ratePaisePerAcre;

  /// The drone's registration (UIN) as issued on Digital Sky.
  final String droneUin;
  final String pilotName;

  /// The pilot's Remote Pilot Certificate number.
  final String rpcNumber;

  Map<String, Object?> toJson() => {
    'farmerName': farmerName,
    'farmerPhone': farmerPhone,
    'village': village,
    'fieldName': fieldName,
    'crop': crop,
    'workDate': workDate,
    'ratePaisePerAcre': ratePaisePerAcre,
    'droneUin': droneUin,
    'pilotName': pilotName,
    'rpcNumber': rpcNumber,
  };

  static JobDetails fromJson(Map<String, Object?> d) => JobDetails(
    farmerName: _s(d, 'farmerName'),
    farmerPhone: _s(d, 'farmerPhone'),
    village: _s(d, 'village'),
    fieldName: _s(d, 'fieldName'),
    crop: _s(d, 'crop'),
    workDate: _s(d, 'workDate'),
    ratePaisePerAcre: _i(d, 'ratePaisePerAcre'),
    droneUin: _s(d, 'droneUin'),
    pilotName: _s(d, 'pilotName'),
    rpcNumber: _s(d, 'rpcNumber'),
  );

  /// The reason this cannot be saved, or null.
  String? get problem {
    if (farmerName.trim().isEmpty) return 'Enter the farmer\'s name.';
    if (crop.trim().isEmpty) return 'Enter the crop.';
    if (!isDate(workDate)) return 'Enter the work date as yyyy-mm-dd.';
    if (ratePaisePerAcre <= 0) return 'Enter the rate per acre.';
    if (droneUin.trim().isEmpty) {
      return 'Enter the drone\'s registration (UIN). DGCA and subsidy '
          'records need it on every job.';
    }
    if (pilotName.trim().isEmpty) return 'Enter the remote pilot\'s name.';
    if (rpcNumber.trim().isEmpty) {
      return 'Enter the pilot\'s Remote Pilot Certificate number.';
    }
    return null;
  }
}

enum AreaMethod { gps, typed }

/// The field's billed area: walked with GPS, or typed (no proof).
class Boundary {
  const Boundary({
    required this.method,
    required this.milliAcres,
    this.points = const [],
    this.uncertaintyMilliAcres,
  });

  final AreaMethod method;

  /// The area as it was worked out when saved. Kept in the entry so a later
  /// change to the arithmetic can never re-price a past bill.
  final int milliAcres;
  final List<GeoFix> points;
  final int? uncertaintyMilliAcres;

  Map<String, Object?> toJson() => {
    'method': method.name,
    'milliAcres': milliAcres,
    if (points.isNotEmpty) 'points': [for (final p in points) p.toJson()],
    'uncertaintyMilliAcres': uncertaintyMilliAcres,
  };

  static Boundary fromJson(Map<String, Object?> d) {
    final m = AreaMethod.values.firstWhere(
      (v) => v.name == d['method'],
      orElse: () => throw const FormatException('boundary method'),
    );
    final pts = d['points'] ?? const <Object?>[];
    if (pts is! List) throw const FormatException('boundary points');
    return Boundary(
      method: m,
      milliAcres: _i(d, 'milliAcres'),
      points: [
        for (final p in pts)
          GeoFix.fromJson(Map<String, Object?>.from(p as Map)),
      ],
      uncertaintyMilliAcres: d['uncertaintyMilliAcres'] as int?,
    );
  }

  /// A GPS boundary from a measurement; refuses an unusable one.
  static Boundary fromMeasure(BoundaryMeasure m) {
    if (!m.ok) throw LogException(m.problem!);
    if (m.milliAcres <= 0) {
      throw const LogException('The boundary encloses less than 0.001 acre.');
    }
    return Boundary(
      method: AreaMethod.gps,
      milliAcres: m.milliAcres,
      points: m.points,
      uncertaintyMilliAcres: m.uncertaintyMilliAcres,
    );
  }

  int get mockedCount => points.where((p) => p.mocked).length;
}

class SortieStart {
  const SortieStart({required this.jobId, required this.startedAt});
  final String jobId;
  final DateTime startedAt;

  Map<String, Object?> toJson() => {
    'jobId': jobId,
    'startedAt': startedAt.toUtc().toIso8601String(),
  };

  static SortieStart fromJson(Map<String, Object?> d) => SortieStart(
    jobId: _s(d, 'jobId'),
    startedAt: DateTime.parse(_s(d, 'startedAt')).toUtc(),
  );
}

enum QtyUnit { ml, g }

/// One product in the tank, as it went in.
class TankProduct {
  const TankProduct({
    required this.name,
    required this.regNo,
    required this.qtyMilli,
    required this.unit,
  });

  /// Trade name as on the label.
  final String name;

  /// The CIB&RC registration number printed on the label; empty if not
  /// noted (flagged in the logbook).
  final String regNo;

  /// Quantity put in the tank, thousandths of [unit].
  final int qtyMilli;
  final QtyUnit unit;

  Map<String, Object?> toJson() => {
    'name': name,
    'regNo': regNo,
    'qtyMilli': qtyMilli,
    'unit': unit.name,
  };

  static TankProduct fromJson(Map<String, Object?> d) => TankProduct(
    name: _s(d, 'name'),
    regNo: _s(d, 'regNo'),
    qtyMilli: _i(d, 'qtyMilli'),
    unit: QtyUnit.values.firstWhere(
      (u) => u.name == d['unit'],
      orElse: () => throw const FormatException('product unit'),
    ),
  );
}

class SortieEnd {
  const SortieEnd({
    required this.jobId,
    required this.endedAt,
    required this.areaMilliAcres,
    required this.batteries,
    required this.waterMilliL,
    required this.products,
    required this.labelChecked,
  });

  final String jobId;
  final DateTime endedAt;

  /// Area sprayed on this sortie, as the drone's controller or the operator
  /// reports it.
  final int areaMilliAcres;

  /// Battery packs (or sets) used.
  final int batteries;

  /// Water in the tank, thousandths of a litre.
  final int waterMilliL;
  final List<TankProduct> products;

  /// The operator's statement that each label was read for drone use. The
  /// app does not and cannot check it.
  final bool labelChecked;

  Map<String, Object?> toJson() => {
    'jobId': jobId,
    'endedAt': endedAt.toUtc().toIso8601String(),
    'areaMilliAcres': areaMilliAcres,
    'batteries': batteries,
    'waterMilliL': waterMilliL,
    'products': [for (final p in products) p.toJson()],
    'labelChecked': labelChecked,
  };

  static SortieEnd fromJson(Map<String, Object?> d) {
    final ps = d['products'];
    if (ps is! List) throw const FormatException('sortie products');
    return SortieEnd(
      jobId: _s(d, 'jobId'),
      endedAt: DateTime.parse(_s(d, 'endedAt')).toUtc(),
      areaMilliAcres: _i(d, 'areaMilliAcres'),
      batteries: _i(d, 'batteries'),
      waterMilliL: _i(d, 'waterMilliL'),
      products: [
        for (final p in ps)
          TankProduct.fromJson(Map<String, Object?>.from(p as Map)),
      ],
      labelChecked: d['labelChecked'] == true,
    );
  }

  String? problemAfter(DateTime startedAt) {
    if (areaMilliAcres <= 0) return 'Enter the area sprayed on this sortie.';
    if (batteries < 1) return 'Enter the batteries used (at least 1).';
    if (waterMilliL <= 0) return 'Enter the water in the tank, litres.';
    if (products.isEmpty) return 'Add at least one product in the tank.';
    for (final p in products) {
      if (p.name.trim().isEmpty) return 'Every product needs its name.';
      if (p.qtyMilli <= 0) return 'Enter the quantity of ${p.name}.';
    }
    if (endedAt.isBefore(startedAt)) {
      return 'The sortie cannot end before it started.';
    }
    return null;
  }
}

class Payment {
  const Payment({
    required this.jobId,
    required this.amountPaise,
    required this.paidOn,
    required this.method,
    required this.note,
  });

  final String jobId;
  final int amountPaise;

  /// yyyy-mm-dd the farmer paid, as stated.
  final String paidOn;
  final String method;
  final String note;

  Map<String, Object?> toJson() => {
    'jobId': jobId,
    'amountPaise': amountPaise,
    'paidOn': paidOn,
    'method': method,
    'note': note,
  };

  static Payment fromJson(Map<String, Object?> d) => Payment(
    jobId: _s(d, 'jobId'),
    amountPaise: _i(d, 'amountPaise'),
    paidOn: _s(d, 'paidOn'),
    method: _s(d, 'method'),
    note: _s(d, 'note'),
  );
}

// ------------------------------------------------------------------ replay

class SortieView {
  SortieView(this.id, this.start);
  final String id;
  final SortieStart start;
  SortieEnd? end;

  /// Entry ids of the live start and end, for a correction to supersede.
  late String startEntryId;
  String? endEntryId;
  bool corrected = false;

  bool get open => end == null;
}

class PaymentView {
  PaymentView(this.id, this.entryId, this.payment, this.corrected);
  final String id;
  final String entryId;
  final Payment payment;
  final bool corrected;
}

class JobView {
  JobView(this.id, this.entryId, this.details, this.createdAt);
  final String id;
  String entryId;
  JobDetails details;
  final DateTime createdAt;
  Boundary? boundary;
  String? boundaryEntryId;
  final List<SortieView> sorties = [];
  final List<PaymentView> payments = [];

  /// Anything that makes this job's figures untrustworthy until fixed.
  final List<String> problems = [];

  /// How many corrections and voids touched this job, for "corrected" marks.
  int corrections = 0;

  List<SortieView> get openSorties => sorties.where((s) => s.open).toList();
  List<SortieView> get doneSorties => sorties.where((s) => !s.open).toList();
}

/// Everything the log says, worked out fresh from the entries.
class LogState {
  LogState(this.entries, this.jobs, this.problems);

  final List<Entry> entries;
  final List<JobView> jobs;

  /// Problems not tied to one job (an entry that refers to nothing).
  final List<String> problems;

  JobView? job(String id) {
    for (final j in jobs) {
      if (j.id == id) return j;
    }
    return null;
  }

  Entry? entry(String id) {
    for (final e in entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  static final LogState empty = LogState(const [], const [], const []);
}

/// Reads [e]'s payload with [f]. A field of the wrong type (a number sent as
/// text) is a [FormatException] like any other damage, never a crash.
T readPayload<T>(Entry e, T Function(Map<String, Object?>) f) {
  try {
    return f(e.data);
  } on TypeError {
    throw const FormatException('a field holds the wrong kind of value');
  }
}

/// Throws [FormatException] when [e]'s payload cannot be read as its kind.
void checkPayload(Entry e) {
  switch (e.kind) {
    case EntryKind.job:
      readPayload(e, JobDetails.fromJson);
    case EntryKind.boundary:
      readPayload(e, Boundary.fromJson);
    case EntryKind.sortieStart:
      readPayload(e, SortieStart.fromJson);
    case EntryKind.sortieEnd:
      readPayload(e, SortieEnd.fromJson);
    case EntryKind.payment:
      readPayload(e, Payment.fromJson);
    case EntryKind.voided:
      break;
  }
}

/// Replays [entries] into the state they describe. The result does not
/// depend on the order entries arrive in: supersession is decided first,
/// over the whole log, then live entries are applied in recording order.
LogState replay(List<Entry> entries) {
  final byId = <String, Entry>{};
  final problems = <String>[];
  for (final e in entries) {
    if (byId.containsKey(e.id)) {
      problems.add('Entry ${e.id} appears twice.');
      continue;
    }
    byId[e.id] = e;
  }
  final superseded = <String>{};
  for (final e in byId.values) {
    for (final s in e.supersedes) {
      final target = byId[s];
      if (target == null) {
        problems.add('A correction refers to entry $s, which is not here.');
      } else if (target.subject != e.subject) {
        problems.add('Entry ${e.id} corrects a record about something else.');
      } else {
        superseded.add(s);
      }
    }
  }
  final ordered = byId.values.toList()
    ..sort((a, b) {
      final c = a.recordedAt.compareTo(b.recordedAt);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  final corrected = <String>{
    for (final e in ordered)
      if (e.isCorrection) e.subject,
  };

  final jobs = <String, JobView>{};
  final sorties = <String, SortieView>{};
  final live = ordered.where(
    (e) => !superseded.contains(e.id) && e.kind != EntryKind.voided,
  );

  // Two live versions of one record means two devices corrected it
  // separately, or one record was entered twice under one id.
  final versions = <String, List<Entry>>{};
  for (final e in live) {
    versions.putIfAbsent('${e.kind.wire}|${e.subject}', () => []).add(e);
  }

  T? read<T>(Entry e, T Function(Map<String, Object?>) f) {
    try {
      return readPayload(e, f);
    } on FormatException catch (x) {
      problems.add('Entry ${e.id} could not be read: ${x.message}.');
      return null;
    }
  }

  void forked(JobView? j, Entry e) {
    final n = versions['${e.kind.wire}|${e.subject}']!.length;
    if (n > 1) {
      final msg =
          'There are $n different versions of the same '
          '${e.kind.wire.replaceAll('-', ' ')} record. Correct it once more '
          'to settle which is right; until then this job is not final.';
      final target = j?.problems ?? problems;
      if (!target.contains(msg)) target.add(msg);
    }
  }

  for (final e in live.where((e) => e.kind == EntryKind.job)) {
    final d = read(e, JobDetails.fromJson);
    if (d == null) continue;
    final existing = jobs[e.subject];
    if (existing == null) {
      jobs[e.subject] = JobView(e.subject, e.id, d, e.recordedAt);
    } else {
      existing
        ..details = d
        ..entryId = e.id;
    }
    forked(jobs[e.subject], e);
  }
  for (final e in live.where((e) => e.kind != EntryKind.job)) {
    switch (e.kind) {
      case EntryKind.boundary:
        final b = read(e, Boundary.fromJson);
        final j = jobs[e.subject];
        if (b == null) continue;
        if (j == null) {
          problems.add('A field boundary refers to a job that is not here.');
          continue;
        }
        j
          ..boundary = b
          ..boundaryEntryId = e.id;
        forked(j, e);
      case EntryKind.sortieStart:
        final s = read(e, SortieStart.fromJson);
        if (s == null) continue;
        final j = jobs[s.jobId];
        if (j == null) {
          problems.add('Sortie ${e.subject} refers to a job that is not here.');
          continue;
        }
        final v = SortieView(e.subject, s)
          ..startEntryId = e.id
          ..corrected = corrected.contains(e.subject);
        sorties[e.subject] = v;
        j.sorties.add(v);
        forked(j, e);
      case EntryKind.sortieEnd:
      case EntryKind.payment:
      case EntryKind.job:
      case EntryKind.voided:
        break;
    }
  }
  for (final e in live.where((e) => e.kind == EntryKind.sortieEnd)) {
    final s = read(e, SortieEnd.fromJson);
    if (s == null) continue;
    final v = sorties[e.subject];
    if (v == null || v.start.jobId != s.jobId) {
      final j = jobs[s.jobId];
      (j?.problems ?? problems).add(
        'A sortie end was recorded with no matching sortie start.',
      );
      continue;
    }
    v
      ..end = s
      ..endEntryId = e.id;
    forked(jobs[s.jobId], e);
  }
  for (final e in live.where((e) => e.kind == EntryKind.payment)) {
    final p = read(e, Payment.fromJson);
    if (p == null) continue;
    final j = jobs[p.jobId];
    if (j == null) {
      problems.add('A payment refers to a job that is not here.');
      continue;
    }
    j.payments.add(
      PaymentView(e.subject, e.id, p, corrected.contains(e.subject)),
    );
    forked(j, e);
  }
  // Count corrections per job, voids included.
  final subjectJob = <String, String>{
    for (final j in jobs.values) j.id: j.id,
    for (final s in sorties.values) s.id: s.start.jobId,
  };
  for (final e in ordered) {
    if (e.kind == EntryKind.payment) {
      final jid = e.data['jobId'];
      if (jid is String) subjectJob[e.subject] = jid;
    }
  }
  for (final e in ordered.where((e) => e.isCorrection)) {
    final jid = subjectJob[e.subject];
    if (jid != null) jobs[jid]?.corrections++;
  }

  final list = jobs.values.toList()
    ..sort((a, b) {
      final c = b.details.workDate.compareTo(a.details.workDate);
      return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
    });
  return LogState(List.unmodifiable(ordered), list, problems);
}
