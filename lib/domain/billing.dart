import 'dates.dart';
import 'fixed.dart';
import 'geo.dart';
import 'log.dart';

/// A finding on a bill: [blocking] ones make the bill a DRAFT that should
/// not be handed to the farmer as final.
class BillNote {
  const BillNote(this.message, {this.blocking = false});
  final String message;
  final bool blocking;
}

/// The per-field, per-acre bill for one job, worked out from the log.
class Bill {
  const Bill({
    required this.job,
    required this.billedMilliAcres,
    required this.amountPaise,
    required this.paidPaise,
    required this.sortieMilliAcres,
    required this.notes,
  });

  final JobView job;

  /// Null when the field has no area yet: then there is no amount either,
  /// never a ₹0 bill.
  final int? billedMilliAcres;
  final int? amountPaise;
  final int paidPaise;

  /// Sum of the areas the ended sorties report.
  final int sortieMilliAcres;
  final List<BillNote> notes;

  int? get balancePaise =>
      amountPaise == null ? null : amountPaise! - paidPaise;

  bool get isDraft => notes.any((n) => n.blocking);
}

/// Rate × area, rounded half up to the paisa, once.
int amountFor(int ratePaisePerAcre, int milliAcres) =>
    mulDivRound(ratePaisePerAcre, milliAcres, 1000);

/// Of the measured field, how much the sorties may differ before the bill
/// says so: the GPS band, or 2% of the field when there is no band. This
/// is the tool's own tolerance, not a rule.
int toleranceMilliAcres(Boundary b) =>
    b.uncertaintyMilliAcres ?? (b.milliAcres * 2 + 99) ~/ 100;

Bill billFor(JobView j) {
  final notes = <BillNote>[
    for (final p in j.problems) BillNote(p, blocking: true),
  ];
  final b = j.boundary;
  final done = j.doneSorties;
  final sortieArea = done.fold<int>(0, (a, s) => a + s.end!.areaMilliAcres);
  final paid = j.payments.fold<int>(0, (a, p) => a + p.payment.amountPaise);

  if (b == null) {
    notes.add(
      const BillNote(
        'No field area yet. Walk the boundary (or type the area) before '
        'billing.',
        blocking: true,
      ),
    );
  } else {
    if (b.method == AreaMethod.typed) {
      notes.add(
        const BillNote(
          'The area was typed in, not walked with GPS: this bill carries no '
          'measurement a farmer can check.',
        ),
      );
    }
    if (b.mockedCount > 0) {
      notes.add(
        BillNote(
          '${b.mockedCount} boundary point(s) came from a mock-location app. '
          'The measured area cannot be trusted; walk the field again.',
          blocking: true,
        ),
      );
    }
    if (b.method == AreaMethod.gps && b.uncertaintyMilliAcres == null) {
      notes.add(
        const BillNote(
          'The phone gave no accuracy figure for some points, so the '
          'measurement\'s margin is unknown.',
        ),
      );
    }
    final tol = toleranceMilliAcres(b);
    if (done.isNotEmpty && sortieArea > b.milliAcres + tol) {
      notes.add(
        BillNote(
          'The sorties report ${formatAcres(sortieArea)} sprayed, more than '
          'the ${formatAcres(b.milliAcres)} field. Overlap, a re-spray or a '
          'wrong figure: check before the farmer does. The bill uses the '
          'field area.',
        ),
      );
    } else if (done.isNotEmpty && sortieArea + tol < b.milliAcres) {
      notes.add(
        BillNote(
          'The sorties report only ${formatAcres(sortieArea)} sprayed, less '
          'than the ${formatAcres(b.milliAcres)} field. If part of the field '
          'was left, walk only the sprayed part; the bill uses the field '
          'area.',
        ),
      );
    }
  }
  if (j.openSorties.isNotEmpty) {
    notes.add(
      const BillNote(
        'A sortie is still open. End it before billing.',
        blocking: true,
      ),
    );
  }
  if (done.isEmpty) {
    notes.add(const BillNote('No sortie has been logged on this job.'));
  }
  final amount = b == null
      ? null
      : amountFor(j.details.ratePaisePerAcre, b.milliAcres);
  // Reached by a rate or area corrected down after payment, or one payment
  // recorded on two phones and merged: never a final bill, never a credit.
  if (amount != null && paid > amount) {
    notes.add(
      BillNote(
        'Payments are ${formatRupees(paid - amount)} more than this bill. '
        'A payment may be recorded twice (two phones?), or the rate or area '
        'was corrected down after it was paid. Void the wrong payment, or '
        'refund the farmer.',
        blocking: true,
      ),
    );
  }
  return Bill(
    job: j,
    billedMilliAcres: b?.milliAcres,
    amountPaise: amount,
    paidPaise: paid,
    sortieMilliAcres: sortieArea,
    notes: notes,
  );
}

