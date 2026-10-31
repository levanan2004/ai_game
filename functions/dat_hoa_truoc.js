'use strict';
// Đặt hoa trước (economy.json `datHoaTruoc`, Hà Phương's
// dat_hoa_truoc_block.json; spec dat_hoa_truoc.md). The server owns the order
// list, the deposit, lateness and every coin amount; the client only packs.
//
//   dat_hoa_truoc/{uid}   {day, openAt, seq, events: [...], nextId,
//                          offers: [...], slotsLeft, orders: [...],
//                          cancels: {week, c}}
//
// Clock (serverAuthoritative.clock "serverTime → gameTime"): `open` stores
// the server time the shop opened on game day `day`; the game hour at hand
// over = openHour + (now - openAt) / (secondsPerHour * 1000).
// Coins: every change is an event {seq, kind, orderId, coins, review}; the
// client adds `coins` to its save once per seq (it sends back `ack`).
//
// UNVERIFIED (client-reported, bounded where possible): game day, shop rank,
// shipper count, the bouquet tier at hand over, and which flowers make up
// the request (ids and price are checked against economy.json here).

class DatHoaTruocError extends Error {
  constructor(code) { super(code); this.code = code; }
}

const int = (v) => (Number.isFinite(Number(v)) ? Math.max(0, Math.floor(Number(v))) : 0);
const round1000 = (v) => Math.round(v / 1000) * 1000;
const KEEP_EVENTS = 40;
const TIERS = ['unhappy', 'okay', 'great'];

function cfg(eco) {
  const c = eco.datHoaTruoc;
  if (!c) throw new DatHoaTruocError('no-config');
  return c;
}

function docRef(db, uid) { return db.collection('dat_hoa_truoc').doc(uid); }

/** Deterministic 0..1 roll for (uid, salt). */
function roll(uid, salt) {
  let h = 2166136261;
  const s = `${uid}|${salt}`;
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 16777619) >>> 0;
  }
  h ^= h >>> 13; h = Math.imul(h, 0x5bd1e995) >>> 0; h ^= h >>> 15;
  return (h >>> 0) / 4294967296;
}

function unlocked(c, { day, shopRank, shippers }) {
  return day >= c.unlock.minDay && shopRank >= c.unlock.minShopRank &&
    shippers >= c.unlock.minShippers;
}

/** perDay: base + perShipper * (shippers - 1), at most cap. */
function slotsFor(c, shippers) {
  const p = c.perDay;
  return Math.max(0, Math.min(p.cap, p.base + p.perShipper * Math.max(0, shippers - 1)));
}

function pickWindow(c, r) {
  const ws = c.leadTime.windows;
  const wt = c.leadTime.windowWeights || ws.map(() => 1);
  const sum = wt.reduce((a, b) => a + b, 0);
  let x = r * sum;
  for (let i = 0; i < ws.length; i++) {
    x -= wt[i];
    if (x < 0) return ws[i].id;
  }
  return ws[ws.length - 1].id;
}

function makeOffer(c, uid, day, i) {
  const lt = c.leadTime;
  const [lo, hi] = c.bouquet.stemRange;
  const salt = `${day}|${i}`;
  return {
    offerId: `${day}_${i}`,
    seed: Math.floor(roll(uid, `${salt}|seed`) * 2147483647),
    stems: lo + Math.floor(roll(uid, `${salt}|stems`) * (hi - lo + 1)),
    premiumWrap: roll(uid, `${salt}|wrap`) < c.bouquet.premiumWrapChance,
    dueDay: day + lt.minDays + Math.floor(roll(uid, `${salt}|lead`) * (lt.maxDays - lt.minDays + 1)),
    window: pickWindow(c, roll(uid, `${salt}|win`)),
  };
}

const mult = (eco) => eco.delivery.payment.onlinePriceMultiplier;
const depositOf = (eco, c, price) => round1000(price * c.payment.depositFraction * mult(eco));
const weekOf = (day) => Math.floor((Math.max(1, day) - 1) / 7);

function blank() {
  return { day: 0, openAt: null, seq: 0, events: [], nextId: 1, offers: [], slotsLeft: 0, orders: [], cancels: { week: -1, c: 0 } };
}

function pushEvent(d, ev) {
  d.seq += 1;
  d.events.push({ seq: d.seq, ...ev });
  if (d.events.length > KEEP_EVENTS) d.events.splice(0, d.events.length - KEEP_EVENTS);
}

function view(c, d, ack, extra = {}) {
  const active = d.orders.filter((o) => o.status === 'waiting').length;
  return {
    day: d.day,
    open: d.openAt != null,
    slotsLeft: d.slotsLeft,
    maxActive: c.perDay.maxActive,
    canAcceptMore: active < c.perDay.maxActive,
    cancelsLeft: Math.max(0, c.cancel.maxPlayerCancelsPerWeek -
      (d.cancels.week === weekOf(d.day) ? d.cancels.c : 0)),
    offers: d.offers.slice(0, d.slotsLeft),
    orders: d.orders,
    events: d.events.filter((e) => e.seq > int(ack)),
    seq: d.seq,
    ...extra,
  };
}

