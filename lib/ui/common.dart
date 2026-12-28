import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/dates.dart';

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Shows [error] if there is one; returns true when the change was saved.
bool saved(BuildContext context, String? error) {
  if (error == null) return true;
  showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Not saved'),
      content: Text(error),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
      ],
    ),
  );
  return false;
}

/// Asks for a reason; null when cancelled.
Future<String?> askReason(
  BuildContext context, {
  required String title,
  required String action,
}) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Reason (kept in the log) *',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(88, 48)),
          onPressed: () => Navigator.pop(ctx, c.text),
          child: Text(action),
        ),
      ],
    ),
  );
}

Future<void> copyText(BuildContext context, String text, String what) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showMessage(context, '$what copied');
}

/// Hands [text] to the phone's share sheet: the user picks the app. This
/// app sends nothing itself.
Future<void> shareText(
  BuildContext context,
  String text,
  String subject,
) async {
  try {
    await SharePlus.instance.share(ShareParams(text: text, subject: subject));
  } on Exception {
    if (context.mounted) {
      await copyText(context, text, 'Sharing is not available here, so it was');
    }
  }
}

/// Today in the phone's time, read at the moment it is asked for.
String today() => isoOf(DateTime.now());

Future<void> push(BuildContext context, Widget screen) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

/// A coloured card for something the user must know before trusting a screen.
class Notice extends StatelessWidget {
  const Notice(this.message, {this.warning = true, super.key});
  final String message;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Card(
      color: warning ? s.errorContainer : s.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          message,
          style: TextStyle(
            color: warning ? s.onErrorContainer : s.onSecondaryContainer,
          ),
        ),
      ),
    );
  }
}

class Field extends StatelessWidget {
  const Field(
    this.controller,
    this.label, {
    this.onChanged,
    this.helper,
    this.number = false,
    this.integer = false,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onChanged;
  final String? helper;
  final bool number;
  final bool integer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          helperMaxLines: 4,
        ),
        keyboardType: integer
            ? TextInputType.number
            : number
            ? const TextInputType.numberWithOptions(decimal: true)
            : null,
        onChanged: onChanged,
      ),
    );
  }
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge),
  );
}

/// A label above a value, for summaries.
class Figure extends StatelessWidget {
  const Figure(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.bodySmall),
          Text(value, style: t.titleMedium),
        ],
      ),
    );
  }
}

/// The standard scrolling body of every screen.
class Body extends StatelessWidget {
  const Body({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: children,
    ),
  );
}
