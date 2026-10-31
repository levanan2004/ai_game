part of 'shop_session.dart';

/// Đặt hoa trước inside the day: due server orders join today's online
/// orders (same packing table and shippers); the hand over and every coin
/// come from the server (functions/dat_hoa_truoc.js).

/// Morning: ask the server for the new day, then put due orders in.
void dhtMorning(ShopSession s) {
  if (s.e.datHoaTruoc == null) return;
  unawaited(
    s.dht
        .sync(
          day: s.state.day,
          shopRank: s.rank.rank,
          shippers: shippersHiredCount(s.state.shipperLevels),
        )
        .then((_) => dhtInjectDue(s)),
  );
}

/// Today's waiting server orders as accepted preorders (once each).
void dhtInjectDue(ShopSession s) {
  final v = s.dht.view;
  if (v == null || v.day != s.state.day) return;
  if (s.state.phase != DayPhase.market &&
      s.state.phase != DayPhase.preparing &&
      s.state.phase != DayPhase.open) {
    return;
  }
  var added = false;
  for (final d in v.waiting) {
    final req = d.request;
    if (d.dueDay != s.state.day || req == null) continue;
    if (s.onlineOrders.any((o) => o.dhtId == d.id)) continue;
    if (s.shipperRuns.isEmpty) _rebuildRuns(s);
    final who = dhtCustomer(s, d.seed);
    final o = OnlineOrder(
      id: s._nextOnlineId++,
      kind: OrderKind.preorder,
      customerName: who.$1,
      avatarId: who.$2,
      request: req,
      line: orderLine(s.e, req),
      // Missed only at close (missed = not handed over on the day).
      deadline: s.e.dayRealSeconds.toDouble(),
      spawnAt: 0,
      acceptLeft: 0,
    )..dhtId = d.id;
    o.status = OrderStatus.accepted;
    if (s.state.phase == DayPhase.market) _addToCart(s, o);
    s.onlineOrders.add(o);
    added = true;
  }
  if (added) s._changed();
}

/// Cosmetic name + avatar from the order seed (orders.json customers).
(String, String) dhtCustomer(ShopSession s, int seed) {
  final pool = s.data.orders.customers;
  if (pool.isEmpty) return ('Khách online', '');
  final c = pool[seed.abs() % pool.length];
  return (c.name, c.avatarId);
}

/// Game hour now, from the shop clock (display and the Giao gate only; the
/// server decides with its own clock).
double dhtHourNow(ShopSession s) =>
    s.e.openHour + s.state.elapsed / s.e.secondsPerHour;

/// Giao: too early = more than onTime.earlyHours before the window.
bool dhtTooEarly(ShopSession s, DhtOrder d) {
  final c = s.e.datHoaTruoc!;
  return dhtHourNow(s) < c.window(d.window).fromHour - c.earlyHours;
}

/// Coin events from the server, oldest first: money and reviews, once each.
void dhtApplyEvents(ShopSession s, List<DhtEvent> events) {
  for (final ev in events) {
    if (ev.seq <= s.state.dhtAck) continue;
    s.state.dhtAck = ev.seq;
    s.state.money += ev.coins;
    if (ev.kind == 'deliver') s.state.metrics.onlineIncome += ev.coins;
    final review = ev.review;
    if (review == null) continue;
    OnlineOrder? o;
    for (final x in s.onlineOrders) {
      if (x.dhtId == ev.orderId) o = x;
    }
    o ??= _dhtStub(s, ev.orderId);
    if (o == null) continue;
    _addOnlineReview(
      s,
      o,
      outcome: review,
      issue: switch (ev.kind) {
        'missed' => 'missed',
        'deliver' when ev.outcome == 'late' || ev.outcome == 'grace' => 'late',
        _ => null,
      },
    );
  }
  s._changed();
}

