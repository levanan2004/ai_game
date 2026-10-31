import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/dat_hoa_truoc.dart';
import '../data/economy.dart';
import 'bouquet.dart';
import 'customers.dart';
import 'wallet.dart';

/// Đặt hoa trước (spec dat_hoa_truoc.md, economy `datHoaTruoc`). Every
/// order, deposit and hand-over amount is the server's
/// (functions/dat_hoa_truoc.js); this side shows them, builds the request
/// from the offer seed and adds each coin event to the save once.

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

class DhtOffer {
  DhtOffer.fromJson(Map<String, Object?> j)
    : offerId = j['offerId'] as String? ?? '',
      seed = _i(j['seed']),
      stems = _i(j['stems']),
      premiumWrap = j['premiumWrap'] == true,
      dueDay = _i(j['dueDay']),
      window = j['window'] as String? ?? '';

  final String offerId;
  final int seed;
  final int stems;
  final bool premiumWrap;
  final int dueDay;
  final String window;
}

enum DhtStatus {
  waiting,
  delivered,
  late,
  missed,
  cancelled,
  customerCancelled,
}

class DhtOrder {
  DhtOrder.fromJson(Map<String, Object?> j)
    : id = _i(j['id']),
      seed = _i(j['seed']),
      dueDay = _i(j['dueDay']),
      window = j['window'] as String? ?? '',
      price = _i(j['price']),
      deposit = _i(j['deposit']),
      paid = _i(j['paid']),
      outcome = j['outcome'] as String?,
      status = DhtStatus.values.firstWhere(
        (s) => s.name == j['status'],
        orElse: () => DhtStatus.waiting,
      ),
      request = _request(j['request']);

  final int id;
  final int seed;
  final int dueDay;
  final String window;
  final int price;
  final int deposit;
  final int paid;
  final String? outcome;
  final DhtStatus status;
  final BouquetRequest? request;

  static BouquetRequest? _request(Object? raw) {
    if (raw is! Map) return null;
    final stems = raw['stems'];
    return BouquetRequest(
      occasionId: raw['occasionId'] as String? ?? '',
      stems: {
        if (stems is Map)
          for (final e in stems.entries) e.key as String: _i(e.value),
      },
      paperId: raw['paperId'] as String? ?? '',
      ribbonId: raw['ribbonId'] as String? ?? '',
      fillerId: raw['fillerId'] as String?,
      fillerCount: _i(raw['fillerCount']),
    );
  }
}

class DhtEvent {
  DhtEvent.fromJson(Map<String, Object?> j)
    : seq = _i(j['seq']),
      kind = j['kind'] as String? ?? '',
      orderId = _i(j['orderId']),
      coins = _i(j['coins']),
      review = j['review'] as String?,
      outcome = j['outcome'] as String?;

  final int seq;
  final String kind;
  final int orderId;
  final int coins;
  final String? review;
  final String? outcome;
}

class DhtView {
  DhtView.fromJson(Map<String, Object?> j)
    : day = _i(j['day']),
      open = j['open'] == true,
      slotsLeft = _i(j['slotsLeft']),
      maxActive = _i(j['maxActive']),
      canAcceptMore = j['canAcceptMore'] == true,
      cancelsLeft = _i(j['cancelsLeft']),
      seq = _i(j['seq']),
      offers = [
        for (final o in (j['offers'] as List? ?? const []))
          DhtOffer.fromJson((o as Map).cast<String, Object?>()),
      ],
      orders = [
        for (final o in (j['orders'] as List? ?? const []))
          DhtOrder.fromJson((o as Map).cast<String, Object?>()),
      ],
      events = [
        for (final e in (j['events'] as List? ?? const []))
          DhtEvent.fromJson((e as Map).cast<String, Object?>()),
      ];

  final int day;
  final bool open;
  final int slotsLeft;
  final int maxActive;
  final bool canAcceptMore;
  final int cancelsLeft;
  final int seq;
  final List<DhtOffer> offers;
  final List<DhtOrder> orders;
  final List<DhtEvent> events;

  List<DhtOrder> get waiting => [
    for (final o in orders)
      if (o.status == DhtStatus.waiting) o,
  ];

  List<DhtOrder> get finished => [
    for (final o in orders)
      if (o.status != DhtStatus.waiting) o,
  ];
}

enum DhtPhase { idle, loading, ready, error, locked }

/// The request a seed stands for: the regular generator (customers.dart) on
/// the flowers the player owns, `stems` total; `premiumWrap` takes the
/// priciest owned paper (bouquet.premiumWrapChance, rolled by the server).
BouquetRequest dhtRequest(
  Economy e, {
  required Set<String> owned,
  required DhtOffer offer,
}) {
  final r = generateRequest(
    e,
    owned: owned,
    rng: Random(offer.seed),
    stemTotalRange: [offer.stems, offer.stems],
  );
  if (!offer.premiumWrap) return r;
  String? best;
  var bestPrice = -1;
  for (final p in e.papers) {
    if (!owned.contains(p.id) || p.sellPrice <= bestPrice) continue;
    best = p.id;
    bestPrice = p.sellPrice;
  }
  if (best == null || best == r.paperId) return r;
  return BouquetRequest(
    occasionId: r.occasionId,
    stems: r.stems,
    paperId: best,
    ribbonId: r.ribbonId,
    fillerId: r.fillerId,
    fillerCount: r.fillerCount,
  );
}

