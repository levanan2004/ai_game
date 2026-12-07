'use strict';
// Server check of every cloud save write (users/{uid}), against Hà Phương's
// thresholds (nguong_chong_hack.json, anti_cheat.js). The save is written by
// the app, so a hacked client can put any number in it; xu (progress.money)
// is still client-side (moving the xu wallet to the server is a later task).
//
//   save_guard/{uid}   server only: {day, money, at} of the last save that
//                      passed (server clock).
//
// A new save, compared with the last one that passed:
//   * xu gained <= maxCoinsPerGameDay for each game day played (day 1-9 and
//     day 10+ rates) + the xu the server knows it gave since then (Pha lê
//     exchange in wallets/{uid}/ledger, xu in letters: season rewards, gacha,
//     admin; admin gift / grant and gift codes) + login xu by real weeks.
//     Game days count only as fast as minGameDaySeconds allows on the server
//     clock (skipping days by editing `day` buys nothing); the game day in
//     progress counts once more (xu earned before the day ends).
//   * no game day in the save with more than maxReviewsPerGameDay reviews or
//     maxStarsPerGameDay stars.
// A save over a limit is REVERTED only if the previous save passes the same
// checks, and the account flagged (cheat_flags, anti_cheat.js): off both
// boards, no season reward. The first save the server sees has no previous
// one: it is only checked against the total ceiling (startCash + every game
// day at the max rate + all known server xu), its game day capped by real
// time since the account was made (Firebase Auth creation only, 200 s a day);
// over it, the save is reverted only to a valid previous save and flagged.
// Two invalid saves must never be restored back and forth by this trigger.

const { isDeepStrictEqual } = require('node:util');
const AC = require('./anti_cheat');
const { toDate } = require('./payout');

const DAY_MS = 86400000;
const COIN_KEY = /^(coins?|xu|money)$/i;

/** Xu of a letter / gift items list or map. */
function coinsIn(items) {
  let sum = 0;
  if (Array.isArray(items)) {
    for (const it of items) if (it && it.kind === 'coins') sum += AC.int(it.amount);
  } else if (items && typeof items === 'object') {
    for (const [k, v] of Object.entries(items)) if (COIN_KEY.test(k)) sum += AC.int(v);
  }
  return sum;
}

/** Key of an admin gift / grant on the user doc ('' = none), to count it once. */
function giftKey(v) {
  if (!v || typeof v !== 'object') return '';
  return typeof v.id === 'string' && v.id ? v.id : JSON.stringify(v);
}

/**
 * Xu the server gave [uid] since [since] (null: ever). [seen] is the
 * {gift, grant} keys already counted (save_guard state); returns {sum, seen}.
 */
async function serverCoins(db, uid, since, user, seen = {}) {
  const after = (v) => !since || ((toDate(v) || new Date(0)).getTime() >= since.getTime());
  let sum = 0;
  const ex = await db.collection(`wallets/${uid}/ledger`).where('type', '==', 'exchange').get();
  for (const d of ex.docs) if (after(d.data().at)) sum += AC.int(d.data().coins);
  const mails = await db.collection('mails').where('target', '==', uid).get();
  for (const d of mails.docs) {
    const m = d.data();
    if (after(m.createdAt)) sum += coinsIn((m.rewards || {}).items);
  }
  // Letters to everyone count once the player claimed them.
  for (const m of await AC.claimedAllMails(db, uid, since)) sum += coinsIn((m.rewards || {}).items);
  const redeemed = await db.collection(`users/${uid}/redeemed`).get();
  for (const d of redeemed.docs) {
    if (!after(d.data().redeemedAt)) continue;
    const b = await db.doc(`giftcodeBatches/${d.id}`).get();
    if (b.exists) sum += coinsIn(((b.data() || {}).rewards || {}).items);
  }
  // Admin gift / grant on the user doc: each one counted once.
  const u = user || {};
  const next = { gift: giftKey(u.gift), grant: giftKey(u.grant) };
  if (next.gift && next.gift !== seen.gift) sum += coinsIn(u.gift.items);
  if (next.grant && next.grant !== seen.grant) sum += coinsIn(u.grant.items || u.grant);
  return { sum, seen: next };
}

/**
 * Highest game day reachable since [joinedAt] (the Auth creation time) at
 * minGameDaySeconds a day. Unknown creation time fails closed: day 1.
 */
function maxDayByTime(th, joinedAt, now) {
  if (!(th.minGameDaySeconds > 0)) return Infinity;
  if (!joinedAt) return 1;
  const secs = Math.max(0, (now.getTime() - joinedAt.getTime()) / 1000);
  return Math.floor(secs / th.minGameDaySeconds) + 1;
}

/**
 * Xu a player may have earned by playing since the last passing save
 * [state], up to game [day]: game days only as fast as minGameDaySeconds on
 * the server clock, the day in progress once more, plus login xu.
 */
function playAllowance(th, state, day, now) {
  const since = toDate(state.at) || now;
  const secs = Math.max(0, (now.getTime() - since.getTime()) / 1000);
  const k = Math.max(0, day - state.day);
  const kEff = th.minGameDaySeconds > 0 ? Math.min(k, Math.floor(secs / th.minGameDaySeconds)) : k;
  const login = th.loginCoinsPerRealWeek * Math.ceil(Math.max(1, secs * 1000 / DAY_MS) / 7);
  return AC.maxPlayCoins(th, state.day - 1, state.day + kEff) + login;
}

