'use strict';
// Đặt hoa trước server (dat_hoa_truoc.js). Numbers from economy.json
// `datHoaTruoc` (Hà Phương), never hard-coded here except via ECO.

const test = require('node:test');
const assert = require('node:assert/strict');
const { FakeFirestore } = require('./fake_firestore');
const D = require('./dat_hoa_truoc');
const ECO = require('./economy.json');

const C = ECO.datHoaTruoc;
const UID = 'u1';
const R1000 = (v) => Math.round(v / 1000) * 1000;
const SEC_PER_HOUR = ECO.day.realSeconds / (ECO.day.closeHour - ECO.day.openHour);
const MULT = ECO.delivery.payment.onlinePriceMultiplier;
const FEE = ECO.delivery.payment.deliveryFee;
const T0 = Date.UTC(2026, 9, 31, 1, 0, 0);
const at = (ms) => new Date(T0 + ms);

const flower = ECO.flowers[0];
const paper = ECO.papers[0];
const ribbon = ECO.ribbons[0];
const REQ = {
  occasionId: ECO.occasions[0].id, stems: { [flower.id]: 10 },
  paperId: paper.id, ribbonId: ribbon.id, fillerId: null, fillerCount: 0,
};
const PRICE = 10 * flower.sellPrice + paper.sellPrice + ribbon.sellPrice;

const unlocked = { shopRank: C.unlock.minShopRank, shippers: C.unlock.minShippers };
function ctx(db, data, now = at(0)) { return { db, eco: ECO, uid: UID, now, data }; }

async function acceptOne(db, day = C.unlock.minDay) {
  const v = await D.sync(ctx(db, { day, ...unlocked }));
  const r = await D.accept(ctx(db, { offerId: v.offers[0].offerId, request: REQ }));
  return { v, r, order: r.orders.find((o) => o.id === r.orderId) };
}

async function rejects(p, code) {
  await assert.rejects(p, (e) => e instanceof D.DatHoaTruocError && e.code === code);
}

test('locked before minDay / minShopRank / minShippers; intro the day before', async () => {
  const db = new FakeFirestore();
  const r = await D.sync(ctx(db, { day: C.unlock.minDay - 1, ...unlocked }));
  assert.deepEqual(r, { locked: true, intro: true });
  const r2 = await D.sync(ctx(db, { day: C.unlock.minDay, shopRank: C.unlock.minShopRank - 1, shippers: 1 }));
  assert.equal(r2.locked, true);
  assert.equal(r2.intro, false);
  const r3 = await D.sync(ctx(db, { day: C.unlock.minDay, shopRank: C.unlock.minShopRank, shippers: 0 }));
  assert.equal(r3.locked, true);
});

test('slots per morning: base + perShipper per extra shipper, capped', () => {
  assert.equal(D.slotsFor(C, 1), C.perDay.base);
  assert.equal(D.slotsFor(C, 2), C.perDay.base + C.perDay.perShipper);
  assert.equal(D.slotsFor(C, 99), C.perDay.cap);
});

test('offers: stems within stemRange, lead time within min..maxDays, a known window', async () => {
  for (let day = 7; day < 60; day++) {
    for (let i = 0; i < 3; i++) {
      const o = D.makeOffer(C, 'uX', day, i);
      assert.ok(o.stems >= C.bouquet.stemRange[0] && o.stems <= C.bouquet.stemRange[1]);
      assert.ok(o.dueDay - day >= C.leadTime.minDays && o.dueDay - day <= C.leadTime.maxDays);
      assert.ok(C.leadTime.windows.some((w) => w.id === o.window));
    }
  }
});

test('accept prices the request server-side and pays the deposit once (event)', async () => {
  const db = new FakeFirestore();
  const { r, order } = await acceptOne(db);
  assert.equal(order.price, PRICE);
  assert.equal(order.deposit, R1000(PRICE * C.payment.depositFraction * MULT));
  assert.equal(r.events.length, 1);
  assert.equal(r.events[0].kind, 'deposit');
  assert.equal(r.events[0].coins, order.deposit);
  assert.equal(r.slotsLeft, D.slotsFor(C, 1) - 1);
  // ack hides applied events
  const again = await D.sync(ctx(db, { day: C.unlock.minDay, ...unlocked, ack: r.seq }));
  assert.equal(again.events.length, 0);
});

