import 'dart:async';

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:flutter/widgets.dart';

import '../logic/platform_flags.dart';
import 'ad_consent.dart';
import 'ad_launch.dart';

var _launchStarted = false;

/// After the first screen is up, ask for tracking permission on iOS.
/// No ad is requested until the player opens a reward screen.
Future<void> launchMobileAds() async {
  if (_launchStarted || !rewardedAdsOffered) return;
  _launchStarted = true;
  final pending = prepareMobileAds(
    ios: isIosApp,
    waitUntilActive: waitUntilAppActive,
    requestTracking: requestIosTracking,
    startSdk: () async {},
  );
  armAdConsent(pending);
  await pending;
}

/// Resolves once the app is in the foreground. The system dialog does not
/// appear if tracking permission is requested before that.
Future<void> waitUntilAppActive({
  Duration timeout = const Duration(seconds: 5),
}) async {
  final binding = WidgetsBinding.instance;
  if (binding.lifecycleState == AppLifecycleState.resumed) return;
  final done = Completer<void>();
  final listener = AppLifecycleListener(
    onStateChange: (state) {
      if (state == AppLifecycleState.resumed && !done.isCompleted) {
        done.complete();
      }
    },
  );
  try {
    await done.future.timeout(timeout, onTimeout: () {});
  } finally {
    listener.dispose();
  }
}

Future<void> requestIosTracking() async {
  try {
    final status = await AppTrackingTransparency.trackingAuthorizationStatus;
    if (status != TrackingStatus.notDetermined) return;
    await AppTrackingTransparency.requestTrackingAuthorization();
  } catch (_) {}
}
