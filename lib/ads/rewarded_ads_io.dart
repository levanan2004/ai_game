import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../logic/platform_flags.dart';
import '../logic/play_analytics.dart';
import '../logic/rewarded_ad.dart';
import 'ad_consent.dart';
import 'ad_launch.dart';
import 'rewarded_ad_client.dart';

/// Ad unit ids from the AdMob console. The app ids live in the native
/// manifests (`AndroidManifest.xml`, `Info.plist`).
const androidRewardedXu = 'ca-app-pub-8348518164038508/8552842586';
const androidRewardedPhaLe = 'ca-app-pub-8348518164038508/6731574582';
const iosRewardedXu = 'ca-app-pub-8348518164038508/1767022514';
const iosRewardedPhaLe = 'ca-app-pub-8348518164038508/9071717332';

const _androidInterstitialId = String.fromEnvironment(
  'ADMOB_ANDROID_INTERSTITIAL_ID',
);
const _iosInterstitialId = String.fromEnvironment(
  'ADMOB_IOS_INTERSTITIAL_ID',
);

String rewardedAdUnit(RewardedAdKind kind) {
  if (isIosApp) {
    return iosRewardedUnit(
      debug: kDebugMode,
      kind: kind,
      xu: iosRewardedXu,
      phaLe: iosRewardedPhaLe,
    );
  }
  return androidRewardedUnit(
    debug: kDebugMode,
    kind: kind,
    xu: androidRewardedXu,
    phaLe: androidRewardedPhaLe,
  );
}

String _mandatoryInterstitialUnit() =>
    isIosApp ? _iosInterstitialId : _androidInterstitialId;

class _MobileRewardedAds implements RewardedAds {
  static const _retryDelaysSeconds = [4, 8, 16, 32, 60];
  static const _adTtl = Duration(minutes: 50);

  final _ready = <RewardedAdKind, RewardedAd>{};
  final _loadedAt = <RewardedAdKind, DateTime>{};
  final _loading = <RewardedAdKind>{};
  final _loaded = <RewardedAdKind, Completer<void>>{};
  final _retryAttempt = <RewardedAdKind, int>{};
  final _retryTimers = <RewardedAdKind, Timer>{};
  var _started = false;
  Future<void>? _starting;

  bool get _inWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  Future<void> start() async {
    if (_started || kIsWeb || !rewardedAdsOffered || _inWidgetTest) return;
    final pending = _starting;
    if (pending != null) {
      await pending;
      return;
    }
    final done = Completer<void>();
    _starting = done.future;
    try {
      await waitForAdConsent();
      if (!_started) {
        _started = true;
        try {
          await MobileAds.instance.initialize();
        } catch (_) {
          _started = false;
          _starting = null;
        }
      }
    } finally {
      if (!done.isCompleted) done.complete();
    }
  }

  bool _isStale(RewardedAdKind kind) {
    final loadedAt = _loadedAt[kind];
    if (loadedAt == null) return false;
    return DateTime.now().difference(loadedAt) > _adTtl;
  }

  void _evictIfStale(RewardedAdKind kind, {bool reload = false}) {
    if (!_ready.containsKey(kind) || !_isStale(kind)) return;
    _ready.remove(kind)?.dispose();
    _loadedAt.remove(kind);
    if (reload && _started) {
      _load(kind);
    }
  }

  @override
  bool isReady(RewardedAdKind kind) {
    _evictIfStale(kind, reload: true);
    return _ready.containsKey(kind);
  }

  @override
  void ensurePreloaded() {
    if (!_started || kIsWeb || !rewardedAdsOffered) return;
    for (final kind in RewardedAdKind.values) {
      _evictIfStale(kind);
      _retryAttempt[kind] = 0;
      if (!_ready.containsKey(kind) && !_loading.contains(kind)) {
        _load(kind);
      }
    }
  }

  void _scheduleRetry(RewardedAdKind kind) {
    if (!_started || kIsWeb || !rewardedAdsOffered) return;
    if (_ready.containsKey(kind) || _loading.contains(kind)) return;
    final attempt = _retryAttempt[kind] ?? 0;
    if (attempt >= _retryDelaysSeconds.length) return;
    final delaySeconds = _retryDelaysSeconds[attempt];
    _retryAttempt[kind] = attempt + 1;
    _retryTimers.remove(kind)?.cancel();
    _retryTimers[kind] = Timer(Duration(seconds: delaySeconds), () {
      _retryTimers.remove(kind);
      _load(kind);
    });
  }

  @override
  Future<void> prepare(RewardedAdKind kind) async {
    await start();
    if (!_started) return;
    _evictIfStale(kind);
    _load(kind);
  }

