import 'dart:convert';
import 'dart:io';

import 'package:ai_game/data/dat_hoa_truoc.dart';
import 'package:ai_game/logic/bouquet.dart';
import 'package:ai_game/logic/dat_hoa_truoc.dart';
import 'package:ai_game/logic/delivery.dart';
import 'package:ai_game/logic/shop_session.dart';
import 'package:ai_game/logic/wallet.dart';
import 'package:ai_game/save/game_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

/// Answers like functions/dat_hoa_truoc.js, scripted per call name.
class FakeDhtApi implements WalletApi {
  final calls = <(String, Map<String, Object?>)>[];
  final answers =
      <String, Map<String, Object?> Function(Map<String, Object?>)>{};

  @override
  Future<Map<String, Object?>> call(
    String name,
    Map<String, Object?> data,
  ) async {
    calls.add((name, data));
    final a = answers[name];
    if (a == null) throw const WalletException('server');
    return a(data);
  }
}

Map<String, Object?> viewJson({
  required int day,
  List<Map<String, Object?>> orders = const [],
  List<Map<String, Object?>> offers = const [],
  List<Map<String, Object?>> events = const [],
  int slotsLeft = 0,
  Map<String, Object?> extra = const {},
}) => {
  'day': day,
  'open': true,
  'slotsLeft': slotsLeft,
  'maxActive': 5,
  'canAcceptMore': true,
  'cancelsLeft': 3,
  'offers': offers,
  'orders': orders,
  'events': events,
  'seq': events.isEmpty ? 0 : events.last['seq'],
  ...extra,
};

Map<String, Object?> orderJson(
  int id, {
  required int dueDay,
  String window = 'sang',
  String status = 'waiting',
  int deposit = 30000,
}) => {
  'id': id,
  'seed': 7 + id,
  'stems': 8,
  'dueDay': dueDay,
  'window': window,
  'price': 100000,
  'deposit': deposit,
  'status': status,
  'request': {
    'occasionId': 'birthday',
    'stems': {'rose': 1},
    'paperId': 'kraft',
    'ribbonId': 'twine',
    'fillerId': null,
    'fillerCount': 0,
  },
};

bool _makeBouquet(ShopSession s, BouquetRequest r) {
  s.resetDraft();
  r.stems.forEach((id, n) {
    for (var i = 0; i < n; i++) {
      s.addStem(id);
    }
  });
  s.selectPaper(s.owned.contains(r.paperId) ? r.paperId : 'kraft');
  if (s.owned.contains(r.ribbonId)) s.selectRibbon(r.ribbonId);
  if (s.beginWrap() == null) return false;
  s.finishWrap(hit: true);
  return true;
}

/// Day 4, one bike shipper, shop open.
ShopSession openWithShipper() {
  final s = newSession(seed: 3);
  finishDayAndCommit(s);
  finishDayAndCommit(s);
  if (s.screen == Screen.preorders) s.leavePreorderBoard();
  s.state.money = 1000000;
  expect(s.hireShipper('bike'), isTrue);
  finishDayAndCommit(s);
  if (s.screen == Screen.preorders) s.leavePreorderBoard();
  stockAndOpen(s);
  s.state.pendingArrivals.clear();
  return s;
}

