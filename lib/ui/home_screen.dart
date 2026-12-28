import 'package:flutter/material.dart';

import '../domain/billing.dart';
import '../domain/fixed.dart';
import 'app_scope.dart';
import 'common.dart';
import 'job_form.dart';
import 'job_screen.dart';
import 'logbook_screen.dart';
import 'settings_screen.dart';
import 'sync_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = LogScope.of(context);
    final s = store.state;
    final open = [for (final j in s.jobs) ...j.openSorties.map((o) => (j, o))];
    final (:due, :unknown, :overpaid, :overpaidJobs) = dueTotals(s.jobs);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Drone spray log'),
        actions: [
          IconButton(
            tooltip: 'Operator details',
            icon: const Icon(Icons.badge_outlined),
            onPressed: () => push(context, const SettingsScreen()),
          ),
        ],
      ),
      body: Body(
        children: [
          if (store.loadProblem != null) ...[
            Notice(store.loadProblem!),
            OutlinedButton(
              onPressed: () =>
                  copyText(context, store.unreadable ?? '', 'Unreadable data'),
              child: const Text('Copy the unreadable data'),
            ),
          ],
          if (!store.isPersistent)
            const Notice(
              'This phone gave the app no storage, so nothing can be recorded.',
            ),
          for (final p in s.problems) Notice(p),
          for (final (j, _) in open)
            Notice(
              'Sortie in progress: ${j.details.farmerName} · ${j.details.fieldName}. End it on the job.',
              warning: false,
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => push(context, const JobForm()),
            icon: const Icon(Icons.add),
            label: const Text('New job'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => push(context, const LogbookScreen()),
                  child: const Text('Logbook'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => push(context, const SyncScreen()),
                  child: const Text('Backup & sync'),
                ),
              ),
            ],
          ),
          Heading('Jobs (${s.jobs.length})'),
          if (s.jobs.isNotEmpty)
            Text(
              'Still due: ${formatRupees(due)}'
              '${unknown == 0 ? '' : ' + $unknown job(s) with no field area yet'}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          if (overpaidJobs > 0)
            Notice(
              'Overpaid on $overpaidJobs job(s), by ${formatRupees(overpaid)} in all. '
              'This is not taken off what others owe: open the job to fix it.',
            ),
          if (s.jobs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No jobs yet. A job is one field for one farmer: walk its boundary, '
                'log each sortie with what was in the tank, then share the bill.',
              ),
            ),
          for (final j in s.jobs) _JobTile(j.id),
          const SizedBox(height: 20),
          Text(
            'Everything stays on this phone. There is no server and no automatic '
            'sync: use Backup & sync to move the log to another phone.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _JobTile extends StatelessWidget {
  const _JobTile(this.jobId);
  final String jobId;

  @override
  Widget build(BuildContext context) {
    final j = LogScope.of(context).state.job(jobId)!;
    final b = billFor(j);
    final d = j.details;
    final area = j.boundary == null
        ? 'no area'
        : formatAcres(j.boundary!.milliAcres);
    final money = b.balancePaise == null
        ? 'not billable yet'
        : b.balancePaise! == 0
        ? 'paid ${formatRupees(b.paidPaise)}'
        : b.balancePaise! < 0
        ? 'OVERPAID by ${formatRupees(-b.balancePaise!)}'
        : '${formatRupees(b.balancePaise!)} due';
    return Card(
      child: ListTile(
        title: Text(
          '${d.farmerName}${d.fieldName.isEmpty ? '' : ' · ${d.fieldName}'}',
        ),
        subtitle: Text(
          '${d.workDate} · ${d.crop} · $area · ${j.doneSorties.length} sortie(s)\n'
          '$money${b.isDraft ? ' · DRAFT' : ''}${j.corrections > 0 ? ' · corrected' : ''}',
        ),
        isThreeLine: true,
        onTap: () => push(context, JobScreen(jobId)),
      ),
    );
  }
}
