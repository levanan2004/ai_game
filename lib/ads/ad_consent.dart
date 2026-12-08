/// Completes after the iOS tracking prompt has been asked, or immediately
/// on Android. An ad request waits for this so it never starts first.
Future<void>? _consent;

void armAdConsent(Future<void> pending) {
  _consent ??= pending;
}

Future<void> waitForAdConsent() => _consent ?? Future<void>.value();
