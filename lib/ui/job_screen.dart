import 'package:flutter/material.dart';

import '../domain/billing.dart';
import '../domain/dates.dart';
import '../domain/fixed.dart';
import '../domain/log.dart';
import 'app_scope.dart';
import 'boundary_screen.dart';
import 'common.dart';
import 'job_form.dart';
import 'payment_form.dart';
import 'sortie_form.dart';

class JobScreen extends StatelessWidget {
  const JobScreen(this.jobId, {super.key});
  final String jobId;

  Future<void> _typeArea(BuildContext context, JobView j) async {
    final c = TextEditingController();
    final r = TextEditingController();
    final replacing = j.boundary != null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Type the area'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Use this only when the field cannot be walked. The bill will say the area was typed, not measured.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: c,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Area, acres (up to 3 decimals) *',
                ),
              ),
              if (replacing) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: r,
                  decoration: const InputDecoration(
                    labelText: 'Reason for replacing the area *',
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save area'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final m = parseMilli(c.text);
    if (m == null || m <= 0) {
      saved(
        context,
        'Enter the area in acres, more than 0, with at most 3 decimals.',
      );
      return;
    }
    final err = await LogScope.read(context).notifier!.append(
      (o) => o.setBoundary(
        j.id,
        Boundary(method: AreaMethod.typed, milliAcres: m),
        reason: r.text,
      ),
    );
    if (context.mounted) saved(context, err);
  }

  Future<void> _void(BuildContext context, String subject, String what) async {
    final reason = await askReason(
      context,
      title: 'Void this $what?',
      action: 'Void',
    );
    if (reason == null || !context.mounted) return;
    final err = await LogScope.read(
      context,
    ).notifier!.append((o) => o.voidRecord(subject, reason));
    if (context.mounted && saved(context, err) && what == 'job') {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LogScope.of(context);
    final j = store.state.job(jobId);
    if (j == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Body(children: [Text('This job is no longer in the log.')]),
      );
    }
    final d = j.details;
    final bill = billFor(j);
    final bd = j.boundary;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(d.farmerName)),
      body: Body(
        children: [
          Text(
            '${d.workDate} · ${d.crop}${d.village.isEmpty ? '' : ' · ${d.village}'}'
            '${d.fieldName.isEmpty ? '' : ' · ${d.fieldName}'}',
          ),
          Text(
            'Drone ${d.droneUin} · ${d.pilotName} (RPC ${d.rpcNumber}) · ${formatRupees(d.ratePaisePerAcre)}/acre',
            style: t.bodySmall,
          ),
          if (j.corrections > 0)
            Text(
              'Corrected ${j.corrections} time(s); the originals are kept in the log.',
              style: t.bodySmall,
            ),
          for (final p in j.problems) Notice(p),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => push(context, JobForm(jobId: j.id)),
                child: const Text('Correct details'),
              ),
              TextButton(
                onPressed: () => _void(context, j.id, 'job'),
                child: const Text('Void job'),
              ),
            ],
          ),

          const Heading('Field area'),
          if (bd == null)
            const Text(
              'Not recorded yet. Walk the boundary of the sprayed area.',
            ),
          if (bd != null) ...[
            Text(formatArea(bd.milliAcres), style: t.titleMedium),
            Text(
              bd.method == AreaMethod.gps
                  ? 'Walked with GPS, ${bd.points.length} points'
                        '${bd.uncertaintyMilliAcres == null ? ', accuracy not reported' : ', ± ${formatAcres(bd.uncertaintyMilliAcres!)} from GPS accuracy'}'
                  : 'Typed, not measured',
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => push(context, BoundaryScreen(j.id)),
                  child: Text(bd == null ? 'Walk boundary' : 'Walk again'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _typeArea(context, j),
                  child: const Text('Type area'),
                ),
              ),
            ],
          ),

          Heading('Sorties (${j.sorties.length})'),
          for (final s in j.sorties)
            _SortieCard(j, s, onVoid: () => _void(context, s.id, 'sortie')),
          if (j.openSorties.isEmpty)
            FilledButton.icon(
              icon: const Icon(Icons.flight_takeoff),
              label: const Text('Start sortie'),
              onPressed: () async {
                final err = await store.append(
                  (o) => o.startSortie(j.id, store.newId('sortie')),
                );
                if (context.mounted) saved(context, err);
              },
            ),

          const Heading('Bill'),
          if (bill.isDraft)
            Text(
              'DRAFT — not final',
              style: t.titleMedium?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          for (final n in bill.notes) Notice(n.message, warning: n.blocking),
          Figure(
            'Billed area',
            bill.billedMilliAcres == null
                ? 'not recorded'
                : formatArea(bill.billedMilliAcres!),
          ),
          Figure('Rate', '${formatRupees(d.ratePaisePerAcre)} per acre'),
          Figure(
            'Amount',
            bill.amountPaise == null
                ? 'no amount until the area is recorded'
                : formatRupees(bill.amountPaise!),
          ),
          Figure('Sorties report sprayed', formatAcres(bill.sortieMilliAcres)),
          Figure('Paid', formatRupees(bill.paidPaise)),
          Figure(
            'Balance due',
            bill.balancePaise == null
                ? 'not known yet'
                : bill.balancePaise! < 0
                ? 'none: overpaid by ${formatRupees(-bill.balancePaise!)}'
                : formatRupees(bill.balancePaise!),
          ),
          for (final p in j.payments)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${p.payment.paidOn} · ${formatRupees(p.payment.amountPaise)}',
              ),
              subtitle: Text(
                [
                  p.payment.method,
                  p.payment.note,
                ].where((s) => s.isNotEmpty).join(' · '),
              ),
              trailing: TextButton(
                onPressed: () => _void(context, p.id, 'payment'),
                child: const Text('Void'),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => push(context, PaymentForm(j.id)),
                  child: const Text('Record payment'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => shareText(
                    context,
                    billText(
                      bill,
                      operatorName: store.settings['business'] ?? '',
                    ),
                    'Spray bill ${d.farmerName} ${d.workDate}',
                  ),
                  child: Text(bill.isDraft ? 'Share draft' : 'Share bill'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SortieCard extends StatelessWidget {
  const _SortieCard(this.job, this.s, {required this.onVoid});
  final JobView job;
  final SortieView s;
  final VoidCallback onVoid;

  @override
  Widget build(BuildContext context) {
    final e = s.end;
    final t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              e == null
                  ? 'In flight since ${stampOf(s.start.startedAt)} IST'
                  : '${stampOf(s.start.startedAt)}–${stampOf(e.endedAt).substring(11)} IST'
                        '${s.corrected ? ' · corrected' : ''}',
              style: t.titleMedium,
            ),
            if (e != null) ...[
              Text(
                '${formatAcres(e.areaMilliAcres)} · ${e.batteries} battery(ies) · ${formatMilli(e.waterMilliL)} L water',
              ),
              for (final p in e.products)
                Text(
                  '${p.name}${p.regNo.isEmpty ? ' (no reg. no.)' : ' · Reg. ${p.regNo}'}: ${formatMilli(p.qtyMilli)} ${p.unit.name}',
                ),
              if (!e.labelChecked)
                const Text('Label not stated as checked for drone use'),
            ],
            Wrap(
              spacing: 8,
              children: [
                if (e == null)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(120, 48),
                    ),
                    onPressed: () => push(context, SortieForm(job.id, s.id)),
                    child: const Text('End sortie'),
                  )
                else
                  TextButton(
                    onPressed: () => push(context, SortieForm(job.id, s.id)),
                    child: const Text('Correct'),
                  ),
                TextButton(onPressed: onVoid, child: const Text('Void')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
