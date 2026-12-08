import '../logic/rewarded_ad.dart';

/// How long the first screen stays up before the tracking dialog.
const iosTrackingPromptDelay = Duration(seconds: 1);

/// Google's sample rewarded ad. Debug builds use it so a dev device can
/// watch an ad; release builds use the real AdMob units.
const iosRewardedTestUnit = 'ca-app-pub-3940256099942544/1712485313';

/// Google's sample Android rewarded ad. Debug builds use it so a dev device
/// can watch an ad; release builds use the real AdMob units.
const androidRewardedTestUnit = 'ca-app-pub-3940256099942544/5224354917';

/// Real iOS units in release. A debug build always gets the sample unit.
String iosRewardedUnit({
  required bool debug,
  required RewardedAdKind kind,
  required String xu,
  required String phaLe,
}) => debug
    ? iosRewardedTestUnit
    : switch (kind) {
        RewardedAdKind.xu => xu,
        RewardedAdKind.phaLe => phaLe,
      };

/// Real Android units in release. A debug build always gets the sample unit.
String androidRewardedUnit({
  required bool debug,
  required RewardedAdKind kind,
  required String xu,
  required String phaLe,
}) => debug
    ? androidRewardedTestUnit
    : switch (kind) {
        RewardedAdKind.xu => xu,
        RewardedAdKind.phaLe => phaLe,
      };

/// App Review order: the app is active, the first screen has been visible,
/// and iOS tracking permission is requested before [startSdk]. Launch passes
/// an empty [startSdk]; an ad is requested only after the player opens a
/// reward screen.
Future<void> prepareMobileAds({
  required bool ios,
  required Future<void> Function() waitUntilActive,
  required Future<void> Function() requestTracking,
  required Future<void> Function() startSdk,
  Duration promptDelay = iosTrackingPromptDelay,
}) async {
  await waitUntilActive();
  if (ios) {
    if (promptDelay > Duration.zero) {
      await Future<void>.delayed(promptDelay);
    }
    await requestTracking();
  }
  await startSdk();
}