OnlineOrder? _dhtStub(ShopSession s, int id) {
  final v = s.dht.view;
  if (v == null) return null;
  for (final d in v.orders) {
    final req = d.request;
    if (d.id != id || req == null) continue;
    final who = dhtCustomer(s, d.seed);
    return OnlineOrder(
      id: -1,
      kind: OrderKind.preorder,
      customerName: who.$1,
      avatarId: who.$2,
      request: req,
      line: '',
      deadline: 0,
      spawnAt: 0,
      acceptLeft: 0,
    )..dhtId = id;
  }
  return null;
}

/// The shipper reached the customer: the server classifies and pays.
void _dhtHandover(ShopSession s, OnlineOrder o) {
  o.status = OrderStatus.done;
  s.state.metrics.bouquetsSold++;
  s.state.metrics.onlineDelivered++;
  if (o.tier == Tier.great) {
    s.state.metrics.greatCount++;
    s.state.lifetimeGreat++;
  }
  if (o.wrapHit) s.state.metrics.wrapHits++;
  s.state.lifetimeBouquetsSold++;
  s.sounds.effect('delivery_done');
  s._soundGoals();
  for (final r in s.shipperRuns) {
    if (r.id == o.shipperId) r.handed++;
  }
  unawaited(
    s.dht.deliver(o.dhtId!, o.tier.name).then((paid) {
      if (paid == null) return;
      o.payout = paid;
      s.sounds.effect('cash_register');
      for (final r in s.shipperRuns) {
        if (r.id != o.shipperId) continue;
        r.floatText = '+${formatK(paid)}';
        r.floatLeft = 1.2;
      }
      s._changed();
    }),
  );
}

extension DatHoaTruocApi on ShopSession {
  DhtText get dhtText => data.dhtText ?? DhtText.empty;

  OnlineOrder? dhtOnline(int id) {
    for (final o in onlineOrders) {
      if (o.dhtId == id) return o;
    }
    return null;
  }

  /// Red dot: a today order packed and ready, or today's window has begun.
  bool get dhtDot {
    final v = dht.view;
    if (v == null || this.e.datHoaTruoc == null) return false;
    for (final d in v.waiting) {
      if (d.dueDay != state.day) continue;
      final o = dhtOnline(d.id);
      if (o != null && o.status == OrderStatus.packed && !o.dhtReleased) {
        return true;
      }
      if (state.phase == DayPhase.open && !dhtTooEarly(this, d)) return true;
    }
    return false;
  }

  bool get dhtEntryVisible =>
      this.e.datHoaTruoc != null &&
      (dht.phase == DhtPhase.ready ||
          dht.phase == DhtPhase.error ||
          dht.phase == DhtPhase.loading);

  void openDht() {
    if (dhtShown) return;
    dhtShown = true;
    sounds.effect('popup_open');
    if (dht.phase == DhtPhase.error) unawaited(dht.retry());
    _changed();
  }

  void closeDht() {
    if (!dhtShown) return;
    dhtShown = false;
    sounds.effect('popup_close');
    _changed();
  }

  /// Chuẩn bị: the packing table for this order.
  void dhtPrepare(int id) {
    final o = dhtOnline(id);
    if (o == null) return;
    dhtShown = false;
    openOnlineOrder(o.id);
  }

  /// Giao: lets the shippers take it (auto-assign as usual).
  bool dhtDeliver(DhtOrder d) {
    final o = dhtOnline(d.id);
    if (o == null || o.status != OrderStatus.packed) return false;
    if (dhtTooEarly(this, d)) return false;
    o.dhtReleased = true;
    if (state.phase == DayPhase.open) dispatchPacked(this, state.elapsed);
    _changed();
    return true;
  }

  Future<bool> dhtAccept(DhtOffer offer) =>
      dht.accept(offer, dhtRequest(this.e, owned: owned, offer: offer));

  Future<bool> dhtCancel(DhtOrder d) async {
    final ok = await dht.cancel(d.id);
    if (!ok) return false;
    final o = dhtOnline(d.id);
    if (o != null && o.status != OrderStatus.dispatched) {
      _pullOffVehicle(this, o);
      _removeFromCart(this, o);
      _release(o);
      o.status = OrderStatus.cancelled;
    }
    _changed();
    return true;
  }
}
