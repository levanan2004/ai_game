import 'package:ai_game/logic/platform_flags.dart';
import 'package:ai_game/logic/rewarded_ad.dart';
import 'package:ai_game/logic/shop_session.dart';
import 'package:ai_game/ui/market_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import '../load_fonts.dart';

Future<void> _pumpMarket(WidgetTester tester, ShopSession s) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Material(
        child: ListenableBuilder(
          listenable: s,
          builder: (_, _) => MarketScreen(session: s),
        ),
      ),
    ),
  );
  await tester.pump();
}

ShopSession _creditSession() {
  final s = newSession()..state.money = 0;
  s.addBundle('rose');
  return s;
}

void main() {
  setUpAll(loadTestFonts);

  tearDown(() {
    androidAppOverride = null;
    iosAppOverride = null;
  });

  testWidgets('Android shows market-credit-ad inside height-34 banner and opens xu ad', (
    tester,
  ) async {
    androidAppOverride = true;
    iosAppOverride = false;
    final s = _creditSession();
    expect(s.onCredit, isTrue);

    await _pumpMarket(tester, s);

    final banner = find.byKey(const Key('market-banner'));
    final adPill = find.byKey(const Key('market-credit-ad'));
    expect(banner, findsOneWidget);
    expect(adPill, findsOneWidget);

    final bannerBox = find
        .ancestor(of: banner, matching: find.byType(Container))
        .first;
    final boxRect = tester.getRect(bannerBox);
    final pillRect = tester.getRect(adPill);
    final bannerTextRect = tester.getRect(banner);
    expect(boxRect.height, 34);
    expect(pillRect.top, greaterThanOrEqualTo(boxRect.top));
    expect(pillRect.bottom, lessThanOrEqualTo(boxRect.bottom));
    expect(pillRect.left, greaterThanOrEqualTo(bannerTextRect.right));
    expect(tester.takeException(), isNull);

    await tester.tap(adPill);
    await tester.pump();
    expect(s.rewardedAd, RewardedAdKind.xu);
  });

  testWidgets('iOS shows market-credit-ad when buying on credit', (tester) async {
    androidAppOverride = false;
    iosAppOverride = true;
    final s = _creditSession();
    await _pumpMarket(tester, s);

    expect(find.byKey(const Key('market-banner')), findsOneWidget);
    expect(find.byKey(const Key('market-credit-ad')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('market-credit-ad is hidden when not on credit', (tester) async {
    androidAppOverride = true;
    final s = newSession()..state.money = 5000000;
    s.addBundle('rose');
    expect(s.onCredit, isFalse);

    await _pumpMarket(tester, s);

    expect(find.byKey(const Key('market-banner')), findsNothing);
    expect(find.byKey(const Key('market-credit-ad')), findsNothing);
  });

  testWidgets('Web hides market-credit-ad even when buying on credit', (tester) async {
    androidAppOverride = false;
    iosAppOverride = false;
    final s = _creditSession();
    expect(s.onCredit, isTrue);

    await _pumpMarket(tester, s);

    expect(find.byKey(const Key('market-banner')), findsOneWidget);
    expect(find.byKey(const Key('market-credit-ad')), findsNothing);
  });
}
