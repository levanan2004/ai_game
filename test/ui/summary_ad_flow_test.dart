import 'dart:math';

import 'package:ai_game/ads/rewarded_ad_client.dart';
import 'package:ai_game/game/shop_game.dart';
import 'package:ai_game/logic/format.dart';
import 'package:ai_game/logic/platform_flags.dart';
import 'package:ai_game/logic/rewarded_ad.dart';
import 'package:ai_game/logic/shop_session.dart';
import 'package:ai_game/save/game_state.dart';
import 'package:ai_game/save/progress_store.dart';
import 'package:ai_game/ui/game_root.dart';
import 'package:ai_game/ui/summary_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import '../load_fonts.dart';

class _FakeRewardedAds extends RewardedAds {
  _FakeRewardedAds({
    this.nextBest = RewardedAdResult.earned,
    this.nextMandatory = RewardedAdResult.earned,
  });

  RewardedAdResult nextBest;
  RewardedAdResult nextMandatory;

  @override
  Future<void> start() async {}

  @override
  Future<RewardedAdResult> show(RewardedAdKind kind) async => nextBest;

  @override
  Future<RewardedAdResult> showBestAvailable({
    RewardedAdKind preferred = RewardedAdKind.xu,
  }) async => nextBest;

  @override
  Future<RewardedAdResult> showMandatoryAd() async => nextMandatory;
}

ShopSession _sessionWithAds(
  RewardedAds ads, {
  int day = 1,
  bool dryingUnlocked = false,
}) {
  final s = ShopSession(
    data: loadTestData(),
    store: ProgressStore.memory({}),
    random: Random(1),
    terms: acceptedTermsNow(),
    guestSaves: true,
    retryWait: (_) async {},
    newSaveSeed: () => 4242,
    adsClient: ads,
  );
  s.state.day = day;
  s.state.tutorialDone = true;
  s.state.dryingUnlocked = dryingUnlocked;
  s.tutorialStep = 0;
  return s;
}

void _closeDayWithProfit(
  ShopSession s, {
  int flowerIncome = 800000,
  List<StockBatch> stock = const [],
}) {
  if (s.state.phase == DayPhase.market) {
    s.buyAndGoToShop();
  }
  if (s.state.phase == DayPhase.preparing) {
    s.openShop();
  }
  s.state.stock
    ..clear()
    ..addAll(stock);
  s.state.metrics.flowerIncome = flowerIncome;
  s.state.money += flowerIncome;
  s.state.pendingArrivals.clear();
  s.closeEarly();
}

