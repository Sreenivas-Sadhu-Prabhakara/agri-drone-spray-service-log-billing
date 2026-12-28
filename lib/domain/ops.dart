import 'billing.dart';
import 'fixed.dart';
import 'log.dart';

/// Builds the entries the app appends. Each function checks the change
/// against the current [LogState] and throws [LogException] with a plain
/// reason when it is refused. None of them edits an existing entry.
///
/// [id] is the new entry's id, [now] the recording time (UTC).
class Ops {
  Ops(this.state, {required this.id, required this.now});

  final LogState state;
  final String Function() id;
  final DateTime now;

  /// Every live (not superseded) entry of [kind] about [subject]. Normally
  /// one; more when two phones corrected the same record, and a correction
  /// must then supersede all of them to settle it.
  List<String> _live(EntryKind kind, String subject) {
    final gone = {for (final e in state.entries) ...e.supersedes};
    return [
      for (final e in state.entries)
        if (e.kind == kind && e.subject == subject && !gone.contains(e.id))
          e.id,
    ];
  }

  JobView _job(String jobId) =>
      state.job(jobId) ?? (throw const LogException('That job is not here.'));

  String _reason(String reason) {
    if (reason.trim().isEmpty) {
      throw const LogException(
        'Say why you are correcting it. The reason is kept with the record.',
      );
    }
    return reason.trim();
  }

  Entry openJob(String jobId, JobDetails d) {
    final why = d.problem;
    if (why != null) throw LogException(why);
    if (state.job(jobId) != null) throw const LogException('Job id in use.');
    return Entry(
      id: id(),
      kind: EntryKind.job,
      subject: jobId,
      recordedAt: now,
      data: d.toJson(),
    );
  }

  Entry correctJob(String jobId, JobDetails d, String reason) {
    _job(jobId);
    final why = d.problem;
    if (why != null) throw LogException(why);
    return Entry(
      id: id(),
      kind: EntryKind.job,
      subject: jobId,
      recordedAt: now,
      data: d.toJson(),
      supersedes: _live(EntryKind.job, jobId),
      reason: _reason(reason),
    );
  }

  /// The first boundary needs no reason; replacing one does.
  Entry setBoundary(String jobId, Boundary b, {String reason = ''}) {
    final j = _job(jobId);
    if (b.milliAcres <= 0) {
      throw const LogException('The field area must be more than 0.');
    }
    final old = _live(EntryKind.boundary, j.id);
    return Entry(
      id: id(),
      kind: EntryKind.boundary,
      subject: jobId,
      recordedAt: now,
      data: b.toJson(),
      supersedes: old,
      reason: old.isEmpty ? '' : _reason(reason),
    );
  }

  Entry startSortie(String jobId, String sortieId) {
    final j = _job(jobId);
    if (j.openSorties.isNotEmpty) {
      throw const LogException(
        'A sortie on this job is still open. End it before starting another.',
      );
    }
    return Entry(
      id: id(),
      kind: EntryKind.sortieStart,
      subject: sortieId,
      recordedAt: now,
      data: SortieStart(jobId: jobId, startedAt: now).toJson(),
    );
  }

  SortieView _sortie(String sortieId) {
    for (final j in state.jobs) {
      for (final s in j.sorties) {
        if (s.id == sortieId) return s;
      }
    }
    throw const LogException('That sortie is not here.');
  }

  /// Ends an open sortie, or (with [reason]) corrects an ended one.
  Entry endSortie(String sortieId, SortieEnd end, {String reason = ''}) {
    final s = _sortie(sortieId);
    if (end.jobId != s.start.jobId) {
      throw const LogException('That sortie belongs to another job.');
    }
    final why = end.problemAfter(s.start.startedAt);
    if (why != null) throw LogException(why);
    final old = _live(EntryKind.sortieEnd, sortieId);
    return Entry(
      id: id(),
      kind: EntryKind.sortieEnd,
      subject: sortieId,
      recordedAt: now,
      data: end.toJson(),
      supersedes: old,
      reason: old.isEmpty ? '' : _reason(reason),
    );
  }

  Entry recordPayment(String paymentId, Payment p) {
    final j = _job(p.jobId);
    if (p.amountPaise <= 0) {
      throw const LogException('Enter the amount received.');
    }
    final bill = billFor(j);
    final balance = bill.balancePaise;
    if (balance != null && p.amountPaise > balance) {
      throw LogException(
        'That is more than the ${formatRupees(balance)} still due. Check the '
        'amount; an advance beyond the bill is not recorded here.',
      );
    }
    return Entry(
      id: id(),
      kind: EntryKind.payment,
      subject: paymentId,
      recordedAt: now,
      data: p.toJson(),
    );
  }

  /// Strikes out a record entered by mistake. The original stays in the log,
  /// marked as voided, with the reason.
  Entry voidRecord(String subject, String reason) {
    final why = _reason(reason);
    final j = state.job(subject);
    if (j != null) {
      final left = <String>[
        if (j.sorties.isNotEmpty) '${j.sorties.length} sortie(s)',
        if (j.payments.isNotEmpty) '${j.payments.length} payment(s)',
      ];
      if (left.isNotEmpty) {
        throw LogException(
          'This job still has ${left.join(' and ')}. Void those first, so '
          'nothing is left counted against a job that no longer exists.',
        );
      }
      return _void(subject, [
        ..._live(EntryKind.job, subject),
        ..._live(EntryKind.boundary, subject),
      ], why);
    }
    for (final job in state.jobs) {
      for (final s in job.sorties) {
        if (s.id == subject) {
          return _void(subject, [
            ..._live(EntryKind.sortieStart, subject),
            ..._live(EntryKind.sortieEnd, subject),
          ], why);
        }
      }
      for (final p in job.payments) {
        if (p.id == subject) {
          return _void(subject, _live(EntryKind.payment, subject), why);
        }
      }
    }
    throw const LogException('That record is not here, or is already voided.');
  }

  Entry _void(String subject, List<String> ids, String reason) => Entry(
    id: id(),
    kind: EntryKind.voided,
    subject: subject,
    recordedAt: now,
    data: const {},
    supersedes: ids,
    reason: reason,
  );
}