test('accept refuses unknown ids, too many stems, and an offer past the slots', async () => {
  const db = new FakeFirestore();
  const v = await D.sync(ctx(db, { day: C.unlock.minDay, ...unlocked }));
  const id = v.offers[0].offerId;
  await rejects(D.accept(ctx(db, { offerId: id, request: { ...REQ, stems: { nope: 3 } } })), 'bad-request');
  await rejects(D.accept(ctx(db, { offerId: id, request: { ...REQ, stems: { [flower.id]: C.bouquet.stemRange[1] + 1 } } })), 'bad-request');
  await rejects(D.accept(ctx(db, { offerId: id, request: { ...REQ, paperId: 'x' } })), 'bad-request');
  await D.accept(ctx(db, { offerId: id, request: REQ }));
  await rejects(D.accept(ctx(db, { offerId: id, request: REQ })), 'no-offer');
});

test('maxActive waiting orders', async () => {
  const db = new FakeFirestore();
  const d0 = C.unlock.minDay;
  let last;
  for (const day of [d0, d0 + 1]) {
    const v = await D.sync(ctx(db, { day, shopRank: 9, shippers: 9 }));
    for (const o of v.offers) {
      try {
        last = await D.accept(ctx(db, { offerId: o.offerId, request: REQ }));
      } catch (e) {
        assert.equal(e.code, 'max-active');
      }
    }
  }
  const waiting = last.orders.filter((o) => o.status === 'waiting').length;
  assert.ok(waiting <= C.perDay.maxActive);
  if (waiting === C.perDay.maxActive) assert.equal(last.canAcceptMore, false);
});

function settleAt(tier, hour, order) {
  return D.settle(ECO, C, order, tier, hour);
}

test('hand over: too early / early / on time / grace / beyond grace', () => {
  const win = C.leadTime.windows[0];
  const order = { price: PRICE, deposit: R1000(PRICE * C.payment.depositFraction * MULT), window: win.id };
  const t = ECO.bouquet.tiers.great;
  const pay = R1000(PRICE * t.payFactor * MULT);
  const tipBase = R1000(PRICE * t.tipPercent * MULT);
  assert.equal(settleAt('great', win.fromHour - C.onTime.earlyHours - 0.01, order), null);
  const early = settleAt('great', win.fromHour - 0.5, order);
  assert.equal(early.outcome, 'early');
  assert.equal(early.total, pay + FEE + R1000(tipBase * C.onTime.earlyTipMultiplier));
  const on = settleAt('great', win.fromHour + 0.5, order);
  assert.equal(on.outcome, 'onTime');
  assert.equal(on.tip, R1000(tipBase * C.onTime.tipMultiplier));
  assert.equal(on.coinsPaid, on.total - order.deposit);
  assert.equal(on.review, 'great');
  const grace = settleAt('great', win.toHour + C.late.graceHours - 0.01, order);
  assert.equal(grace.outcome, 'grace');
  assert.equal(grace.tip, R1000(tipBase * C.late.graceTipMultiplier));
  assert.equal(grace.review, C.late.graceReview);
  const late = settleAt('great', win.toHour + C.late.graceHours + 0.01, order);
  assert.equal(late.outcome, 'late');
  assert.equal(late.total, R1000(PRICE * C.late.lateBeyondGrace.payFactor));
  assert.equal(late.tip, 0);
  assert.equal(late.review, C.late.lateBeyondGrace.review);
  assert.equal(late.coinsPaid, Math.max(0, late.total - order.deposit));
  // grace never raises an unhappy review
  assert.equal(settleAt('unhappy', win.toHour + 0.5, order).review, 'unhappy');
});

test('deliver uses the server clock from open; refuses another day or before open', async () => {
  const db = new FakeFirestore();
  const { order, r } = await acceptOne(db);
  await rejects(D.deliver(ctx(db, { id: order.id, tier: 'great' })), 'not-today');
  await D.sync(ctx(db, { day: order.dueDay, ...unlocked }));
  const after = (await D.sync(ctx(db, { day: order.dueDay, ...unlocked }))).orders.find((o) => o.id === order.id);
  if (after.status !== 'waiting') return; // rolled a customer cancel; covered below
  await rejects(D.deliver(ctx(db, { id: order.id, tier: 'great' })), 'not-today');
  await D.open(ctx(db, { day: order.dueDay }, at(0)));
  const win = C.leadTime.windows.find((w) => w.id === order.window);
  const msAt = (h) => (h - ECO.day.openHour) * SEC_PER_HOUR * 1000;
  if (win.fromHour - C.onTime.earlyHours > ECO.day.openHour) {
    await rejects(D.deliver(ctx(db, { id: order.id, tier: 'great' }, at(0))), 'too-early');
  }
  const res = await D.deliver(ctx(db, { id: order.id, tier: 'great', ack: r.seq }, at(msAt(win.fromHour + 0.5))));
  assert.equal(res.outcome, 'onTime');
  assert.equal(res.events.length, 1);
  assert.equal(res.events[0].coins, res.coinsPaid);
  await rejects(D.deliver(ctx(db, { id: order.id, tier: 'great' }, at(msAt(win.fromHour + 0.5)))), 'no-order');
  await rejects(D.deliver(ctx(db, { id: order.id, tier: 'perfect' })), 'bad-tier');
});

