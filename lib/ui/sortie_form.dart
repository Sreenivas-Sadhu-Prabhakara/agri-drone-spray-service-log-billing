import 'package:flutter/material.dart';

import '../domain/fixed.dart';
import '../domain/log.dart';
import '../domain/logbook.dart';
import 'app_scope.dart';
import 'common.dart';

class _ProductRow {
  final name = TextEditingController();
  final reg = TextEditingController();
  final qty = TextEditingController();
  QtyUnit unit = QtyUnit.ml;
}

/// Ends an open sortie, or corrects an ended one.
class SortieForm extends StatefulWidget {
  const SortieForm(this.jobId, this.sortieId, {super.key});
  final String jobId;
  final String sortieId;

  @override
  State<SortieForm> createState() => _SortieFormState();
}

class _SortieFormState extends State<SortieForm> {
  final area = TextEditingController();
  final batteries = TextEditingController();
  final water = TextEditingController();
  final reason = TextEditingController();
  final List<_ProductRow> rows = [_ProductRow()];
  bool labelChecked = false;
  SortieView? sortie;

  @override
  void initState() {
    super.initState();
    final j = LogScope.read(context).notifier!.state.job(widget.jobId);
    sortie = j?.sorties.where((s) => s.id == widget.sortieId).firstOrNull;
    final e = sortie?.end;
    if (e != null) _fill(e, withFigures: true);
  }

  void _fill(SortieEnd e, {required bool withFigures}) {
    if (withFigures) {
      area.text = formatMilli(e.areaMilliAcres);
      batteries.text = '${e.batteries}';
      labelChecked = e.labelChecked;
    }
    water.text = formatMilli(e.waterMilliL);
    rows
      ..clear()
      ..addAll([
        for (final p in e.products)
          _ProductRow()
            ..name.text = p.name
            ..reg.text = p.regNo
            ..qty.text = formatMilli(p.qtyMilli)
            ..unit = p.unit,
      ]);
  }

  /// The most recent ended sortie anywhere, for "same mix as last time".
  SortieEnd? get _lastMix {
    final book = logbookOf(LogScope.read(context).notifier!.state);
    return book.rows.isEmpty ? null : book.rows.last.end;
  }

  String? _parseError() {
    if (parseMilli(area.text) == null) {
      return 'Area sprayed: acres with at most 3 decimals.';
    }
    if (int.tryParse(batteries.text.trim()) == null) {
      return 'Batteries used: a whole number.';
    }
    if (parseMilli(water.text) == null) {
      return 'Water: litres with at most 3 decimals.';
    }
    for (final r in rows) {
      if (parseMilli(r.qty.text) == null) {
        return 'Quantity of ${r.name.text.isEmpty ? 'each product' : r.name.text}: at most 3 decimals.';
      }
    }
    return null;
  }

  Future<void> _save() async {
    final s = sortie;
    if (s == null) return;
    final perr = _parseError();
    if (perr != null) {
      saved(context, perr);
      return;
    }
    final store = LogScope.read(context).notifier!;
    final end = SortieEnd(
      jobId: widget.jobId,
      // Ending: the moment Save is tapped. Correcting: the time already logged.
      endedAt: s.end?.endedAt ?? store.clock(),
      areaMilliAcres: parseMilli(area.text)!,
      batteries: int.parse(batteries.text.trim()),
      waterMilliL: parseMilli(water.text)!,
      products: [
        for (final r in rows)
          TankProduct(
            name: r.name.text.trim(),
            regNo: r.reg.text.trim(),
            qtyMilli: parseMilli(r.qty.text)!,
            unit: r.unit,
          ),
      ],
      labelChecked: labelChecked,
    );
    final err = await store.append(
      (o) => o.endSortie(s.id, end, reason: reason.text),
    );
    if (mounted && saved(context, err)) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final correcting = sortie?.end != null;
    final last = correcting ? null : _lastMix;
    return Scaffold(
      appBar: AppBar(title: Text(correcting ? 'Correct sortie' : 'End sortie')),
      body: Body(
        children: [
          Field(
            area,
            'Area sprayed this sortie, acres *',
            number: true,
            helper: 'As the drone controller reports it, or your best measure.',
          ),
          Field(batteries, 'Batteries used *', integer: true),
          Field(water, 'Water in the tank, litres *', number: true),
          const Heading('Tank mix'),
          if (last != null)
            OutlinedButton(
              onPressed: () => setState(() => _fill(last, withFigures: false)),
              child: const Text('Same mix as the last sortie'),
            ),
          for (var i = 0; i < rows.length; i++) _productCard(i),
          TextButton.icon(
            onPressed: () => setState(() => rows.add(_ProductRow())),
            icon: const Icon(Icons.add),
            label: const Text('Add product to the mix'),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: labelChecked,
            onChanged: (v) => setState(() => labelChecked = v ?? false),
            title: const Text(
              'I read each label: it is approved for drone application on this crop',
            ),
            subtitle: const Text(
              'Your statement. This app holds no list of approved products and cannot check it.',
            ),
          ),
          if (correcting) Field(reason, 'Reason for the correction *'),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _save,
            child: Text(correcting ? 'Save correction' : 'End sortie and save'),
          ),
        ],
      ),
    );
  }

  Widget _productCard(int i) {
    final r = rows[i];
    return Card(
      key: ObjectKey(r),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Column(
          children: [
            Field(r.name, 'Product ${i + 1}: trade name *'),
            Field(r.reg, 'CIB&RC registration no. on the label'),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Field(r.qty, 'Quantity in tank *', number: true),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 120,
                  child: DropdownButtonFormField<QtyUnit>(
                    isExpanded: true,
                    initialValue: r.unit,
                    decoration: const InputDecoration(labelText: 'Unit'),
                    items: [
                      for (final u in QtyUnit.values)
                        DropdownMenuItem(value: u, child: Text(u.name)),
                    ],
                    onChanged: (u) => setState(() => r.unit = u ?? QtyUnit.ml),
                  ),
                ),
              ],
            ),
            if (rows.length > 1)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() => rows.removeAt(i)),
                  child: const Text('Remove'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