/** New game day: misses, customer cancels, today's offers. */
function advance(c, eco, uid, d, day, shippers) {
  for (const o of d.orders) {
    if (o.status !== 'waiting') continue;
    if (o.dueDay < day) {
      // missed: refundDeposit, review onlineMissed.
      o.status = 'missed';
      pushEvent(d, { kind: 'missed', orderId: o.id, coins: c.missed.refundDeposit ? -o.deposit : 0, review: c.missed.review });
    } else if (o.dueDay === day && roll(uid, `${o.id}|custCancel`) < c.cancel.customerCancelChance) {
      o.status = 'customerCancelled';
      const back = round1000(o.deposit * (1 - c.cancel.customerCancelKeepDepositFraction));
      pushEvent(d, { kind: 'customerCancel', orderId: o.id, coins: -back });
    }
  }
  d.day = day;
  d.openAt = null;
  d.slotsLeft = slotsFor(c, shippers);
  d.offers = [];
  for (let i = 0; i < d.slotsLeft; i++) d.offers.push(makeOffer(c, uid, day, i));
}

async function withDoc(db, uid, fn) {
  const ref = docRef(db, uid);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const d = snap.exists ? { ...blank(), ...snap.data() } : blank();
    const out = await fn(d);
    tx.set(ref, d);
    return out;
  });
}

/** Morning sync: {day, shopRank, shippers, ack}. */
async function sync({ db, eco, uid, data }) {
  const c = cfg(eco);
  const day = int(data.day);
  const shippers = int(data.shippers);
  const shopRank = int(data.shopRank);
  if (!unlocked(c, { day, shopRank, shippers })) {
    return { locked: true, intro: day === c.unlock.minDay - 1 };
  }
  return withDoc(db, uid, (d) => {
    if (day > d.day) advance(c, eco, uid, d, day, shippers);
    return view(c, d, data.ack);
  });
}

/** The shop opened on game day `day`: anchors the game clock (once). */
async function open({ db, eco, uid, now, data }) {
  const c = cfg(eco);
  return withDoc(db, uid, (d) => {
    if (int(data.day) !== d.day) throw new DatHoaTruocError('wrong-day');
    if (d.openAt == null) d.openAt = now.getTime();
    return view(c, d, data.ack);
  });
}

/**
 * The client turns an offer seed into a request (its own flower list); the
 * server checks every id against economy.json and prices it there:
 * sum(stems * sellPrice) + paper + ribbon sellPrice (payment.bouquetPrice).
 */
function priceRequest(eco, c, offer, req) {
  if (!req || typeof req !== 'object' || !req.stems || typeof req.stems !== 'object') return null;
  const find = (xs, id) => xs.find((x) => x.id === id);
  let price = 0; let total = 0;
  for (const [id, n] of Object.entries(req.stems)) {
    const f = find(eco.flowers, id);
    if (!f || int(n) <= 0) return null;
    total += int(n); price += int(n) * f.sellPrice;
  }
  if (req.fillerId != null && int(req.fillerCount) > 0) {
    const f = find(eco.flowers, req.fillerId);
    if (!f) return null;
    total += int(req.fillerCount); price += int(req.fillerCount) * f.sellPrice;
  }
  const paper = find(eco.papers, req.paperId);
  const ribbon = find(eco.ribbons, req.ribbonId);
  if (!paper || !ribbon || total < 1 || total > c.bouquet.stemRange[1]) return null;
  if (!eco.occasions.some((o) => o.id === req.occasionId)) return null;
  const stems = {};
  for (const [id, n] of Object.entries(req.stems)) stems[id] = int(n);
  return {
    price: price + paper.sellPrice + ribbon.sellPrice,
    request: {
      occasionId: req.occasionId, stems, paperId: req.paperId, ribbonId: req.ribbonId,
      fillerId: req.fillerId == null ? null : String(req.fillerId), fillerCount: int(req.fillerCount),
    },
  };
}

/** {offerId, request}: becomes an order, the deposit is paid now. */
async function accept({ db, eco, uid, data }) {
  const c = cfg(eco);
  return withDoc(db, uid, (d) => {
    const i = d.offers.findIndex((o) => o.offerId === data.offerId);
    if (i < 0 || i >= d.slotsLeft) throw new DatHoaTruocError('no-offer');
    if (d.orders.filter((o) => o.status === 'waiting').length >= c.perDay.maxActive) {
      throw new DatHoaTruocError('max-active');
    }
    const offer = d.offers[i];
    const priced = priceRequest(eco, c, offer, data.request);
    if (!priced) throw new DatHoaTruocError('bad-request');
    const order = {
      ...offer, id: d.nextId++, request: priced.request, price: priced.price,
      deposit: depositOf(eco, c, priced.price), acceptedDay: d.day, status: 'waiting',
    };
    d.offers.splice(i, 1);
    d.slotsLeft -= 1;
    d.orders.push(order);
    pushEvent(d, { kind: 'deposit', orderId: order.id, coins: order.deposit });
    return view(c, d, data.ack, { orderId: order.id });
  });
}

