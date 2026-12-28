import 'package:flutter/material.dart';

import '../domain/fixed.dart';
import '../domain/geo.dart';
import '../domain/log.dart';
import 'app_scope.dart';
import 'common.dart';

/// Walk the field and mark each corner or bend in order. Nothing is
/// recorded until Save; then the points and the area go into the log.
class BoundaryScreen extends StatefulWidget {
  const BoundaryScreen(this.jobId, {super.key});
  final String jobId;

  @override
  State<BoundaryScreen> createState() => _BoundaryScreenState();
}

class _BoundaryScreenState extends State<BoundaryScreen> {
  final List<GeoFix> points = [];
  final reason = TextEditingController();
  bool busy = false;
  String? lastProblem;

  Future<void> _mark() async {
    setState(() => busy = true);
    final r = await LogScope.read(context).capture.locate();
    if (!mounted) return;
    setState(() {
      busy = false;
      lastProblem = r.problem;
      if (r.fix != null) points.add(r.fix!);
    });
  }

  Future<void> _save(BoundaryMeasure m) async {
    final store = LogScope.read(context).notifier!;
    String? err;
    try {
      final b = Boundary.fromMeasure(m);
      err = await store.append(
        (o) => o.setBoundary(widget.jobId, b, reason: reason.text),
      );
    } on LogException catch (e) {
      err = e.message;
    }
    if (mounted && saved(context, err)) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final j = LogScope.of(context).state.job(widget.jobId);
    final replacing = j?.boundary != null;
    final m = measureBoundary(points);
    final t = Theme.of(context).textTheme;
    final band = m.uncertaintyMilliAcres;
    return Scaffold(
      appBar: AppBar(title: const Text('Walk the boundary')),
      body: Body(
        children: [
          const Text(
            'Stand at a corner of the sprayed area and tap Mark point. Walk round the edge in one direction, '
            'marking every corner and bend. Do not mark the first corner again at the end.',
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: busy ? null : _mark,
            icon: const Icon(Icons.my_location),
            label: Text(
              busy ? 'Getting a GPS fix…' : 'Mark point ${points.length + 1}',
            ),
          ),
          if (lastProblem != null) Notice(lastProblem!),
          const SizedBox(height: 12),
          if (points.isNotEmpty && m.ok) ...[
            Text(
              'Area so far: ${formatArea(m.milliAcres)}',
              style: t.titleMedium,
            ),
            Text(
              band == null
                  ? 'The phone gave no accuracy for some points: margin unknown.'
                  : 'GPS accuracy alone could move this by ± ${formatAcres(band)}.',
            ),
            if (band != null && band * 10 > m.milliAcres)
              const Notice(
                'The margin is more than a tenth of the area. Wait for a better fix at each corner, or mark more points.',
              ),
          ],
          if (points.isNotEmpty && !m.ok)
            Notice(m.problem!, warning: points.length >= 3),
          if (m.mockedCount > 0)
            Notice(
              '${m.mockedCount} point(s) came from a mock-location app. A bill from them will be a draft.',
            ),
          for (var i = 0; i < points.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                '${i + 1}. ${formatLatLng(points[i].lat, points[i].lng)}',
              ),
              subtitle: Text(
                points[i].accuracyM == null
                    ? 'accuracy not reported'
                    : '± ${points[i].accuracyM!.round()} m',
              ),
            ),
          if (points.isNotEmpty)
            TextButton(
              onPressed: () => setState(points.removeLast),
              child: const Text('Undo last point'),
            ),
          if (replacing)
            Field(reason, 'Reason for replacing the recorded area *'),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: m.ok ? () => _save(m) : null,
            child: const Text('Save boundary'),
          ),
        ],
      ),
    );
  }
}
