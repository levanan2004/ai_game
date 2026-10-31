import 'package:ai_game/ui/main_shop_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import '../logic/weather_test.dart';

void main() {
  testWidgets('weather pill: 8 dp from the scene image top and left; '
      'right of Sổ tay when it shows (Phú, final)', (tester) async {
    final s = newSession(data: weatherData(), saveSeed: 77);
    var day = 1;
    while (s.weatherOn(day) == null || s.weatherOn(day)!.isNormal) {
      day++;
      expect(day, lessThan(400), reason: 'no weather day in the rules');
    }
    s.state.day = day;
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: s,
            builder: (_, _) => MainShopOverlay(session: s),
          ),
        ),
      ),
    );
    await tester.pump();
    final pill = find.byKey(const Key('weather-pill'));
    expect(pill, findsOneWidget);
    expect(tester.getTopLeft(pill), const Offset(8, 56 + 8.0));
    // Sổ tay unlocked: same row, 8 dp right of its 44 dp button.
    s.state.lifetimeGreat = 9999;
    while (!s.notebookUnlocked ||
        s.weatherOn(day) == null ||
        s.weatherOn(day)!.isNormal) {
      day++;
      s.state.day = day;
      expect(day, lessThan(800), reason: 'no unlocked weather day');
    }
    s.notifyListeners();
    await tester.pump();
    expect(
      tester.getTopLeft(find.byKey(const Key('weather-pill'))),
      Offset(8 + 44 + 8.0, notebookButtonTop(s) + (44 - 24) / 2),
    );
    await tester.pumpWidget(const SizedBox());
  });
}
