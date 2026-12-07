import 'package:ai_game/ads/ad_launch.dart';
import 'package:ai_game/ads/rewarded_ad_client.dart';
import 'package:ai_game/ads/rewarded_ads_stub.dart' as stub;
import 'package:ai_game/logic/rewarded_ad.dart';
import 'package:flutter_test/flutter_test.dart';

class _DefaultContractAds extends RewardedAds {
  final List<RewardedAdKind> shown = [];

  @override
  Future<void> start() async {}

  @override
  Future<RewardedAdResult> show(RewardedAdKind kind) async {
    shown.add(kind);
    return RewardedAdResult.earned;
  }
}

void main() {
  test('iOS asks for tracking and then starts ads on the first open', () async {
    final log = <String>[];
    await prepareMobileAds(
      ios: true,
      waitUntilActive: () async => log.add('active'),
      requestTracking: () async => log.add('att'),
      startSdk: () async => log.add('sdk'),
      promptDelay: Duration.zero,
    );
    expect(log, ['active', 'att', 'sdk']);
  });

  test('Android starts the ads SDK without a tracking prompt', () async {
    final log = <String>[];
    await prepareMobileAds(
      ios: false,
      waitUntilActive: () async => log.add('active'),
      requestTracking: () async => log.add('att'),
      startSdk: () async => log.add('sdk'),
      promptDelay: Duration.zero,
    );
    expect(log, ['active', 'sdk']);
  });

  test('a release build uses the real rewarded units', () {
    expect(
      iosRewardedUnit(
        debug: false,
        kind: RewardedAdKind.xu,
        xu: 'xu-unit',
        phaLe: 'pl-unit',
      ),
      'xu-unit',
    );
    expect(
      iosRewardedUnit(
        debug: false,
        kind: RewardedAdKind.phaLe,
        xu: 'xu-unit',
        phaLe: 'pl-unit',
      ),
      'pl-unit',
    );
    expect(
      androidRewardedUnit(
        debug: false,
        kind: RewardedAdKind.xu,
        xu: 'android-xu',
        phaLe: 'android-pl',
      ),
      'android-xu',
    );
    expect(
      androidRewardedUnit(
        debug: false,
        kind: RewardedAdKind.phaLe,
        xu: 'android-xu',
        phaLe: 'android-pl',
      ),
      'android-pl',
    );
  });

  test('a debug build uses the sample rewarded unit', () {
    expect(
      iosRewardedUnit(
        debug: true,
        kind: RewardedAdKind.xu,
        xu: 'xu-unit',
        phaLe: 'pl-unit',
      ),
      iosRewardedTestUnit,
    );
    expect(
      androidRewardedUnit(
        debug: true,
        kind: RewardedAdKind.xu,
        xu: 'android-xu',
        phaLe: 'android-pl',
      ),
      androidRewardedTestUnit,
    );
    expect(
      androidRewardedUnit(
        debug: true,
        kind: RewardedAdKind.phaLe,
        xu: 'android-xu',
        phaLe: 'android-pl',
      ),
      androidRewardedTestUnit,
    );
  });

  test('stub RewardedAds never blocks or reports ready on non-mobile', () async {
    await stub.rewardedAds.start();
    stub.rewardedAds.ensurePreloaded();
    expect(stub.rewardedAds.isReady(RewardedAdKind.xu), isFalse);
    expect(stub.rewardedAds.isReady(RewardedAdKind.phaLe), isFalse);
    expect(
      await stub.rewardedAds.show(RewardedAdKind.xu),
      RewardedAdResult.unavailable,
    );
    expect(
      await stub.rewardedAds.showBestAvailable(),
      RewardedAdResult.unavailable,
    );
    expect(
      await stub.rewardedAds.showMandatoryAd(),
      RewardedAdResult.unavailable,
    );
  });

  test('RewardedAds base contract delegates showBestAvailable and showMandatoryAd', () async {
    final ads = _DefaultContractAds();
    expect(ads.isReady(RewardedAdKind.xu), isFalse);
    ads.ensurePreloaded();
    expect(await ads.showBestAvailable(), RewardedAdResult.earned);
    expect(
      await ads.showBestAvailable(preferred: RewardedAdKind.phaLe),
      RewardedAdResult.earned,
    );
    expect(await ads.showMandatoryAd(), RewardedAdResult.earned);
    expect(ads.shown, [
      RewardedAdKind.xu,
      RewardedAdKind.phaLe,
      RewardedAdKind.xu,
    ]);
  });
}
