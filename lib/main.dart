import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/field_capture.dart';
import 'data/log_repository.dart';
import 'data/log_store.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LogRepository repository;
  try {
    repository = LogRepository(await SharedPreferences.getInstance());
  } on Exception {
    // The home screen says nothing can be kept.
    repository = LogRepository.unavailable();
  }
  final loaded = await repository.load();
  runApp(
    DroneSprayApp(
      store: LogStore(repository, loaded),
      capture: DeviceCapture(),
    ),
  );
}

class DroneSprayApp extends StatefulWidget {
  const DroneSprayApp({required this.store, required this.capture, super.key});

  final LogStore store;
  final FieldCapture capture;

  @override
  State<DroneSprayApp> createState() => _DroneSprayAppState();
}

class _DroneSprayAppState extends State<DroneSprayApp> {
  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LogScope(
      notifier: widget.store,
      capture: widget.capture,
      child: MaterialApp(
        title: 'Drone Spray Log',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const HomeScreen(),
      ),
    );
  }
}