  void _load(RewardedAdKind kind) {
    _retryTimers.remove(kind)?.cancel();
    if (_loading.contains(kind) || _ready.containsKey(kind)) return;
    if (!_started || kIsWeb || !rewardedAdsOffered) return;
    _loading.add(kind);
    final done = Completer<void>();
    _loaded[kind] = done;
    RewardedAd.load(
      adUnitId: rewardedAdUnit(kind),
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          if (_loaded[kind] == done) {
            _loading.remove(kind);
          }
          _retryTimers.remove(kind)?.cancel();
          _retryAttempt[kind] = 0;
          _ready[kind]?.dispose();
          _ready[kind] = ad;
          _loadedAt[kind] = DateTime.now();
          PlayAnalytics.rewardedLoad(kind.name, ok: true);
          if (!done.isCompleted) done.complete();
        },
        onAdFailedToLoad: (_) {
          if (_loaded[kind] == done) {
            _loading.remove(kind);
            _scheduleRetry(kind);
          }
          PlayAnalytics.rewardedLoad(kind.name, ok: false);
          if (!done.isCompleted) done.complete();
        },
      ),
    );
  }

  /// Uses a loaded ad, or waits for the request already in flight.
  Future<RewardedAd?> _take(RewardedAdKind kind) async {
    _evictIfStale(kind);
    final cached = _ready.remove(kind);
    if (cached != null) {
      _loadedAt.remove(kind);
      return cached;
    }
    if (!_loading.contains(kind)) _load(kind);
    final done = _loaded[kind];
    if (done != null) {
      var timedOut = false;
      await done.future.timeout(
        const Duration(seconds: 12),
        onTimeout: () {
          timedOut = true;
        },
      );
      if (timedOut) {
        _loading.remove(kind);
      }
    }
    final ad = _ready.remove(kind);
    if (ad != null) _loadedAt.remove(kind);
    return ad;
  }

  @override
  Future<RewardedAdResult> show(RewardedAdKind kind) async {
    if (!_started) await start();
    if (!_started) return RewardedAdResult.unavailable;
    final ad = await _take(kind);
    if (ad == null) return RewardedAdResult.unavailable;
    final done = Completer<RewardedAdResult>();
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) {
        PlayAnalytics.rewardedShow(kind.name);
      },
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _retryAttempt[kind] = 0;
        _load(kind);
        if (!done.isCompleted) {
          done.complete(
            earned ? RewardedAdResult.earned : RewardedAdResult.dismissed,
          );
        }
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _retryAttempt[kind] = 0;
        _load(kind);
        if (!done.isCompleted) done.complete(RewardedAdResult.unavailable);
      },
    );
    ad.show(
      onUserEarnedReward: (_, _) {
        earned = true;
      },
    );
    return done.future;
  }

  @override
  Future<RewardedAdResult> showBestAvailable({
    RewardedAdKind preferred = RewardedAdKind.xu,
  }) async {
    if (!_started) await start();
    if (!_started) return RewardedAdResult.unavailable;
    if (isReady(preferred)) {
      return show(preferred);
    }
    for (final kind in RewardedAdKind.values) {
      if (kind != preferred && isReady(kind)) {
        return show(kind);
      }
    }
    return show(preferred);
  }

  @override
  Future<RewardedAdResult> showMandatoryAd() async {
    final interstitialUnit = _mandatoryInterstitialUnit();
    if (interstitialUnit.isEmpty) {
      return showBestAvailable(preferred: RewardedAdKind.xu);
    }
    if (!_started) await start();
    if (!_started) return RewardedAdResult.unavailable;
    final ad = await _loadInterstitial(interstitialUnit);
    if (ad == null) {
      return showBestAvailable(preferred: RewardedAdKind.xu);
    }
    final done = Completer<RewardedAdResult?>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) {
        PlayAnalytics.rewardedShow('mandatory_interstitial');
      },
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        ensurePreloaded();
        if (!done.isCompleted) done.complete(RewardedAdResult.earned);
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        ensurePreloaded();
        if (!done.isCompleted) done.complete(null);
      },
    );
    ad.show();
    final result = await done.future;
    if (result != null) return result;
    return showBestAvailable(preferred: RewardedAdKind.xu);
  }

  Future<InterstitialAd?> _loadInterstitial(String adUnitId) async {
    final done = Completer<InterstitialAd?>();
    InterstitialAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          if (!done.isCompleted) {
            done.complete(ad);
          } else {
            ad.dispose();
          }
        },
        onAdFailedToLoad: (_) {
          if (!done.isCompleted) done.complete(null);
        },
      ),
    );
    return done.future.timeout(
      const Duration(seconds: 12),
      onTimeout: () => null,
    );
  }
}

final RewardedAds rewardedAds = _MobileRewardedAds();
