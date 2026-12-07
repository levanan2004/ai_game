import 'dart:convert';

import 'package:ai_game/logic/goals.dart';
import 'package:ai_game/save/game_state.dart';
import 'package:ai_game/save/progress_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('encode and decode round-trip', () {
    final s = newSession();
    s.addBundle('rose');
    s.buyAndGoToShop();
    final encoded = s.state.encode();
    final back = GameState.decode(encoded)!;
    expect(back.encode(), encoded);
    expect(back.phase, DayPhase.preparing);
    expect(back.stock.single.flowerId, 'rose');
  });

  test('missing, corrupt or old skeleton saves start a new game', () {
    expect(GameState.decode(null), isNull);
    expect(GameState.decode(''), isNull);
    expect(GameState.decode('{'), isNull);
    expect(GameState.decode('[]'), isNull);
    // The PR #1 placeholder format.
    expect(GameState.decode('{"money":0,"day":0,"tapCount":3}'), isNull);
  });

  test('a beta save does not load', () {
    final beta = newSession().state.toJson();
    beta['version'] = 3;
    expect(preLaunchProgress(3), isTrue);
    expect(preLaunchProgress(GameState.schemaVersion), isFalse);
    expect(GameState.decode(jsonEncode(beta)), isNull);
  });

  test('persistent store round-trips through shared preferences', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await ProgressStore.persistent();
    expect(await store.load(), isNull);
    final s = newSession();
    await store.save(s.state);
    final back = await (await ProgressStore.persistent()).load();
    expect(back!.money, s.state.money);
  });

  test('GameState omits default lastMandatoryAdDay and round-trips positive values', () {
    final s = newSession();
    expect(s.state.lastMandatoryAdDay, 0);
    final defaultJson = s.state.toJson();
    expect(defaultJson.containsKey('lastMandatoryAdDay'), isFalse);

    final decodedLegacy = GameState.decode(jsonEncode(defaultJson))!;
    expect(decodedLegacy.lastMandatoryAdDay, 0);

    s.state.lastMandatoryAdDay = 5;
    final withAdDay = s.state.toJson();
    expect(withAdDay['lastMandatoryAdDay'], 5);
    final back = GameState.decode(s.state.encode())!;
    expect(back.lastMandatoryAdDay, 5);
  });

  test('DayMetrics omits default adDouble fields and round-trips claimed bonus', () {
    final clean = DayMetrics()
      ..flowerIncome = 500000
      ..marketSpend = 200000;
    final cleanJson = clean.toJson();
    expect(cleanJson.containsKey('adDoubleBonus'), isFalse);
    expect(cleanJson.containsKey('adDoubleClaimed'), isFalse);

    final decodedLegacy = DayMetrics.fromJson(
      jsonDecode(jsonEncode(cleanJson)) as Map<String, dynamic>,
    );
    expect(decodedLegacy.adDoubleBonus, 0);
    expect(decodedLegacy.adDoubleClaimed, isFalse);
    expect(decodedLegacy.netProfitWithBonus, 300000);

    clean
      ..adDoubleBonus = 300000
      ..adDoubleClaimed = true;
    final claimedJson = clean.toJson();
    expect(claimedJson['adDoubleBonus'], 300000);
    expect(claimedJson['adDoubleClaimed'], isTrue);
    final back = DayMetrics.fromJson(
      jsonDecode(jsonEncode(claimedJson)) as Map<String, dynamic>,
    );
    expect(back.adDoubleBonus, 300000);
    expect(back.adDoubleClaimed, isTrue);
    expect(back.profit, 300000);
    expect(back.netProfitWithBonus, 600000);
  });
}