Map<String, Object?> dhtRequestJson(BouquetRequest r) => {
  'occasionId': r.occasionId,
  'stems': r.stems,
  'paperId': r.paperId,
  'ribbonId': r.ribbonId,
  'fillerId': r.fillerId,
  'fillerCount': r.fillerCount,
};

class DhtController extends ChangeNotifier {
  DhtController({
    required this.config,
    required this.api,
    required this.ack,
    required this.onEvents,
  });

  final DhtConfig? config;
  final WalletApi? Function() api;

  /// Last event seq already added to the save (`GameState.dhtAck`).
  final int Function() ack;

  /// New events, oldest first; the session adds their coins and reviews.
  final void Function(List<DhtEvent> events) onEvents;

  DhtPhase phase = DhtPhase.idle;
  DhtView? view;
  bool intro = false;
  String? error;
  bool busy = false;

  /// Last hand-over's coinsPaid ("+{coinsPaid} xu"), cleared by the UI.
  int? doneCoins;

  /// Red dot on "Đơn hẹn": an order for today waiting to be handed over.
  bool dueToday(int day) => view?.waiting.any((o) => o.dueDay == day) ?? false;

  int _day = 0;
  int _rank = 0;
  int _shippers = 0;

  Future<Map<String, Object?>?> _call(
    String name,
    Map<String, Object?> data,
  ) async {
    final a = api();
    if (a == null) {
      error = 'offline';
      return null;
    }
    busy = true;
    notifyListeners();
    try {
      final r = await a.call(name, {...data, 'ack': ack()});
      error = null;
      if (r['locked'] == true) {
        phase = DhtPhase.locked;
        intro = r['intro'] == true;
        view = null;
        return r;
      }
      final v = DhtView.fromJson(r);
      view = v;
      phase = DhtPhase.ready;
      final fresh = [
        for (final e in v.events)
          if (e.seq > ack()) e,
      ]..sort((a, b) => a.seq.compareTo(b.seq));
      if (fresh.isNotEmpty) onEvents(fresh);
      return r;
    } on WalletException catch (e) {
      error = e.code;
      return null;
    } catch (_) {
      error = 'server';
      return null;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Morning (and screen open / retry): new day on the server.
  Future<void> sync({
    required int day,
    required int shopRank,
    required int shippers,
  }) async {
    _day = day;
    _rank = shopRank;
    _shippers = shippers;
    final c = config;
    if (c == null) return;
    if (day < c.minDay ||
        shopRank < c.minShopRank ||
        shippers < c.minShippers) {
      phase = DhtPhase.locked;
      intro = day == c.introDay;
      notifyListeners();
      return;
    }
    if (view == null) {
      phase = DhtPhase.loading;
      notifyListeners();
    }
    final r = await _call('datHoaTruocSync', {
      'day': day,
      'shopRank': shopRank,
      'shippers': shippers,
    });
    if (r == null && view == null) {
      phase = DhtPhase.error;
      notifyListeners();
    }
  }

  Future<void> retry() => sync(day: _day, shopRank: _rank, shippers: _shippers);

  /// The shop opened: the server anchors today's clock.
  Future<void> open(int day) async {
    if (phase != DhtPhase.ready) return;
    await _call('datHoaTruocOpen', {'day': day});
  }

  Future<bool> accept(DhtOffer offer, BouquetRequest request) async =>
      await _call('datHoaTruocAccept', {
        'offerId': offer.offerId,
        'request': dhtRequestJson(request),
      }) !=
      null;

  Future<bool> cancel(int id) async =>
      await _call('datHoaTruocCancel', {'id': id}) != null;

  Future<bool> remove(int id) async =>
      await _call('datHoaTruocRemove', {'id': id}) != null;

  /// Hand over now; null when the server refused (code in [error]).
  Future<int?> deliver(int id, String tier) async {
    final r = await _call('datHoaTruocDeliver', {'id': id, 'tier': tier});
    if (r == null) return null;
    doneCoins = _i(r['coinsPaid']);
    notifyListeners();
    return doneCoins;
  }

  void clearDone() {
    if (doneCoins == null) return;
    doneCoins = null;
    notifyListeners();
  }

  /// Test / preview hook: show a server answer without a call.
  @visibleForTesting
  void debugShow(Map<String, Object?> serverView) {
    view = DhtView.fromJson(serverView);
    phase = DhtPhase.ready;
    notifyListeners();
  }
}

/// payment.bouquetPrice of a request (sellPrice sum, multiplier 1), the
/// number the server prices too; the deposit shown before accepting.
int dhtRequestPrice(Economy e, BouquetRequest r) {
  var p = 0;
  for (final s in r.stems.entries) {
    p += e.flower(s.key).sellPrice * s.value;
  }
  final filler = r.fillerId;
  if (filler != null) p += e.flower(filler).sellPrice * r.fillerCount;
  return p + e.paper(r.paperId).sellPrice + e.ribbon(r.ribbonId).sellPrice;
}

int dhtDeposit(Economy e, DhtConfig c, int price) =>
    ((price * c.depositFraction * e.delivery.onlinePriceMultiplier) / 1000)
        .round() *
    1000;