/** Player cancel {id}: free ≥ playerFreeCancelBeforeDays ahead, else +penalty. */
async function cancel({ db, eco, uid, data }) {
  const c = cfg(eco);
  const k = c.cancel;
  return withDoc(db, uid, (d) => {
    const o = d.orders.find((x) => x.id === int(data.id));
    if (!o || o.status !== 'waiting') throw new DatHoaTruocError('no-order');
    const week = weekOf(d.day);
    if (d.cancels.week !== week) d.cancels = { week, c: 0 };
    if (d.cancels.c >= k.maxPlayerCancelsPerWeek) throw new DatHoaTruocError('cancel-limit');
    d.cancels.c += 1;
    const early = o.dueDay - d.day >= k.playerFreeCancelBeforeDays;
    const penalty = early ? 0 : round1000(o.price * k.playerLateCancelPenaltyFraction);
    o.status = 'cancelled';
    pushEvent(d, {
      kind: early ? 'cancel' : 'lateCancel', orderId: o.id,
      coins: -(o.deposit + penalty), ...(early ? {} : { review: k.playerLateCancelReview }),
    });
    return view(c, d, data.ack);
  });
}

/** Clears a finished card {id} (missed / cancelled ones). */
async function remove({ db, eco, uid, data }) {
  const c = cfg(eco);
  return withDoc(db, uid, (d) => {
    const i = d.orders.findIndex((x) => x.id === int(data.id));
    if (i < 0 || d.orders[i].status === 'waiting') throw new DatHoaTruocError('no-order');
    d.orders.splice(i, 1);
    return view(c, d, data.ack);
  });
}

/**
 * Settles one hand over: the server classifies early / on time / grace /
 * beyond grace from its own clock. Returns coinsPaid (deposit excluded).
 */
function settle(eco, c, o, tier, hour) {
  const win = c.leadTime.windows.find((w) => w.id === o.window);
  const t = eco.bouquet.tiers[tier];
  const m = mult(eco);
  const fee = eco.delivery.payment.deliveryFee;
  const pay = round1000(o.price * t.payFactor * m);
  const tipBase = round1000(o.price * t.tipPercent * m);
  if (hour < win.fromHour - c.onTime.earlyHours) return null;
  let total; let tip; let outcome; let review = tier; let feePaid = fee;
  if (hour < win.fromHour) {
    outcome = 'early'; tip = round1000(tipBase * c.onTime.earlyTipMultiplier);
  } else if (hour <= win.toHour) {
    outcome = 'onTime'; tip = round1000(tipBase * c.onTime.tipMultiplier);
  } else if (hour <= win.toHour + c.late.graceHours) {
    outcome = 'grace'; tip = round1000(tipBase * c.late.graceTipMultiplier);
    if (TIERS.indexOf(review) > TIERS.indexOf(c.late.graceReview)) review = c.late.graceReview;
  } else {
    const b = c.late.lateBeyondGrace;
    outcome = 'late'; tip = b.tip; feePaid = b.deliveryFee; review = b.review;
    total = round1000(o.price * b.payFactor);
  }
  if (total == null) total = pay + feePaid + tip;
  return { outcome, review, tip, total, coinsPaid: Math.max(0, total - o.deposit) };
}

/** {id, tier}: the shipper hands the bouquet over now. */
async function deliver({ db, eco, uid, now, data }) {
  const c = cfg(eco);
  const tier = String(data.tier || '');
  if (!TIERS.includes(tier)) throw new DatHoaTruocError('bad-tier');
  return withDoc(db, uid, (d) => {
    const o = d.orders.find((x) => x.id === int(data.id));
    if (!o || o.status !== 'waiting') throw new DatHoaTruocError('no-order');
    if (o.dueDay !== d.day || d.openAt == null) throw new DatHoaTruocError('not-today');
    const hour = eco.day.openHour + (now.getTime() - d.openAt) / 1000 / (eco.day.realSeconds / (eco.day.closeHour - eco.day.openHour));
    const s = settle(eco, c, o, tier, hour);
    if (!s) throw new DatHoaTruocError('too-early');
    o.status = s.outcome === 'late' ? 'late' : 'delivered';
    o.outcome = s.outcome;
    o.paid = s.coinsPaid;
    pushEvent(d, { kind: 'deliver', orderId: o.id, coins: s.coinsPaid, review: s.review, outcome: s.outcome });
    return view(c, d, data.ack, { coinsPaid: s.coinsPaid, outcome: s.outcome });
  });
}

module.exports = {
  DatHoaTruocError, sync, open, accept, cancel, remove, deliver,
  settle, slotsFor, makeOffer, priceRequest, depositOf, roll,
};
