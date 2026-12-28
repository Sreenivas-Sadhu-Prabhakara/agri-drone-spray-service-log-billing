import 'package:flutter/material.dart';

import '../domain/billing.dart';
import '../domain/dates.dart';
import '../domain/fixed.dart';
import '../domain/log.dart';
import 'app_scope.dart';
import 'common.dart';

class PaymentForm extends StatefulWidget {
  const PaymentForm(this.jobId, {super.key});
  final String jobId;

  @override
  State<PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends State<PaymentForm> {
  final amount = TextEditingController();
  final date = TextEditingController();
  final method = TextEditingController();
  final note = TextEditingController();
  String _openedOn = '';

  @override
  void initState() {
    super.initState();
    _openedOn = today();
    date.text = _openedOn;
  }

  Future<void> _save() async {
    final paise = parseRupees(amount.text);
    if (paise == null) {
      saved(context, 'Enter the amount in rupees, at most 2 decimals.');
      return;
    }
    if (!isDate(date.text.trim())) {
      saved(context, 'Enter the date paid as yyyy-mm-dd.');
      return;
    }
    if (date.text.trim() == _openedOn && today() != _openedOn) {
      setState(() => date.text = _openedOn = today());
      saved(
        context,
        'This form was opened on an earlier day. The date is now today; check it and save again.',
      );
      return;
    }
    final store = LogScope.read(context).notifier!;
    final p = Payment(
      jobId: widget.jobId,
      amountPaise: paise,
      paidOn: date.text.trim(),
      method: method.text.trim(),
      note: note.text.trim(),
    );
    final err = await store.append(
      (o) => o.recordPayment(store.newId('pay'), p),
    );
    if (mounted && saved(context, err)) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final j = LogScope.of(context).state.job(widget.jobId);
    final bal = j == null ? null : billFor(j).balancePaise;
    return Scaffold(
      appBar: AppBar(title: const Text('Record payment')),
      body: Body(
        children: [
          Text(
            bal == null
                ? 'No bill amount yet (no field area).'
                : 'Balance due: ${formatRupees(bal)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          Field(amount, 'Amount received, ₹ *', number: true),
          Field(date, 'Date paid (yyyy-mm-dd) *'),
          Field(method, 'How (cash, UPI ref…)'),
          Field(note, 'Note'),
          FilledButton(onPressed: _save, child: const Text('Save payment')),
        ],
      ),
    );
  }
}
