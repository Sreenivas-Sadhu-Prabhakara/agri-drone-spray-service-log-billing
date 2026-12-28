import 'package:flutter/material.dart';

import '../domain/dates.dart';
import '../domain/fixed.dart';
import '../domain/logbook.dart';
import 'app_scope.dart';
import 'common.dart';

/// The running sortie-and-chemical logbook over every job.
class LogbookScreen extends StatelessWidget {
  const LogbookScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final book = logbookOf(LogScope.of(context).state);
    final t = Theme.of(context).textTheme;
    final bpa = book.batteriesPerAcreE2;
    return Scaffold(
      appBar: AppBar(title: const Text('Logbook')),
      body: Body(
        children: [
          const Notice(layoutNotice, warning: false),
          Figure(
            'Sorties logged',
            '${book.rows.length}${book.openSorties == 0 ? '' : ' (+${book.openSorties} still open, not counted)'}',
          ),
          Figure(
            'Area sprayed (as the sorties report it)',
            formatArea(book.totalMilliAcres),
          ),
          Figure(
            'Batteries',
            '${book.totalBatteries}${bpa == null ? '' : ' · ${formatFixed(bpa, 2, minFraction: 2)} per acre'}',
          ),
          if (book.labelUncheckedCount > 0)
            Notice(
              '${book.labelUncheckedCount} sortie(s) have no statement that the label allows drone application.',
            ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: book.rows.isEmpty
                      ? null
                      : () => shareText(
                          context,
                          '# $layoutNotice\n${sortieCsv(book)}',
                          'Drone sortie log CSV',
                        ),
                  child: const Text('Share sorties CSV'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: book.chemicals.isEmpty
                      ? null
                      : () => shareText(
                          context,
                          '# $layoutNotice\n${chemicalCsv(book)}',
                          'Drone chemical log CSV',
                        ),
                  child: const Text('Share chemicals CSV'),
                ),
              ),
            ],
          ),
          Heading('Chemicals (${book.chemicals.length})'),
          if (book.chemicals.isEmpty)
            const Text('No sortie logged yet, so no chemical either.'),
          for (final c in book.chemicals)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.displayName, style: t.titleMedium),
                    Text(
                      'Reg. no.: ${c.regNos.isEmpty ? 'none noted' : c.regNos.join(', ')}',
                    ),
                    Text(
                      '${c.uses} use(s) · ${formatAcres(c.areaMilliAcres)} treated',
                    ),
                    if (c.mlMilli > 0)
                      Text('Total: ${formatMilli(c.mlMilli)} ml'),
                    if (c.gMilli > 0) Text('Total: ${formatMilli(c.gMilli)} g'),
                    for (final f in c.flags)
                      Text(
                        'Check: $f',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          Heading('Sorties (${book.rows.length})'),
          for (var i = 0; i < book.rows.length; i++)
            _row(context, i + 1, book.rows[i]),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, int n, SortieRow r) {
    final d = r.job.details;
    final e = r.end;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '#$n · ${stampOf(r.sortie.start.startedAt)} IST · ${r.minutes} min',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              '${d.farmerName} · ${d.crop}${d.village.isEmpty ? '' : ' · ${d.village}'}',
            ),
            Text('Drone ${d.droneUin} · ${d.pilotName} (RPC ${d.rpcNumber})'),
            Text(
              '${formatAcres(e.areaMilliAcres)} · ${e.batteries} batt (${formatFixed(r.batteriesPerAcreE2, 2, minFraction: 2)}/ac) · '
              '${formatMilli(r.waterPerAcreMilliL)} L/ac',
            ),
            for (final p in e.products)
              Text(
                '${p.name}: ${formatMilli(p.qtyMilli)} ${p.unit.name} = ${formatMilli(r.dosePerAcreMilli(p))} ${p.unit.name}/ac',
              ),
            if (r.reasons.isNotEmpty)
              Text('Corrected: ${r.reasons.join(' | ')}'),
          ],
        ),
      ),
    );
  }
}
