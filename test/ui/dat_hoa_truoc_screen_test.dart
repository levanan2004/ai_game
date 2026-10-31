import 'package:ai_game/logic/shop_session.dart';
import 'package:ai_game/ui/dat_hoa_truoc_screen.dart';
import 'package:ai_game/ui/main_shop_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import '../logic/dat_hoa_truoc_test.dart' show orderJson, viewJson;

Future<void> _pump(WidgetTester tester, ShopSession s) async {
  await tester.binding.setSurfaceSize(const Size(360, 640));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: DhtScreen(session: s)),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets(
    "Đơn hẹn giao: header count, waiting card, footer, Nhất's words",
    (tester) async {
      final s = newSession();
      final day = s.state.day;
      s.dht.debugShow(
        viewJson(
          day: day,
          slotsLeft: 2,
          offers: [
            {
              'offerId': '${day}_1',
              'seed': 99,
              'stems': 9,
              'premiumWrap': false,
              'dueDay': day + 2,
              'window': 'toi',
            },
          ],
          orders: [
            orderJson(1, dueDay: day + 1),
            {
              ...orderJson(2, dueDay: day - 1),
              'status': 'delivered',
              'paid': 112000,
            },
          ],
        ),
      );
      await _pump(tester, s);
      expect(find.text('Đơn hẹn giao'), findsOneWidget);
      expect(find.text('1/5'), findsOneWidget);
      expect(find.text('Chờ chuẩn bị'), findsOneWidget);
      expect(find.text('Đã cọc 30.000 xu'), findsOneWidget);
      expect(find.text('Nhận đơn mới'), findsOneWidget);
      // not the delivery day: Chuẩn bị disabled
      final btn = tester.widget<FilledButton>(
        find.byKey(const Key('dht-act-1')),
      );
      expect(btn.onPressed, isNull);

      await tester.tap(find.byKey(const Key('dht-new')));
      await tester.pumpAndSettle();
      expect(find.text('Nhận đơn này?'), findsOneWidget);
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dht-card-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dht-cancel-1')));
      await tester.pumpAndSettle();
      expect(find.text('Hủy đơn hẹn?'), findsOneWidget);
      expect(find.textContaining('Tuần này còn 3 lần hủy.'), findsOneWidget);
      await tester.tap(find.text('Giữ đơn'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dht-tab-1')));
      await tester.pump();
      expect(find.text('Đã giao'), findsWidgets);
      expect(find.text('+112.000 xu'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('empty and missed states', (tester) async {
    final s = newSession();
    final day = s.state.day;
    s.dht.debugShow(viewJson(day: day));
    await _pump(tester, s);
    expect(
      find.text('Chưa có ai đặt hoa trước. Khách sẽ ghé hẹn sớm thôi!'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('dht-new')), findsNothing);
    s.dht.debugShow(
      viewJson(
        day: day,
        orders: [
          {...orderJson(3, dueDay: day - 1), 'status': 'missed'},
        ],
      ),
    );
    await tester.tap(find.byKey(const Key('dht-tab-1')));
    await tester.pump();
    expect(find.text('Hết hạn'), findsOneWidget);
    expect(find.text('Xóa'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('entry button beside Season Pass slot, hidden until loaded', (
    tester,
  ) async {
    final s = newSession();
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Widget app() => MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: s,
          builder: (_, _) => MainShopOverlay(session: s),
        ),
      ),
    );
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.byKey(const Key('dht-button')), findsNothing);
    s.dht.debugShow(viewJson(day: s.state.day));
    await tester.pump();
    final b = find.byKey(const Key('dht-button'));
    expect(b, findsOneWidget);
    expect(tester.getSize(b), const Size(48, 48));
    expect(find.text('Đơn hẹn'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