test('missed: the day after dueDay refunds the deposit (negative event) + onlineMissed', async () => {
  const db = new FakeFirestore();
  const { order, r } = await acceptOne(db);
  const v = await D.sync(ctx(db, { day: order.dueDay + 1, ...unlocked, ack: r.seq }));
  const o = v.orders.find((x) => x.id === order.id);
  const ev = v.events.find((e) => e.orderId === order.id);
  if (o.status === 'customerCancelled') {
    assert.equal(ev.coins, -0);
    return;
  }
  assert.equal(o.status, 'missed');
  assert.equal(ev.coins, -order.deposit);
  assert.equal(ev.review, C.missed.review);
  const gone = await D.remove(ctx(db, { id: order.id }));
  assert.ok(!gone.orders.some((x) => x.id === order.id));
});

test('customer cancel keeps the deposit (customerCancelKeepDepositFraction)', async () => {
  // find a uid whose first order rolls a customer cancel
  let uid = null;
  for (let i = 0; i < 400 && !uid; i++) {
    if (D.roll(`c${i}`, '1|custCancel') < C.cancel.customerCancelChance) uid = `c${i}`;
  }
  assert.ok(uid);
  const db = new FakeFirestore();
  const c2 = (data) => ({ db, eco: ECO, uid, now: at(0), data });
  const v = await D.sync(c2({ day: C.unlock.minDay, ...unlocked }));
  const r = await D.accept(c2({ offerId: v.offers[0].offerId, request: REQ }));
  const due = r.orders[0].dueDay;
  const v2 = await D.sync(c2({ day: due, ...unlocked, ack: r.seq }));
  assert.equal(v2.orders[0].status, 'customerCancelled');
  assert.equal(v2.events[0].kind, 'customerCancel');
  assert.equal(v2.events[0].coins, -R1000(r.orders[0].deposit * (1 - C.cancel.customerCancelKeepDepositFraction)));
});

test('player cancel: free before the day, penalty + unhappy on the day, weekly limit', async () => {
  const db = new FakeFirestore();
  const { order, r } = await acceptOne(db);
  const res = await D.cancel(ctx(db, { id: order.id, ack: r.seq }));
  assert.equal(res.events[0].kind, 'cancel');
  assert.equal(res.events[0].coins, -order.deposit);
  assert.equal(res.cancelsLeft, C.cancel.maxPlayerCancelsPerWeek - 1);

  const db2 = new FakeFirestore();
  const a = await acceptOne(db2);
  const v = await D.sync(ctx(db2, { day: a.order.dueDay, ...unlocked, ack: a.r.seq }));
  if (v.orders[0].status === 'waiting') {
    const res2 = await D.cancel(ctx(db2, { id: a.order.id, ack: v.seq }));
    assert.equal(res2.events[0].kind, 'lateCancel');
    assert.equal(res2.events[0].coins, -(a.order.deposit + R1000(a.order.price * C.cancel.playerLateCancelPenaltyFraction)));
    assert.equal(res2.events[0].review, C.cancel.playerLateCancelReview);
  }

  const db3 = new FakeFirestore();
  const d0 = C.unlock.minDay;
  const ids = [];
  for (let k = 0; ids.length < C.cancel.maxPlayerCancelsPerWeek + 1 && k < 20; k++) {
    const vv = await D.sync(ctx(db3, { day: d0, shopRank: 9, shippers: 9 }));
    if (!vv.offers.length) break;
    const rr = await D.accept(ctx(db3, { offerId: vv.offers[0].offerId, request: REQ }));
    ids.push(rr.orderId);
  }
  assert.equal(ids.length, C.cancel.maxPlayerCancelsPerWeek);
  for (const id of ids) await D.cancel(ctx(db3, { id }));
  const v3 = await D.sync(ctx(db3, { day: d0 + 1, shopRank: 9, shippers: 9 }));
  const rr = await D.accept(ctx(db3, { offerId: v3.offers[0].offerId, request: REQ }));
  if (Math.floor((d0 + 1 - 1) / 7) === Math.floor((d0 - 1) / 7)) {
    await rejects(D.cancel(ctx(db3, { id: rr.orderId })), 'cancel-limit');
  }
});

test('the economy block has the numbers this module reads', () => {
  for (const k of ['unlock', 'perDay', 'leadTime', 'bouquet', 'payment', 'onTime', 'late', 'missed', 'cancel']) {
    assert.ok(C[k], k);
  }
  assert.equal(C.rewards.charm, 0);
  assert.equal(C.rewards.phaLe, 0);
});
