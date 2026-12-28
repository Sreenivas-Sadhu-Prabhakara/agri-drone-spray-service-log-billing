import 'package:flutter/widgets.dart';

import '../data/field_capture.dart';
import '../data/log_store.dart';

/// Hands the log and the GPS down the tree and rebuilds what depends on it.
class LogScope extends InheritedNotifier<LogStore> {
  const LogScope({
    required LogStore super.notifier,
    required this.capture,
    required super.child,
    super.key,
  });

  final FieldCapture capture;

  static LogStore of(BuildContext context) {
    final store = context
        .dependOnInheritedWidgetOfExactType<LogScope>()
        ?.notifier;
    assert(store != null, 'No LogScope above this widget');
    return store!;
  }

  static LogScope read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<LogScope>();
    assert(scope != null, 'No LogScope above this widget');
    return scope!;
  }
}