void main() {
  final data = loadTestData();
  final e = data.economy;
  final block =
      (jsonDecode(File('assets/data/economy.json').readAsStringSync())
              as Map<String, dynamic>)['datHoaTruoc']
          as Map<String, dynamic>;

  test('config: the numbers are economy.json datHoaTruoc', () {
    final c = e.datHoaTruoc!;
    expect(c.minShopRank, block['unlock']['minShopRank']);
    expect(c.minShippers, block['unlock']['minShippers']);
    expect(c.minDay, block['unlock']['minDay']);
    expect(c.introDay, c.minDay - 1);
    expect(c.cap, block['perDay']['cap']);
    expect(c.maxActive, block['perDay']['maxActive']);
    expect(c.windows.map((w) => w.id), [
      for (final w in block['leadTime']['windows'] as List) w['id'],
    ]);
    expect(c.depositFraction, block['payment']['depositFraction']);
    expect(c.earlyHours, block['onTime']['earlyHours']);
    expect(c.graceHours, block['late']['graceHours']);
    expect(c.maxCancelsPerWeek, block['cancel']['maxPlayerCancelsPerWeek']);
  });

  test("text: every dht_ key the screen uses is in Nhất's file", () {
    final raw = jsonDecode(File(DhtText.asset).readAsStringSync()) as Map;
    final src =
        File('lib/ui/dat_hoa_truoc_screen.dart').readAsStringSync() +
        File('lib/logic/dat_hoa_truoc_runtime.dart').readAsStringSync();
    final used = RegExp(r"'(dht_[a-z_]+)'").allMatches(src).map((m) => m[1]!);
    for (final k in used) {
      if (k == 'dht_window_') continue;
      expect(raw.containsKey(k), isTrue, reason: k);
    }
    for (final w in e.datHoaTruoc!.windows) {
      expect(raw.containsKey('dht_window_${w.id}'), isTrue, reason: w.id);
    }
  });

  test(
    'request from an offer: same seed, same request; stems total; priced',
    () {
      final s = newSession();
      final offer = DhtOffer.fromJson({
        'offerId': '7_0',
        'seed': 12345,
        'stems': 9,
        'premiumWrap': false,
        'dueDay': 8,
        'window': 'sang',
      });
      final a = dhtRequest(e, owned: s.owned, offer: offer);
      final b = dhtRequest(e, owned: s.owned, offer: offer);
      expect(dhtRequestJson(a), dhtRequestJson(b));
      expect(a.stems.values.fold(0, (x, y) => x + y), 9);
      final price = dhtRequestPrice(e, a);
      expect(price, greaterThan(0));
      expect(
        dhtDeposit(e, e.datHoaTruoc!, price),
        ((price * 0.3 * e.delivery.onlinePriceMultiplier) / 1000).round() *
            1000,
      );
    },
  );

  test(
    'controller: locked below the unlock without a call; intro the day before',
    () async {
      final api = FakeDhtApi();
      final c = DhtController(
        config: e.datHoaTruoc,
        api: () => api,
        ack: () => 0,
        onEvents: (_) {},
      );
      await c.sync(day: 6, shopRank: 9, shippers: 1);
      expect(c.phase, DhtPhase.locked);
      expect(c.intro, isTrue);
      await c.sync(day: 9, shopRank: 4, shippers: 1);
      expect(c.phase, DhtPhase.locked);
      expect(c.intro, isFalse);
      expect(api.calls, isEmpty);
    },
  );

  test('controller: error then retry; offline is an error', () async {
    final api = FakeDhtApi();
    final c = DhtController(
      config: e.datHoaTruoc,
      api: () => api,
      ack: () => 0,
      onEvents: (_) {},
    );
    await c.sync(day: 9, shopRank: 5, shippers: 1);
    expect(c.phase, DhtPhase.error);
    api.answers['datHoaTruocSync'] = (_) => viewJson(day: 9);
    await c.retry();
    expect(c.phase, DhtPhase.ready);
    expect(api.calls.last.$2['day'], 9);
    expect(api.calls.last.$2['shopRank'], 5);
    expect(api.calls.last.$2['shippers'], 1);
  });

  test(
    'session: deposit / refund events change money once each (ack)',
    () async {
      final s = newSession();
      final api = FakeDhtApi();
      s.accountUid = 'u1';
      s.walletApi = api;
      final events = <Map<String, Object?>>[
        {'seq': 1, 'kind': 'deposit', 'orderId': 1, 'coins': 30000},
      ];
      api.answers['datHoaTruocSync'] = (d) =>
          viewJson(day: 9, orders: [orderJson(1, dueDay: 10)], events: events);
      final before = s.state.money;
      await s.dht.sync(day: 9, shopRank: 5, shippers: 1);
      expect(s.state.money, before + 30000);
      expect(s.state.dhtAck, 1);
      await s.dht.sync(day: 9, shopRank: 5, shippers: 1);
      expect(s.state.money, before + 30000, reason: 'same event, not again');
      expect(api.calls.last.$2['ack'], 1);
      events.add({
        'seq': 2,
        'kind': 'missed',
        'orderId': 1,
        'coins': -30000,
        'review': 'onlineMissed',
      });
      final reviews = s.state.reviews.length;
      await s.dht.sync(day: 11, shopRank: 5, shippers: 1);
      expect(s.state.money, before);
      expect(s.state.reviews.length, reviews + 1);
      expect(s.state.reviews.last.stars, e.reviewStars['onlineMissed']);
    },
  );

  test(
    'due order: packed waits for Giao, no early hand over, server pays',
    () async {
      final s = openWithShipper();
      final api = FakeDhtApi();
      s.accountUid = 'u1';
      s.walletApi = api;
      final day = s.state.day;
      s.dht.debugShow(
        viewJson(
          day: day,
          orders: [orderJson(1, dueDay: day, window: 'chieu')],
        ),
      );
      dhtInjectDue(s);
      dhtInjectDue(s);
      final o = s.dhtOnline(1)!;
      expect(s.onlineOrders.where((x) => x.dhtId == 1).length, 1);
      expect(o.status, OrderStatus.accepted);
      s.dhtPrepare(1);
      expect(s.tableOrder, o);
      expect(_makeBouquet(s, o.request), isTrue);
      s.showShopAfterOnlinePack();
      expect(o.status, OrderStatus.packed);
      s.tick(0.1);
      expect(o.shipperId, isNull, reason: 'waits for Giao');
      final d = s.dht.view!.orders.single;
      expect(dhtTooEarly(s, d), isTrue);
      expect(s.dhtDeliver(d), isFalse);
      // 13:00 = window chieu (14h) minus earlyHours.
      s.state.elapsed = (13 - e.openHour) * e.secondsPerHour;
      s.state.pendingArrivals.clear();
      expect(dhtTooEarly(s, d), isFalse);
      api.answers['datHoaTruocDeliver'] = (data) => viewJson(
        day: day,
        orders: [
          {
            ...orderJson(1, dueDay: day, window: 'chieu'),
            'status': 'delivered',
            'paid': 112000,
          },
        ],
        events: [
          {
            'seq': 5,
            'kind': 'deliver',
            'orderId': 1,
            'coins': 112000,
            'review': 'great',
            'outcome': 'early',
          },
        ],
        extra: {'coinsPaid': 112000, 'outcome': 'early'},
      );
      final money = s.state.money;
      expect(s.dhtDeliver(d), isTrue);
      for (var i = 0; i < 2000 && o.status != OrderStatus.done; i++) {
        if (s.eventOffer != null) s.chooseEvent(s.eventOffer!.choices.last.id);
        s.state.pendingArrivals.clear();
        s.tick(0.1);
        while (s.popups.isNotEmpty) {
          s.closePopup();
        }
      }
      expect(o.status, OrderStatus.done);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      final call = api.calls.lastWhere((c) => c.$1 == 'datHoaTruocDeliver');
      expect(call.$2['id'], 1);
      expect(call.$2['tier'], o.tier.name);
      expect(s.state.money, money + 112000);
      expect(s.state.dhtAck, 5);
      expect(s.dht.doneCoins, 112000);
    },
  );

  test(
    'a due order never handed over: no local fine or review (server event does it)',
    () {
      final s = openWithShipper();
      final day = s.state.day;
      s.dht.debugShow(
        viewJson(
          day: day,
          orders: [orderJson(2, dueDay: day)],
        ),
      );
      dhtInjectDue(s);
      final o = s.dhtOnline(2)!;
      final money = s.state.money;
      final reviews = s.state.reviews.length;
      for (var i = 0; i < 20000 && s.state.phase != DayPhase.summary; i++) {
        if (s.eventOffer != null) s.chooseEvent(s.eventOffer!.choices.last.id);
        s.state.pendingArrivals.clear();
        s.tick(0.1);
        while (s.popups.isNotEmpty) {
          s.closePopup();
        }
      }
      expect(o.status, OrderStatus.missed);
      expect(
        s.state.reviews
            .skip(reviews)
            .where((r) => r.online && r.customerName == o.customerName),
        isEmpty,
      );
      expect(
        s.state.money,
        lessThanOrEqualTo(money),
        reason: 'only the day costs',
      );
    },
  );

  test('dhtAck survives a save round trip', () {
    final s = newSession();
    s.state.dhtAck = 9;
    expect(GameState.decode(s.state.encode())!.dhtAck, 9);
  });
}
