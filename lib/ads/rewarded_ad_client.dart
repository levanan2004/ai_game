import '../logic/rewarded_ad.dart';

/// Loads and shows AdMob rewarded ads. The web build uses a no-op.
abstract class RewardedAds {
  /// Initializes the ads SDK. Does not request an ad.
  Future<void> start();

  /// Requests [kind] once the player has opened a reward screen.
  Future<void> prepare(RewardedAdKind kind);

  Future<RewardedAdResult> show(RewardedAdKind kind);
}
