import '../logic/rewarded_ad.dart';
import 'rewarded_ad_client.dart';

class _StubRewardedAds implements RewardedAds {
  @override
  Future<void> start() async {}

  @override
  bool isReady(RewardedAdKind kind) => false;

  @override
  void ensurePreloaded() {}

  @override
  Future<void> prepare(RewardedAdKind kind) async {}

  @override
  Future<RewardedAdResult> show(RewardedAdKind kind) async =>
      RewardedAdResult.unavailable;

  @override
  Future<RewardedAdResult> showBestAvailable({
    RewardedAdKind preferred = RewardedAdKind.xu,
  }) async => RewardedAdResult.unavailable;

  @override
  Future<RewardedAdResult> showMandatoryAd() async =>
      RewardedAdResult.unavailable;
}

final RewardedAds rewardedAds = _StubRewardedAds();
