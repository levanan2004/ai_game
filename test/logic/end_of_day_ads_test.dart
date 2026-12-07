import 'dart:async';
import 'dart:math';

import 'package:ai_game/ads/rewarded_ad_client.dart';
import 'package:ai_game/logic/goals.dart';
import 'package:ai_game/logic/platform_flags.dart';
import 'package:ai_game/logic/rewarded_ad.dart';
import 'package:ai_game/logic/shop_session.dart';
import 'package:ai_game/save/game_state.dart';
import 'package:ai_game/save/progress_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

class _FakeRewardedAds extends RewardedAds {
  _FakeRewardedAds({
    this.nextBestResult = RewardedAdResult.earned,
    this.nextMandatoryResult = RewardedAdResult.earned,
  });

  RewardedAdResult nextBestResult;
  RewardedAdResult nextMandatoryResult;
  bool xuReady = true;
  bool phaLeReady = false;
  Completer<RewardedAdResult>? pendingCompleter;

  int showCalls = 0;
  int showBestCalls = 0;
  int showMandatoryCalls = 0;
  final List<RewardedAdKind> preferredHistory = [];

  @override
  Future<void> start() async {}

  @override
  bool isReady(RewardedAdKind kind) => switch (kind) {
    RewardedAdKind.xu => xuReady,
    RewardedAdKind.phaLe => phaLeReady,
  };

  @override
  Future<RewardedAdResult> show(RewardedAdKind kind) async {
    showCalls++;
    if (pendingCompleter != null) return pendingCompleter!.future;
    return nextBestResult;
  }

  @override
  Future<RewardedAdResult> showBestAvailable({
    RewardedAdKind preferred = RewardedAdKind.xu,
  }) async {
    showBestCalls++;
    preferredHistory.add(preferred);
    if (pendingCompleter != null) return pendingCompleter!.future;
    return nextBestResult;
  }

  @override
  Future<RewardedAdResult> showMandatoryAd() async {
    showMandatoryCalls++;
    if (pendingCompleter != null) return pendingCompleter!.future;
    return nextMandatoryResult;
  }
}

ShopSession _newSessionWithAds({
  required RewardedAds ads,
  Map<String, String>? backing,
  GameState? saved,
}) => ShopSession(
  data: loadTestData(),
  store: ProgressStore.memory(backing ?? {}),
  saved: saved,
  random: Random(1),
  terms: acceptedTermsNow(),
  guestSaves: true,
  retryWait: (_) async {},
  newSaveSeed: () => 4242,
  adsClient: ads,
);

void _openAndCloseWithProfit(
  ShopSession s, {
  int flowerIncome = 800000,
  int marketSpend = 0,
  List<DailyGoal>? goals,
  bool naturalClose = false,
}) {
  if (s.state.phase == DayPhase.market) {
    s.buyAndGoToShop();
  }
  if (s.state.phase == DayPhase.preparing) {
    s.openShop();
  }
  if (goals != null) {
    s.state.goals = goals;
  }
  s.state.metrics.flowerIncome = flowerIncome;
  s.state.metrics.marketSpend = marketSpend;
  s.state.money += flowerIncome - marketSpend;
  s.state.pendingArrivals.clear();
  if (naturalClose) {
    s.state.elapsed = s.e.dayRealSeconds + 1;
    s.tick(0.5);
  } else {
    s.closeEarly();
  }
}

