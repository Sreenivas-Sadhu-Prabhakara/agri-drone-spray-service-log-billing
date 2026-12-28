import 'package:drone_spray_log/data/field_capture.dart';
import 'package:drone_spray_log/data/log_repository.dart';
import 'package:drone_spray_log/data/log_store.dart';
import 'package:drone_spray_log/domain/billing.dart';
import 'package:drone_spray_log/domain/geo.dart';
import 'package:drone_spray_log/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

/// Hands out the corners of the test rectangle, one per "Mark point".
class FakeCapture implements FieldCapture {
  FakeCapture(this.points);
  final List<GeoFix> points;
  var i = 0;

  @override
  Future<LocateResult> locate() async => i < points.length
      ? LocateResult.fix(points[i++])
      : const LocateResult.failed('No GPS fix within 25 seconds.');
}

Future<LogStore> pumpApp(
  WidgetTester tester, {
  double textScale = 1.0,
  FieldCapture? capture,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final repo = LogRepository(await SharedPreferences.getInstance());
  final store = LogStore(repo, await repo.load());
  var clock = t0;
  store.clock = () => clock = clock.add(const Duration(minutes: 3));
  await tester.pumpWidget(
    DroneSprayApp(store: store, capture: capture ?? FakeCapture(rectangle())),
  );
  await tester.pumpAndSettle();
  return store;
}

Future<void> tapText(WidgetTester tester, String text) async {
  final f = find.text(text);
  if (f.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(f.last);
  await tester.pumpAndSettle();
  await tester.tap(f.last);
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester, String label, String value) async {
  final f = find.widgetWithText(TextField, label);
  if (f.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.enterText(f.first, value);
  await tester.pumpAndSettle();
}

Future<void> back(WidgetTester tester) async {
  await tester.pageBack();
  await tester.pumpAndSettle();
}

/// The operator's whole day for one field, through the real screens.
Future<void> runJob(WidgetTester tester) async {
  await tapText(tester, 'New job');
  await enter(tester, 'Farmer name *', 'Farmer A');
  await enter(tester, 'Village', 'Village X');
  await enter(tester, 'Crop *', 'Paddy');
  await enter(tester, 'Rate, ₹ per acre *', '650');
  await enter(tester, 'Drone registration (UIN) *', 'UA-TEST-0001');
  await enter(tester, 'Remote pilot name *', 'Pilot P');
  await enter(tester, 'Remote Pilot Certificate no. *', 'RPC-TEST-01');
  await tapText(tester, 'Create job');
  expect(find.text('Farmer A'), findsWidgets);

  await tapText(tester, 'Walk boundary');
  for (var i = 1; i <= 4; i++) {
    await tapText(tester, 'Mark point $i');
  }
  expect(find.text('Area so far: 1.248 acres (0.5050 ha)'), findsOneWidget);
  await tapText(tester, 'Save boundary');

  await tapText(tester, 'Start sortie');
  await tapText(tester, 'End sortie');
  await enter(tester, 'Area sprayed this sortie, acres *', '1.25');
  await enter(tester, 'Batteries used *', '2');
  await enter(tester, 'Water in the tank, litres *', '10');
  await enter(tester, 'Product 1: trade name *', 'Product A');
  await enter(tester, 'CIB&RC registration no. on the label', 'REG-A');
  await enter(tester, 'Quantity in tank *', '60');
  await tapText(
    tester,
    'I read each label: it is approved for drone application on this crop',
  );
  await tapText(tester, 'End sortie and save');

  await tapText(tester, 'Record payment');
  await enter(tester, 'Amount received, ₹ *', '500');
  await enter(tester, 'How (cash, UPI ref…)', 'UPI');
  await tapText(tester, 'Save payment');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('empty log explains the first step', (tester) async {
    await pumpApp(tester);
    expect(find.text('Drone spray log'), findsOneWidget);
    expect(find.textContaining('No jobs yet'), findsOneWidget);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('one job end to end at 390×844, text ×$scale, every screen', (
      tester,
    ) async {
      final store = await pumpApp(tester, textScale: scale);
      await runJob(tester);

      final j = store.state.jobs.single;
      final bill = billFor(j);
      // Hand calculation: 1.248 ac × ₹650 = ₹811.20; paid ₹500 → ₹311.20.
      expect(bill.billedMilliAcres, 1248);
      expect(bill.amountPaise, 81120);
      expect(bill.balancePaise, 31120);
      expect(bill.isDraft, isFalse);
      expect(find.text('₹811.20'), findsOneWidget);
      expect(find.text('₹311.20'), findsOneWidget);
      expect(j.doneSorties.single.end!.products.single.qtyMilli, 60000);

      await tester.drag(find.byType(Scrollable).first, const Offset(0, 5000));
      await tester.pumpAndSettle();
      await tapText(tester, 'Correct details');
      await enter(tester, 'Rate, ₹ per acre *', '700');
      expect(
        find.text(
          'This changes the bill from ₹811.20 to ₹873.60. Payments already recorded stay as they are.',
        ),
        findsOneWidget,
      );
      await back(tester);

      await back(tester); // job → home
      expect(find.textContaining('Still due: ₹311.20'), findsOneWidget);
      await tapText(tester, 'Logbook');
      expect(find.text('Product A'), findsOneWidget);
      final dose = find.textContaining('Product A: 60 ml = 48 ml/ac');
      await tester.scrollUntilVisible(
        dose,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(dose, findsOneWidget);
      await back(tester);
      await tapText(tester, 'Backup & sync');
      expect(find.text('5 entries on this phone.'), findsOneWidget);
      await back(tester);
      await tester.tap(find.byTooltip('Operator details'));
      await tester.pumpAndSettle();
      expect(find.text('Save'), findsOneWidget);
      await back(tester);
    });
  }

  testWidgets('the log is still there after a restart', (tester) async {
    await pumpApp(tester);
    await runJob(tester);
    await tester.pumpWidget(const SizedBox());
    final again = await pumpApp(tester);
    expect(again.state.jobs.single.details.farmerName, 'Farmer A');
    expect(billFor(again.state.jobs.single).balancePaise, 31120);
  });

  testWidgets('a crossed outline cannot be saved', (tester) async {
    final r = rectangle();
    await pumpApp(tester, capture: FakeCapture([r[0], r[1], r[3], r[2]]));
    await tapText(tester, 'New job');
    await enter(tester, 'Farmer name *', 'F');
    await enter(tester, 'Crop *', 'C');
    await enter(tester, 'Rate, ₹ per acre *', '650');
    await enter(tester, 'Drone registration (UIN) *', 'U');
    await enter(tester, 'Remote pilot name *', 'P');
    await enter(tester, 'Remote Pilot Certificate no. *', 'R');
    await tapText(tester, 'Create job');
    await tapText(tester, 'Walk boundary');
    for (var i = 1; i <= 4; i++) {
      await tapText(tester, 'Mark point $i');
    }
    expect(find.textContaining('crosses itself'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Save boundary');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
  });

  testWidgets('an unreadable saved log is kept aside and stops recording', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      LogRepository.logKey: '[{"id":"x"',
    });
    final store = await pumpApp(tester);
    expect(find.textContaining('could not be read'), findsOneWidget);
    expect(
      await store.append((o) => o.openJob('J', details())),
      contains('stopped'),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(LogRepository.quarantineKey), '[{"id":"x"');
    expect(prefs.getString(LogRepository.logKey), '[{"id":"x"');
  });
}