/// What all jobs still owe. An overpaid job is counted apart: money one
/// farmer overpaid is never taken off what another farmer owes.
({int due, int unknown, int overpaid, int overpaidJobs}) dueTotals(
  List<JobView> jobs,
) {
  var due = 0, unknown = 0, overpaid = 0, overpaidJobs = 0;
  for (final j in jobs) {
    final bal = billFor(j).balancePaise;
    if (bal == null) {
      unknown++;
    } else if (bal < 0) {
      overpaid -= bal;
      overpaidJobs++;
    } else {
      due += bal;
    }
  }
  return (
    due: due,
    unknown: unknown,
    overpaid: overpaid,
    overpaidJobs: overpaidJobs,
  );
}

/// The bill as plain text for the share sheet or a printer app.
String billText(Bill bill, {required String operatorName}) {
  final j = bill.job;
  final d = j.details;
  final b = j.boundary;
  final out = StringBuffer();
  void line([String s = '']) => out.writeln(s);
  if (bill.isDraft) {
    line('*** DRAFT — NOT FINAL ***');
    for (final n in bill.notes.where((n) => n.blocking)) {
      line('  - ${n.message}');
    }
    line();
  }
  line('DRONE SPRAY SERVICE — BILL');
  if (operatorName.trim().isNotEmpty) line('From: ${operatorName.trim()}');
  line('Job: ${j.id}');
  line('Work date: ${d.workDate}');
  line(
    'Farmer: ${d.farmerName}${d.farmerPhone.isEmpty ? '' : ' · ${d.farmerPhone}'}',
  );
  if (d.village.isNotEmpty) line('Village: ${d.village}');
  if (d.fieldName.isNotEmpty) line('Field: ${d.fieldName}');
  line('Crop: ${d.crop}');
  line('Drone UIN: ${d.droneUin} · Pilot: ${d.pilotName} (RPC ${d.rpcNumber})');
  line('-' * 44);
  if (b == null) {
    line('Field area: NOT RECORDED — no amount can be billed');
  } else {
    line('Field area: ${formatArea(b.milliAcres)}');
    if (b.method == AreaMethod.gps) {
      final pts = b.points;
      final band = b.uncertaintyMilliAcres;
      line(
        '  Measured by GPS walk, ${pts.length} points'
        '${band == null ? ', accuracy not reported' : ', ± ${formatAcres(band)} from GPS accuracy'}',
      );
      for (var i = 0; i < pts.length; i++) {
        final p = pts[i];
        final acc = p.accuracyM == null ? '' : ' ±${p.accuracyM!.round()} m';
        line('  ${i + 1}. ${formatLatLng(p.lat, p.lng)}$acc');
      }
    } else {
      line('  Typed by the operator, not measured');
    }
  }
  line('Rate: ${formatRupees(d.ratePaisePerAcre)} per acre');
  final amt = bill.amountPaise;
  if (amt != null) {
    line(
      'Amount: ${formatRupees(d.ratePaisePerAcre)} × '
      '${formatFixed(b!.milliAcres, milli, minFraction: 3)} acres = '
      '${formatRupees(amt)}',
    );
    line('  (rounded half up to the paisa)');
  }
  line('Paid: ${formatRupees(bill.paidPaise)}');
  for (final p in j.payments) {
    line(
      '  ${p.payment.paidOn} ${formatRupees(p.payment.amountPaise)}'
      '${p.payment.method.isEmpty ? '' : ' (${p.payment.method})'}'
      '${p.corrected ? ' [corrected]' : ''}',
    );
  }
  final bal = bill.balancePaise;
  line(
    bal == null
        ? 'Balance: not known until the area is recorded'
        : bal < 0
        ? 'Overpaid by ${formatRupees(-bal)}: nothing is due'
        : 'Balance due: ${formatRupees(bal)}',
  );
  line('-' * 44);
  line(
    'Sorties: ${j.doneSorties.length}, reported sprayed '
    '${formatAcres(bill.sortieMilliAcres)}',
  );
  for (final s in j.sorties) {
    final e = s.end;
    if (e == null) {
      line('  ${stampOf(s.start.startedAt)} IST — still open');
      continue;
    }
    line(
      '  ${stampOf(s.start.startedAt)}–${stampOf(e.endedAt).substring(11)} IST'
      ' · ${formatAcres(e.areaMilliAcres)} · ${e.batteries} batt'
      '${s.corrected ? ' [corrected]' : ''}',
    );
    for (final p in e.products) {
      line(
        '     ${p.name}${p.regNo.isEmpty ? '' : ' (Reg. ${p.regNo})'}: '
        '${formatMilli(p.qtyMilli)} ${p.unit.name}',
      );
    }
  }
  final other = bill.notes.where((n) => !n.blocking).toList();
  if (other.isNotEmpty) {
    line('-' * 44);
    for (final n in other) {
      line('Note: ${n.message}');
    }
  }
  line();
  line('GST is not worked out by this app. Check whether it applies.');
  line('Prepared with Open MSME Drone Spray Log (offline).');
  return out.toString();
}