Future<void> _mountSummary(WidgetTester tester, ShopSession s) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: SummaryScreen(session: s)));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUpAll(loadTestFonts);

  tearDown(() {
    androidAppOverride = null;
    iosAppOverride = null;
  });

  testWidgets('R1 accept doubles Profit Card while preserving Thu chi alignment and summary-reward-ad', (
    tester,
  ) async {
    androidAppOverride = true;
    final ads = _FakeRewardedAds(nextBest: RewardedAdResult.earned);
    final s = _sessionWithAds(ads);
    _closeDayWithProfit(s, flowerIncome: 800000);
    final baseProfit = s.state.metrics.profit;
    expect(baseProfit, greaterThan(0));

    await _mountSummary(tester, s);

    expect(find.byKey(const Key('summary-x2-popup')), findsOneWidget);
    expect(find.byKey(const Key('summary-x2-watch')), findsOneWidget);
    expect(find.byKey(const Key('summary-x2-decline')), findsOneWidget);

    await tester.tap(find.byKey(const Key('summary-x2-watch')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(find.byKey(const Key('summary-x2-popup')), findsNothing);
    expect(s.state.metrics.adDoubleClaimed, isTrue);
    expect(s.state.metrics.netProfitWithBonus, baseProfit * 2);
    expect(find.text('Lãi hôm nay (đã x2 QC)'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('summary-profit'))).data,
      formatSignedK(baseProfit * 2),
    );

    // summary-reward-ad keeps full height 22 and Thu chi remains right-aligned.
    final adChip = find.byKey(const Key('summary-reward-ad'));
    expect(adChip, findsOneWidget);
    expect(tester.getSize(adChip).height, 22);

    final thuChiCard = find
        .ancestor(of: find.text('Thu chi'), matching: find.byType(Stack))
        .first;
    final amounts = find.descendant(
      of: thuChiCard,
      matching: find.byWidgetPredicate(
        (w) => w is Text && RegExp(r'^[+\-\u2212]').hasMatch(w.data ?? ''),
      ),
    );
    final rights = {
      for (final e in amounts.evaluate())
        tester.getTopRight(find.byWidget(e.widget)).dx.roundToDouble(),
    };
    expect(rights, hasLength(1), reason: 'right edges: $rights');
    expect(
      find.descendant(
        of: thuChiCard,
        matching: find.text(formatSignedK(baseProfit)),
      ),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('R1 unavailable notice + Đóng dismisses to summary-x2-chip without shrinking summary-reward-ad', (
    tester,
  ) async {
    androidAppOverride = true;
    final ads = _FakeRewardedAds(nextBest: RewardedAdResult.unavailable);
    final s = _sessionWithAds(ads);
    _closeDayWithProfit(s, flowerIncome: 800000);

    await _mountSummary(tester, s);
    expect(find.byKey(const Key('summary-x2-popup')), findsOneWidget);
    expect(find.text('Để sau'), findsOneWidget);

    await tester.tap(find.byKey(const Key('summary-x2-watch')));
    await tester.pump();

    expect(find.byKey(const Key('summary-x2-popup')), findsOneWidget);
    expect(find.text(summaryX2UnavailableNotice), findsOneWidget);
    expect(find.text('Đóng'), findsOneWidget);

    await tester.tap(find.byKey(const Key('summary-x2-decline')));
    await tester.pump();

    expect(find.byKey(const Key('summary-x2-popup')), findsNothing);
    final x2Chip = find.byKey(const Key('summary-x2-chip'));
    expect(x2Chip, findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('summary-reward-ad'))).height,
      22,
    );

    // Tapping summary-x2-chip re-opens the x2 prompt.
    await tester.tap(x2Chip);
    await tester.pump();
    expect(find.byKey(const Key('summary-x2-popup')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DryPickSheet takes priority over SummaryDoubleAdPopup on Day 1', (
    tester,
  ) async {
    androidAppOverride = true;
    final ads = _FakeRewardedAds();
    final s = _sessionWithAds(ads, dryingUnlocked: true);
    _closeDayWithProfit(
      s,
      flowerIncome: 800000,
      stock: [StockBatch(flowerId: 'rose', count: 4, freshnessLeft: 1)],
    );

    await _mountSummary(tester, s);

    expect(find.byKey(const Key('dry-pick-sheet')), findsOneWidget);
    expect(find.byKey(const Key('summary-x2-popup')), findsNothing);

    await tester.tap(find.byKey(const Key('dry-skip')));
    await tester.pump(const Duration(seconds: 1));

    expect(find.byKey(const Key('dry-pick-sheet')), findsNothing);
    expect(find.byKey(const Key('summary-x2-popup')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Day 5 GameRoot flow: StrayCatPopup -> SummaryDoubleAdPopup -> MandatoryAdPopup + fallback', (
    tester,
  ) async {
    androidAppOverride = true;
    final ads = _FakeRewardedAds(
      nextBest: RewardedAdResult.earned,
      nextMandatory: RewardedAdResult.dismissed,
    );
    final s = _sessionWithAds(ads, day: 5, dryingUnlocked: false);
    s.state.gachaIntroShown = true;
    s.state.strayCatSeen = false;
    s.state.hasCat = false;
    final game = ShopGame(s);

    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: GameRoot(session: s, game: game),
      ),
    );
    await tester.pump();

    _closeDayWithProfit(s, flowerIncome: 800000);
    await tester.pump(const Duration(seconds: 1));

    // 1. StrayCatPopup shows first; SummaryDoubleAdPopup is deferred.
    expect(s.strayCatOffer, isTrue);
    expect(find.byKey(const Key('stray-cat-popup')), findsOneWidget);
    expect(find.byKey(const Key('summary-x2-popup')), findsNothing);

    // 2. Resolving StrayCatPopup lets SummaryDoubleAdPopup appear.
    await tester.tap(find.byKey(const Key('stray-adopt')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('stray-cat-popup')), findsNothing);
    expect(find.byKey(const Key('summary-x2-popup')), findsOneWidget);

    // 3. Decline R1 and tap next-day -> MandatoryAdPopup opens with cost copy.
    await tester.tap(find.byKey(const Key('summary-x2-decline')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('next-day')));
    await tester.pump();

    expect(s.state.day, 5);
    expect(find.byKey(const Key('mandatory-ad-popup')), findsOneWidget);
    expect(find.textContaining('chi phí vận hành'), findsOneWidget);
    expect(
      find.byKey(const Key('mandatory-ad-fallback-continue')),
      findsNothing,
    );

    // 4. Dismissed ad keeps Day 5 gated with reminder.
    await tester.tap(find.byKey(const Key('mandatory-ad-watch')));
    await tester.pump();
    expect(s.state.day, 5);
    expect(find.text(mandatoryAdDismissedNotice), findsOneWidget);
    expect(
      find.byKey(const Key('mandatory-ad-fallback-continue')),
      findsNothing,
    );

    // 5. Unavailable ad enables anti-soft-lock continue button -> Day 6.
    ads.nextMandatory = RewardedAdResult.unavailable;
    await tester.tap(find.byKey(const Key('mandatory-ad-watch')));
    await tester.pump();
    expect(s.state.day, 5);
    expect(find.text(mandatoryAdUnavailableNotice), findsOneWidget);
    final fallback = find.byKey(const Key('mandatory-ad-fallback-continue'));
    expect(fallback, findsOneWidget);

    await tester.tap(fallback);
    await tester.pump();
    expect(s.state.day, 6);
    expect(s.screen, Screen.market);
    expect(find.byKey(const Key('mandatory-ad-popup')), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Web hides R1/R2 popups and advances Day 5 directly', (
    tester,
  ) async {
    androidAppOverride = false;
    iosAppOverride = false;
    final ads = _FakeRewardedAds();
    final s = _sessionWithAds(ads, day: 5);
    _closeDayWithProfit(s, flowerIncome: 800000);

    await _mountSummary(tester, s);

    expect(find.byKey(const Key('summary-x2-popup')), findsNothing);
    expect(find.byKey(const Key('summary-x2-chip')), findsNothing);
    expect(find.byKey(const Key('summary-reward-ad')), findsNothing);

    await tester.tap(find.byKey(const Key('next-day')));
    await tester.pump();

    expect(find.byKey(const Key('mandatory-ad-popup')), findsNothing);
    expect(s.state.day, 6);
    expect(s.screen, Screen.market);
    expect(tester.takeException(), isNull);
  });
}
