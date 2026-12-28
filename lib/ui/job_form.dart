import 'package:flutter/material.dart';

import '../domain/billing.dart';
import '../domain/dates.dart';
import '../domain/fixed.dart';
import '../domain/log.dart';
import 'app_scope.dart';
import 'common.dart';
import 'job_screen.dart';

/// New job, or (with [jobId]) a correction of one.
class JobForm extends StatefulWidget {
  const JobForm({this.jobId, super.key});
  final String? jobId;

  @override
  State<JobForm> createState() => _JobFormState();
}

class _JobFormState extends State<JobForm> {
  final farmer = TextEditingController();
  final phone = TextEditingController();
  final village = TextEditingController();
  final field = TextEditingController();
  final crop = TextEditingController();
  final date = TextEditingController();
  final rate = TextEditingController();
  final uin = TextEditingController();
  final pilot = TextEditingController();
  final rpc = TextEditingController();
  final reason = TextEditingController();

  /// The date put in the form when it opened, to catch a form left open
  /// past midnight.
  String _openedOn = '';

  @override
  void initState() {
    super.initState();
    final store = LogScope.read(context).notifier!;
    final j = widget.jobId == null ? null : store.state.job(widget.jobId!);
    if (j != null) {
      final d = j.details;
      farmer.text = d.farmerName;
      phone.text = d.farmerPhone;
      village.text = d.village;
      field.text = d.fieldName;
      crop.text = d.crop;
      date.text = d.workDate;
      rate.text = formatFixed(d.ratePaisePerAcre, 2);
      uin.text = d.droneUin;
      pilot.text = d.pilotName;
      rpc.text = d.rpcNumber;
    } else {
      final s = store.settings;
      _openedOn = today();
      date.text = _openedOn;
      rate.text = s['rate'] ?? '';
      uin.text = s['uin'] ?? '';
      pilot.text = s['pilot'] ?? '';
      rpc.text = s['rpc'] ?? '';
    }
  }

  JobDetails get _details => JobDetails(
    farmerName: farmer.text.trim(),
    farmerPhone: phone.text.trim(),
    village: village.text.trim(),
    fieldName: field.text.trim(),
    crop: crop.text.trim(),
    workDate: date.text.trim(),
    ratePaisePerAcre: parseRupees(rate.text) ?? 0,
    droneUin: uin.text.trim(),
    pilotName: pilot.text.trim(),
    rpcNumber: rpc.text.trim(),
  );

  Future<void> _save() async {
    final store = LogScope.read(context).notifier!;
    if (parseRupees(rate.text) == null && rate.text.trim().isNotEmpty) {
      saved(
        context,
        'The rate must be rupees with at most 2 decimals, e.g. 650 or 650.50.',
      );
      return;
    }
    if (_openedOn.isNotEmpty &&
        date.text.trim() == _openedOn &&
        today() != _openedOn) {
      setState(() {
        _openedOn = today();
        date.text = _openedOn;
      });
      saved(
        context,
        'This form was opened on an earlier day. The work date is now set to today; check it and save again.',
      );
      return;
    }
    final d = _details;
    final id = widget.jobId;
    String? err;
    String? newId;
    if (id == null) {
      newId = store.newId('job');
      err = await store.append((o) => o.openJob(newId!, d));
    } else {
      err = await store.append((o) => o.correctJob(id, d, reason.text));
    }
    if (!mounted || !saved(context, err)) return;
    if (newId != null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => JobScreen(newId!)),
      );
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LogScope.of(context);
    final correcting = widget.jobId != null;
    final job = correcting ? store.state.job(widget.jobId!) : null;
    String? preview;
    if (job != null && job.boundary != null) {
      final before = billFor(job).amountPaise!;
      final after = amountFor(
        parseRupees(rate.text) ?? 0,
        job.boundary!.milliAcres,
      );
      if (before != after) {
        preview =
            'This changes the bill from ${formatRupees(before)} to ${formatRupees(after)}.'
            '${job.payments.isEmpty ? '' : ' Payments already recorded stay as they are.'}';
      }
    }
    void changed(String _) => setState(() {});
    return Scaffold(
      appBar: AppBar(
        title: Text(correcting ? 'Correct job details' : 'New job'),
      ),
      body: Body(
        children: [
          Field(farmer, 'Farmer name *'),
          Field(phone, 'Farmer phone'),
          Field(village, 'Village'),
          Field(field, 'Field / survey no.'),
          Field(crop, 'Crop *'),
          Field(
            date,
            'Work date (yyyy-mm-dd) *',
            helper: isDate(date.text)
                ? null
                : 'Use yyyy-mm-dd, e.g. ${today()}',
            onChanged: changed,
          ),
          Field(
            rate,
            'Rate, ₹ per acre *',
            number: true,
            onChanged: changed,
            helper:
                'Your agreed rate with this farmer. Copied into this job, so changing your default later never re-prices it.',
          ),
          Field(
            uin,
            'Drone registration (UIN) *',
            helper: 'As issued on Digital Sky (Drone Rules, 2021).',
          ),
          Field(pilot, 'Remote pilot name *'),
          Field(rpc, 'Remote Pilot Certificate no. *'),
          if (correcting) Field(reason, 'Reason for the correction *'),
          if (preview != null) Notice(preview, warning: false),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _save,
            child: Text(correcting ? 'Save correction' : 'Create job'),
          ),
          if (!correcting)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Defaults for rate, drone and pilot come from Operator details.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}
