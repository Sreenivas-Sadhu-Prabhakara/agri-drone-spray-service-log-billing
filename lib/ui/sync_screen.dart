import 'package:flutter/material.dart';

import '../domain/sync.dart';
import 'app_scope.dart';
import 'common.dart';

/// "Sync later" with no server: export the log here, import it there.
class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  final paste = TextEditingController();
  String? result;
  bool failed = false;

  Future<void> _import() async {
    final store = LogScope.read(context).notifier!;
    try {
      final r = merge(store.entries, readExport(paste.text));
      if (r.added == 0) {
        setState(() {
          failed = false;
          result =
              'Nothing new: all ${r.alreadyHad} entries in that export are already on this phone.';
        });
        return;
      }
      final err = await store.appendAll(r.merged);
      setState(() {
        failed = err != null;
        result =
            err ??
            'Added ${r.added} new entries (${r.alreadyHad} were already here). Nothing was overwritten.';
        if (err == null) paste.clear();
      });
    } on FormatException catch (e) {
      setState(() {
        failed = true;
        result = 'Nothing imported. ${e.message}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LogScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Backup & sync')),
      body: Body(
        children: [
          const Notice(
            'There is no server and no automatic sync. Phones do not update each other. '
            'To move or merge the log: export it here and import it on the other phone. '
            'Import only adds entries that phone has not seen; it never overwrites or deletes.',
            warning: false,
          ),
          const Heading('Export'),
          Text('${store.entries.length} entries on this phone.'),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: store.entries.isEmpty
                ? null
                : () => shareText(
                    context,
                    exportLog(store.entries, DateTime.now()),
                    'Drone spray log export',
                  ),
            child: const Text('Export the whole log'),
          ),
          const SizedBox(height: 4),
          Text(
            'The export holds farmers\' names and phone numbers. Send it only to your own phones or storage.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const Heading('Import'),
          TextField(
            controller: paste,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Paste an export here',
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _import, child: const Text('Import')),
          if (result != null) Notice(result!, warning: failed),
        ],
      ),
    );
  }
}
