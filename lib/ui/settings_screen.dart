import 'package:flutter/material.dart';

import '../domain/fixed.dart';
import 'app_scope.dart';
import 'common.dart';

/// Defaults copied into each NEW job. Changing them never changes a job
/// already recorded.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final Map<String, TextEditingController> c;

  static const fields = {
    'business': 'Your name or business (printed on bills)',
    'uin': 'Default drone registration (UIN)',
    'pilot': 'Default remote pilot name',
    'rpc': 'Default Remote Pilot Certificate no.',
    'rate': 'Default rate, ₹ per acre',
  };

  @override
  void initState() {
    super.initState();
    final s = LogScope.read(context).notifier!.settings;
    c = {
      for (final k in fields.keys) k: TextEditingController(text: s[k] ?? ''),
    };
  }

  Future<void> _save() async {
    final rate = c['rate']!.text.trim();
    if (rate.isNotEmpty && parseRupees(rate) == null) {
      saved(context, 'The rate must be rupees with at most 2 decimals.');
      return;
    }
    await LogScope.read(context).notifier!.saveSettings({
      for (final e in c.entries) e.key: e.value.text.trim(),
    });
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Operator details')),
      body: Body(
        children: [
          const Text(
            'These fill in each new job. Jobs already recorded keep the figures they were made with.',
          ),
          const SizedBox(height: 12),
          for (final e in fields.entries)
            Field(c[e.key]!, e.value, number: e.key == 'rate'),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
    );
  }
}