/** Game days whose reviews break the per-day limits (days in [from, to)). */
function badReviewDays(th, progress, from, to) {
  const byDay = new Map();
  for (const r of Array.isArray(progress.reviews) ? progress.reviews : []) {
    if (!r || !Number.isInteger(r.day) || r.day < from || r.day >= to) continue;
    const s = Number.isInteger(r.stars) ? r.stars : 0;
    const d = byDay.get(r.day) || { n: 0, stars: 0 };
    d.n++; d.stars += s;
    byDay.set(r.day, d);
  }
  const bad = [];
  for (const [day, d] of byDay) {
    if ((th.maxReviewsPerGameDay && d.n > th.maxReviewsPerGameDay)
      || (th.maxStarsPerGameDay && d.stars > th.maxStarsPerGameDay)) bad.push(day);
  }
  return bad.sort((a, b) => a - b);
}

/**
 * Pure decision. [state] save_guard/{uid} (or null), [extra] server xu since
 * state.at (or ever, when no state). Returns {ok, reasons, state, allowed}.
 */
function judgeSave(th, state, progress, now, extra, joinedAt = null) {
  const day = Number.isInteger(progress.day) && progress.day >= 1 ? progress.day : 1;
  const money = Number.isFinite(Number(progress.money)) ? Math.floor(Number(progress.money)) : 0;
  const next = { day, money, at: now };
  if (!state || !Number.isInteger(state.day) || day < state.day) {
    // First save seen, or a new game: the total ceiling only, with the game
    // day capped by real time since the account was made (a save cannot say
    // day 100000 on a week-old account).
    const maxDay = maxDayByTime(th, joinedAt, now);
    const reasons = day > maxDay ? ['day_too_fast'] : [];
    const d = Math.min(day, maxDay);
    const allowed = th.startCash + AC.maxPlayCoins(th, 0, d) + th.alphaGiftOnce + extra
      + th.loginCoinsPerRealWeek * Math.ceil(d / 7);
    if (money > allowed) reasons.push('coins_total');
    const ok = reasons.length === 0;
    return { ok, reasons, state: ok ? next : (state || null), allowed, revert: !ok };
  }
  const allowed = playAllowance(th, state, day, now) + extra;
  const reasons = [];
  if (money - AC.int(state.money) > allowed) reasons.push('coins_gain');
  if (badReviewDays(th, progress, state.day, day).length) reasons.push('stars_day');
  const ok = reasons.length === 0;
  return { ok, reasons, state: ok ? next : state, allowed, revert: !ok };
}

/**
 * The users/{uid} write trigger. [before] / [after] are the doc data.
 * Returns {ok, reasons, reverted}.
 */
async function guard({ db, uid, before, after, now, logger, authCreated, th = AC.thresholds() }) {
  const progress = after && after.progress;
  if (!th || !progress || typeof progress !== 'object') return { ok: true, reasons: [] };
  // Profile/seat metadata writes must not repeat all anti-cheat queries.
  if (before && isDeepStrictEqual(before.progress, progress)) {
    return { ok: true, reasons: [], skipped: 'unchanged' };
  }
  const ref = db.doc(`save_guard/${uid}`);
  const userRef = db.doc(`users/${uid}`);
  // Account age: ONLY Firebase Auth's creation time (users/{uid}.joinedAt is
  // written by the app). No Auth time -> fail closed: the account counts as
  // made right now (a first save may then only be game day 1).
  let creation;
  const creationTime = () => creation ||= (async () => {
    try {
      return (authCreated && toDate(await authCreated(uid))) || now;
    } catch (e) {
      if (logger) logger.warn('guardSave: no Auth creation time', { uid, error: String(e) });
      return now;
    }
  })();
  const out = await db.runTransaction(async (tx) => {
    const [userSnap, snap] = await Promise.all([tx.get(userRef), tx.get(ref)]);
    // Firestore events may arrive late, twice, or out of order. Reading the
    // live save in this transaction also prevents overwriting a newer save
    // that arrives while the check is running (Firestore retries the read).
    if (!userSnap.exists || !isDeepStrictEqual(userSnap.data().progress, progress)) {
      return { ok: true, reasons: [], skipped: 'stale' };
    }
    const user = userSnap.data();
    const state = snap.exists ? snap.data() : null;
    const since = state ? toDate(state.at) : null;
    const seen = (state && state.seen) || {};
    const coins = await serverCoins(db, uid, since, user, seen);
    const joinedAt = await creationTime();
    const r = judgeSave(th, state, progress, now, coins.sum, joinedAt);
    if (r.ok) {
      tx.set(ref, { ...r.state, seen: coins.seen });
      return { ok: true, reasons: [] };
    }
    let reverted = false;
    if (r.revert && before && before.progress && typeof before.progress === 'object') {
      // The event's previous save is untrusted too. In particular, there may
      // be no accepted save_guard state yet. Never restore an invalid save:
      // that would trigger guardSave again and alternate the two bad saves.
      const previousCoins = await serverCoins(db, uid, since, before, seen);
      reverted = judgeSave(th, state, before.progress, now, previousCoins.sum, joinedAt).ok;
    }
    await AC.flag(db, uid, r.reasons, {
      saveDay: progress.day || null, saveMoney: Number(progress.money) || 0, allowed: r.allowed,
    }, now, tx);
    // Rejected saves must not rewrite save_guard or trigger Season Pass.
    if (reverted) tx.update(userRef, { progress: before.progress });
    return { ok: false, reasons: r.reasons, reverted, allowed: r.allowed };
  });
  if (!out.ok) {
    const { allowed, ...result } = out;
    if (logger) logger.warn('save guard: account flagged', { uid, ...result, allowed });
    return result;
  }
  return out;
}

module.exports = { playAllowance, giftKey, maxDayByTime, coinsIn, serverCoins, badReviewDays, judgeSave, guard };