void main() {
  tearDown(() {
    androidAppOverride = null;
    iosAppOverride = null;
    distributionOverride = null;
  });

  group('endOfDayDoubleBonus', () {
    test('returns profit when profit > 0', () {
      final m = DayMetrics()
        ..flowerIncome = 600000
        ..tipIncome = 100000
        ..goalRewards = 40000
        ..marketSpend = 200000
        ..fixedCosts = 50000;
      expect(m.profit, 490000);
      expect(endOfDayDoubleBonus(m), 490000);
    });

    test('returns bonus pool when profit <= 0 and bonus pool > 0', () {
      final m = DayMetrics()
        ..flowerIncome = 100000
        ..goalRewards = 30000
        ..petBonus = 15000
        ..potBonus = 5000
        ..marketSpend = 400000;
      expect(m.profit, -250000);
      expect(endOfDayDoubleBonus(m), 50000);
    });

    test('returns 0 when profit <= 0 and bonus pool == 0', () {
      final m = DayMetrics()
        ..flowerIncome = 50000
        ..marketSpend = 200000;
      expect(m.profit, -150000);
      expect(endOfDayDoubleBonus(m), 0);

      final zero = DayMetrics();
      expect(endOfDayDoubleBonus(zero), 0);
    });
  });

  group('R1 end-of-day x2 rewarded ad', () {
    test('Android positive profit opens prompt, earned doubles profit, idempotent', () async {
      androidAppOverride = true;
      iosAppOverride = false;
      final ads = _FakeRewardedAds(nextBestResult: RewardedAdResult.earned);
      final s = _newSessionWithAds(ads: ads);

      _openAndCloseWithProfit(s, flowerIncome: 800000, naturalClose: true);
      expect(s.state.phase, DayPhase.summary);
      expect(s.canOfferSummaryX2, isTrue);
      expect(s.summaryX2PromptOpen, isTrue);

      final baseProfit = s.state.metrics.profit;
      expect(baseProfit, greaterThan(0));
      expect(s.summaryX2Amount, baseProfit);
      final moneyBefore = s.state.money;
      final phaLeBefore = s.state.phaLe;

      final res = await s.acceptSummaryX2Ad();
      expect(res, RewardedAdResult.earned);
      expect(ads.showBestCalls, 1);
      expect(ads.preferredHistory, [RewardedAdKind.xu]);
      expect(s.state.money, moneyBefore + baseProfit);
      expect(s.state.phaLe, phaLeBefore);
      expect(s.state.metrics.adDoubleBonus, baseProfit);
      expect(s.state.metrics.adDoubleClaimed, isTrue);
      expect(s.state.metrics.netProfitWithBonus, baseProfit * 2);
      expect(s.summaryX2PromptOpen, isFalse);
      expect(s.canOfferSummaryX2, isFalse);

      // Duplicate claim is refused without calling ads or crediting again.
      final dup = await s.acceptSummaryX2Ad();
      expect(dup, RewardedAdResult.unavailable);
      expect(ads.showBestCalls, 1);
      expect(s.state.money, moneyBefore + baseProfit);
    });

    test('iOS bonus-only day (profit <= 0, bonus > 0) doubles only bonus pool', () async {
      androidAppOverride = false;
      iosAppOverride = true;
      final ads = _FakeRewardedAds(nextBestResult: RewardedAdResult.earned);
      final s = _newSessionWithAds(ads: ads);

      _openAndCloseWithProfit(
        s,
        flowerIncome: 50000,
        marketSpend: 500000,
        goals: const [
          DailyGoal(
            templateId: 'g1',
            title: 'Test goal',
            metric: 'bouquetsSold',
            compare: '>=',
            target: 0,
            reward: 60000,
          ),
        ],
      );
      expect(s.state.metrics.profit, lessThanOrEqualTo(0));
      expect(s.state.metrics.goalRewards, 60000);
      expect(s.summaryX2Amount, 60000);
      expect(s.summaryX2PromptOpen, isTrue);

      final moneyBefore = s.state.money;
      expect(await s.acceptSummaryX2Ad(), RewardedAdResult.earned);
      expect(s.state.money, moneyBefore + 60000);
      expect(s.state.metrics.adDoubleBonus, 60000);
    });

    test('zero/negative day without bonus never opens R1 prompt', () {
      androidAppOverride = true;
      final ads = _FakeRewardedAds();
      final s = _newSessionWithAds(ads: ads);

      _openAndCloseWithProfit(
        s,
        flowerIncome: 0,
        marketSpend: 300000,
        goals: const [],
      );
      expect(s.state.metrics.profit, lessThanOrEqualTo(0));
      expect(s.summaryX2Amount, 0);
      expect(s.canOfferSummaryX2, isFalse);
      expect(s.summaryX2PromptOpen, isFalse);
    });

    test('decline, dismissed, and unavailable keep money unchanged and never block next day', () async {
      androidAppOverride = true;
      final ads = _FakeRewardedAds(nextBestResult: RewardedAdResult.dismissed);
      final s = _newSessionWithAds(ads: ads);

      _openAndCloseWithProfit(s, flowerIncome: 700000);
      final moneyBefore = s.state.money;

      // Dismissed mid-ad keeps prompt open with notice and no reward.
      expect(await s.acceptSummaryX2Ad(), RewardedAdResult.dismissed);
      expect(s.state.money, moneyBefore);
      expect(s.state.metrics.adDoubleClaimed, isFalse);
      expect(s.summaryX2PromptOpen, isTrue);
      expect(s.summaryX2Notice, isNotNull);

      // Unavailable keeps prompt open with notice and no reward.
      ads.nextBestResult = RewardedAdResult.unavailable;
      expect(await s.acceptSummaryX2Ad(), RewardedAdResult.unavailable);
      expect(s.state.money, moneyBefore);
      expect(s.state.metrics.adDoubleClaimed, isFalse);
      expect(s.summaryX2PromptOpen, isTrue);
      expect(s.summaryX2Notice, isNotNull);

      // Decline closes prompt, preserves eligibility on summary, does not block next day.
      s.declineSummaryX2Ad();
      expect(s.summaryX2PromptOpen, isFalse);
      expect(s.summaryX2Notice, isNull);
      expect(s.canOfferSummaryX2, isTrue);
      expect(s.state.money, moneyBefore);

      // Re-open works before leaving summary.
      s.openSummaryX2Prompt();
      expect(s.summaryX2PromptOpen, isTrue);
      s.declineSummaryX2Ad();

      s.startNextDay();
      expect(s.state.day, 2);
      expect(s.state.phase, DayPhase.market);
      expect(s.summaryX2PromptOpen, isFalse);
    });

    test('R1 x2 claim does not commit mid-day checkpoint before startNextDay', () async {
      androidAppOverride = true;
      final backing = <String, String>{};
      final ads = _FakeRewardedAds(nextBestResult: RewardedAdResult.earned);
      final s = _newSessionWithAds(ads: ads, backing: backing);
      final morningMoney = s.state.money;

      _openAndCloseWithProfit(s, flowerIncome: 800000);
      expect(await s.acceptSummaryX2Ad(), RewardedAdResult.earned);
      expect(s.state.money, greaterThan(morningMoney));

      // Reloading via backToTitle restores the morning checkpoint.
      s.backToTitle();
      expect(s.state.day, 1);
      expect(s.state.phase, DayPhase.market);
      expect(s.state.money, morningMoney);
    });

    test('Web suppresses R1 completely', () {
      final ads = _FakeRewardedAds();

      androidAppOverride = false;
      iosAppOverride = false;
      final webSession = _newSessionWithAds(ads: ads);
      _openAndCloseWithProfit(webSession, flowerIncome: 800000);
      expect(webSession.canOfferSummaryX2, isFalse);
      expect(webSession.summaryX2PromptOpen, isFalse);
    });
  });

  group('R2 mandatory 5-day ad gate', () {
    test('days 1..4 and day 6 advance without mandatory ad gate', () {
      androidAppOverride = true;
      final ads = _FakeRewardedAds();
      final s = _newSessionWithAds(ads: ads);

      for (final day in [1, 2, 3, 4]) {
        expect(s.state.day, day);
        _openAndCloseWithProfit(s, flowerIncome: 400000, naturalClose: true);
        expect(s.needsMandatory5DayAd, isFalse);
        s.startNextDay();
        expect(s.mandatoryAdPromptOpen, isFalse);
        expect(s.state.day, day + 1);
      }

      // Skip past day 5 as satisfied and verify day 6 advances freely.
      s.state.lastMandatoryAdDay = 5;
      s.state.day = 6;
      _openAndCloseWithProfit(s, flowerIncome: 400000);
      expect(s.needsMandatory5DayAd, isFalse);
      s.startNextDay();
      expect(s.mandatoryAdPromptOpen, isFalse);
      expect(s.state.day, 7);
    });

    test('day 5 and day 10 on mobile gate progression until earned', () async {
      androidAppOverride = true;
      final ads = _FakeRewardedAds(nextMandatoryResult: RewardedAdResult.earned);
      final s = _newSessionWithAds(ads: ads);
      s.state.day = 5;

      _openAndCloseWithProfit(s, flowerIncome: 600000);
      expect(s.needsMandatory5DayAd, isTrue);

      s.startNextDay();
      expect(s.state.day, 5);
      expect(s.state.phase, DayPhase.summary);
      expect(s.mandatoryAdPromptOpen, isTrue);
      expect(s.mandatoryAdFallbackReady, isFalse);

      await s.watchMandatoryAd();
      expect(ads.showMandatoryCalls, 1);
      expect(s.state.lastMandatoryAdDay, 5);
      expect(s.mandatoryAdPromptOpen, isFalse);
      expect(s.state.day, 6);
      expect(s.state.phase, DayPhase.market);

      // Day 10 on iOS also triggers gate.
      androidAppOverride = false;
      iosAppOverride = true;
      s.state.day = 10;
      _openAndCloseWithProfit(s, flowerIncome: 600000);
      expect(s.needsMandatory5DayAd, isTrue);
      s.startNextDay();
      expect(s.state.day, 10);
      expect(s.mandatoryAdPromptOpen, isTrue);
      await s.watchMandatoryAd();
      expect(s.state.lastMandatoryAdDay, 10);
      expect(s.state.day, 11);
    });

    test('dismissed keeps Day 5 gated with reminder; unavailable enables safe fallback', () async {
      androidAppOverride = true;
      final ads = _FakeRewardedAds(
        nextMandatoryResult: RewardedAdResult.dismissed,
      );
      final s = _newSessionWithAds(ads: ads);
      s.state.day = 5;
      _openAndCloseWithProfit(s, flowerIncome: 600000);

      s.startNextDay();
      expect(s.mandatoryAdPromptOpen, isTrue);

      // Dismissed: stay on Day 5, show reminder, fallback NOT enabled yet.
      await s.watchMandatoryAd();
      expect(s.state.day, 5);
      expect(s.mandatoryAdPromptOpen, isTrue);
      expect(s.mandatoryAdFallbackReady, isFalse);
      expect(s.mandatoryAdNotice, isNotNull);

      // Calling continuePastUnavailableMandatoryAd prematurely does nothing.
      s.continuePastUnavailableMandatoryAd();
      expect(s.state.day, 5);

      // Unavailable: enable fallback so player is never soft-locked.
      ads.nextMandatoryResult = RewardedAdResult.unavailable;
      await s.watchMandatoryAd();
      expect(s.state.day, 5);
      expect(s.mandatoryAdPromptOpen, isTrue);
      expect(s.mandatoryAdFallbackReady, isTrue);
      expect(s.mandatoryAdNotice, isNotNull);

      s.continuePastUnavailableMandatoryAd();
      expect(s.state.lastMandatoryAdDay, 5);
      expect(s.mandatoryAdPromptOpen, isFalse);
      expect(s.mandatoryAdFallbackReady, isFalse);
      expect(s.state.day, 6);
      expect(s.state.phase, DayPhase.market);
    });

    test('Web bypasses Day 5 mandatory ad gate cleanly', () {
      final ads = _FakeRewardedAds();

      androidAppOverride = false;
      iosAppOverride = false;
      final web = _newSessionWithAds(ads: ads);
      web.state.day = 5;
      _openAndCloseWithProfit(web, flowerIncome: 600000);
      expect(web.needsMandatory5DayAd, isFalse);
      web.startNextDay();
      expect(web.mandatoryAdPromptOpen, isFalse);
      expect(web.state.day, 6);
    });
  });

  group('R3 clock freeze and platform guards', () {
    test('mid-day tick freezes elapsed and customer patience while isAdActive', () {
      androidAppOverride = true;
      final ads = _FakeRewardedAds();
      final s = _newSessionWithAds(ads: ads);
      stockAndOpen(s);
      final c = waitForCustomer(s);
      final elapsedBefore = s.state.elapsed;
      final patienceBefore = c.patienceLeft;

      s.openRewardedAd(RewardedAdKind.xu, place: 'topbar');
      expect(s.isAdActive, isTrue);

      s.tick(2.0);
      expect(s.state.elapsed, elapsedBefore);
      expect(c.patienceLeft, patienceBefore);

      s.closeRewardedAd();
      expect(s.isAdActive, isFalse);

      s.tick(1.0);
      expect(s.state.elapsed, closeTo(elapsedBefore + 1.0, 1e-6));
      expect(c.patienceLeft, lessThan(patienceBefore));
    });

    test('isAdActive reflects summaryX2InFlight and mandatoryAdInFlight', () async {
      androidAppOverride = true;
      final ads = _FakeRewardedAds();
      final s = _newSessionWithAds(ads: ads);
      _openAndCloseWithProfit(s, flowerIncome: 800000);

      final c1 = Completer<RewardedAdResult>();
      ads.pendingCompleter = c1;
      final f1 = s.acceptSummaryX2Ad();
      expect(s.summaryX2InFlight, isTrue);
      expect(s.isAdActive, isTrue);
      c1.complete(RewardedAdResult.dismissed);
      await f1;
      expect(s.summaryX2InFlight, isFalse);
      expect(s.isAdActive, isFalse);

      s.state.day = 5;
      s.startNextDay();
      expect(s.mandatoryAdPromptOpen, isTrue);
      final c2 = Completer<RewardedAdResult>();
      ads.pendingCompleter = c2;
      final f2 = s.watchMandatoryAd();
      expect(s.mandatoryAdInFlight, isTrue);
      expect(s.isAdActive, isTrue);
      c2.complete(RewardedAdResult.earned);
      await f2;
      expect(s.mandatoryAdInFlight, isFalse);
      expect(s.isAdActive, isFalse);
    });

    test('openRewardedAd is ignored on Web', () {
      final ads = _FakeRewardedAds();

      androidAppOverride = false;
      iosAppOverride = false;
      final web = _newSessionWithAds(ads: ads);
      web.openRewardedAd(RewardedAdKind.xu, place: 'market_credit');
      expect(web.rewardedAd, isNull);
      expect(web.isAdActive, isFalse);
    });
  });

  group('Async lifecycle safety', () {
    test('dispose() while acceptSummaryX2Ad() is in flight does not throw on completion', () async {
      androidAppOverride = true;
      for (final outcome in RewardedAdResult.values) {
        final ads = _FakeRewardedAds();
        final s = _newSessionWithAds(ads: ads);
        _openAndCloseWithProfit(s, flowerIncome: 800000);
        final moneyBefore = s.state.money;

        final c = Completer<RewardedAdResult>();
        ads.pendingCompleter = c;
        final future = s.acceptSummaryX2Ad();
        expect(s.summaryX2InFlight, isTrue);

        s.dispose();
        c.complete(outcome);
        await future;

        expect(s.state.money, moneyBefore);
        expect(s.state.metrics.adDoubleClaimed, isFalse);
      }
    });

    test('dispose() while watchMandatoryAd() is in flight does not throw on completion', () async {
      androidAppOverride = true;
      for (final outcome in RewardedAdResult.values) {
        final ads = _FakeRewardedAds();
        final s = _newSessionWithAds(ads: ads);
        s.state.day = 5;
        _openAndCloseWithProfit(s, flowerIncome: 600000);
        s.startNextDay();
        expect(s.mandatoryAdPromptOpen, isTrue);

        final c = Completer<RewardedAdResult>();
        ads.pendingCompleter = c;
        final future = s.watchMandatoryAd();
        expect(s.mandatoryAdInFlight, isTrue);

        s.dispose();
        c.complete(outcome);
        await future;

        expect(s.state.lastMandatoryAdDay, 0);
        expect(s.state.day, 5);
      }
    });

    test('backToTitle() and startNewGame() while acceptSummaryX2Ad() is in flight do not mutate restored morning', () async {
      androidAppOverride = true;
      for (final outcome in [
        RewardedAdResult.earned,
        RewardedAdResult.dismissed,
      ]) {
        final ads = _FakeRewardedAds();
        final s = _newSessionWithAds(ads: ads);
        final morningMoney = s.state.money;
        _openAndCloseWithProfit(s, flowerIncome: 800000);

        final c = Completer<RewardedAdResult>();
        ads.pendingCompleter = c;
        final future = s.acceptSummaryX2Ad();
        expect(s.summaryX2InFlight, isTrue);

        s.backToTitle();
        expect(s.state.phase, DayPhase.market);
        expect(s.summaryX2PromptOpen, isFalse);
        expect(s.summaryX2InFlight, isFalse);

        c.complete(outcome);
        await future;

        expect(s.state.money, morningMoney);
        expect(s.state.metrics.adDoubleClaimed, isFalse);
        expect(s.summaryX2PromptOpen, isFalse);
        expect(s.summaryX2InFlight, isFalse);
        expect(s.summaryX2Notice, isNull);
      }

      // Also verify startNewGame() isolation.
      final ads = _FakeRewardedAds();
      final s = _newSessionWithAds(ads: ads);
      _openAndCloseWithProfit(s, flowerIncome: 800000);
      final c = Completer<RewardedAdResult>();
      ads.pendingCompleter = c;
      final future = s.acceptSummaryX2Ad();
      s.startNewGame();
      final newGameMoney = s.state.money;
      c.complete(RewardedAdResult.earned);
      await future;
      expect(s.state.day, 1);
      expect(s.state.phase, DayPhase.market);
      expect(s.state.money, newGameMoney);
      expect(s.state.metrics.adDoubleClaimed, isFalse);
      expect(s.summaryX2PromptOpen, isFalse);
    });

    test('backToTitle() and startNewGame() while watchMandatoryAd() is in flight do not mutate restored morning', () async {
      androidAppOverride = true;
      for (final outcome in [
        RewardedAdResult.earned,
        RewardedAdResult.dismissed,
      ]) {
        final ads = _FakeRewardedAds();
        final s = _newSessionWithAds(ads: ads);
        s.state.day = 5;
        _openAndCloseWithProfit(s, flowerIncome: 600000);
        s.startNextDay();
        expect(s.mandatoryAdPromptOpen, isTrue);

        final c = Completer<RewardedAdResult>();
        ads.pendingCompleter = c;
        final future = s.watchMandatoryAd();
        expect(s.mandatoryAdInFlight, isTrue);

        s.backToTitle();
        expect(s.state.phase, DayPhase.market);
        expect(s.mandatoryAdPromptOpen, isFalse);
        expect(s.mandatoryAdInFlight, isFalse);

        c.complete(outcome);
        await future;

        expect(s.state.day, 1);
        expect(s.state.phase, DayPhase.market);
        expect(s.state.lastMandatoryAdDay, 0);
        expect(s.mandatoryAdPromptOpen, isFalse);
        expect(s.mandatoryAdInFlight, isFalse);
        expect(s.mandatoryAdNotice, isNull);
      }

      // Also verify startNewGame() isolation.
      final ads = _FakeRewardedAds();
      final s = _newSessionWithAds(ads: ads);
      s.state.day = 5;
      _openAndCloseWithProfit(s, flowerIncome: 600000);
      s.startNextDay();
      final c = Completer<RewardedAdResult>();
      ads.pendingCompleter = c;
      final future = s.watchMandatoryAd();
      s.startNewGame();
      c.complete(RewardedAdResult.earned);
      await future;
      expect(s.state.day, 1);
      expect(s.state.phase, DayPhase.market);
      expect(s.state.lastMandatoryAdDay, 0);
      expect(s.mandatoryAdPromptOpen, isFalse);
      expect(s.mandatoryAdInFlight, isFalse);
      expect(s.mandatoryAdNotice, isNull);
    });
  });
}
