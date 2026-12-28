import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../domain/geo.dart';

/// A location attempt: a fix, or the plain reason there is none.
class LocateResult {
  const LocateResult.fix(GeoFix this.fix) : problem = null;
  const LocateResult.failed(String this.problem) : fix = null;

  final GeoFix? fix;
  final String? problem;
}

/// The one thing the app needs from the hardware. Tests pass a fake.
abstract class FieldCapture {
  Future<LocateResult> locate();
}

/// The phone's GPS. Works with no network: GPS needs only the sky.
class DeviceCapture implements FieldCapture {
  @override
  Future<LocateResult> locate() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocateResult.failed(
          'Location is switched off on this phone.',
        );
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return const LocateResult.failed(
          'Location permission was refused, so the field cannot be walked. '
          'You can type the area instead; the bill will say it was typed.',
        );
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 25),
        ),
      );
      return LocateResult.fix(
        GeoFix(
          lat: p.latitude,
          lng: p.longitude,
          at: p.timestamp.toUtc(),
          // Some platforms report 0 when they have no figure.
          accuracyM: p.accuracy > 0 ? p.accuracy : null,
          mocked: p.isMocked,
        ),
      );
    } on TimeoutException {
      return const LocateResult.failed(
        'No GPS fix within 25 seconds. Stand clear of trees and try again.',
      );
    } on Exception catch (e) {
      return LocateResult.failed('Could not get a location: $e');
    }
  }
}
