# Server side of the Mị lực board (Cloud Functions)

**Not deployed.** Nothing here runs until someone deploys it. The app and
`firestore.rules` work without it, but season rewards are then NOT paid.

## What it does

| function            | when                                      | does                                                             |
|---------------------|-------------------------------------------|------------------------------------------------------------------|
| `verifyCharmEntry`  | a board row is created or updated         | recompute from the save, compare, **fix** (default) or log      |
| `sweepCharmBoard`   | every 30 minutes                          | the same for the top 100 of the live period                      |
| `payoutCharmBoard`  | every 10 minutes                          | season meta docs, then the automatic season payout (below)       |
| `guardSave`         | every write of `users/{uid}`              | anti-cheat save check (save_guard.js): over Hà Phương's limits = revert + `cheat_flags/{uid}` |
| `payoutRatingBoard` | every 10 minutes                          | Bảng Đánh giá season payout (rating_payout.js), same kill switch |

All of them use the Admin SDK, so they are not bound by `firestore.rules`.

### Live check (`verifyCharmEntry`, `sweepCharmBoard`): default mode is `fix`

The app computes Mị lực on the device and publishes it to
`charm_board/{period}/entries/{uid}`. The functions recompute it from the cloud
save (`users/{uid}.progress`) with the same arithmetic as the app
(`charm.js`, `charm.test.js` mirrors `test/logic/charm_rewards_test.dart`):

* every mismatch is logged: `charm board mismatch` with `stored`, `recomputed`,
  `verdict`, `mode` (Cloud Logging, for the admin to read);
* `CHARM_MODE` unset or `fix` (**default from the first season**): a row above
  what the save backs is overwritten with the recomputed value (pet, stage,
  worn too, and `reachedAt` moves to now); a row whose save gives under 20, no
  pet in the Mị lực slot, or no readable save is **deleted**;
* `CHARM_MODE=log`: only the log line, nothing is changed. Put it in
  `functions/.env` and redeploy to switch back.
* A row **below** what the save backs is never raised: the cloud save is
  written at the morning checkpoint, so it can lag behind what the device
  published (raising it would give a legitimate player a score they no longer
  have). The final payout does recompute from the save (see HELD below).
* A row whose shop name the word filter refuses (`word_filter.js`, Nhất's
  `tu_cam.json`, the same check the app makes when a name is set) is logged
  as `charm board name refused` and **deleted** in `fix` mode, so a name set
  before the filter, or by a client that skips it, is not shown on the board.

### Shared season clock (season.js)

Both boards run on one clock: Mị lực season 1 is 12/10 → Sun 08/11 23:59 (VN),
Bảng Đánh giá starts Mon 09/11 0h (its first period `rating-2`), then 28-day
seasons back to back on both boards (`season-N` / `rating-N`), with no edit
to economy.json. `payoutCharmBoard` creates the live and next season meta;
`payoutRatingBoard` pays every `rating_board/{period}` past `endsAt` + 5 min
(new accounts are held for the admin, the paid #1 is stored as `champion`).

### Season payout (`payoutCharmBoard`)

Runs every 10 minutes and is safe to run any number of times.

1. **Season meta docs.** If missing, creates `charm_board/{periodKey}`
   (`startsAt`, `endsAt`, `createdBy: "function"`) for the live season from
   `economy.json` (`leaderboard.seasonStart` + `cycleDays`, a day in Vietnam
   time), and the same for the **next** season (`season-N+1`, starting when
   this one ends). Existing docs are never touched, so an admin can edit
   `endsAt` and it sticks. Nobody creates these by hand.
2. **Kill switch.** `config/charmPayout` `{ autoPayout: false }` stops the
   payout (step 3). Missing doc or `true` = pay. Season docs are still created.
3. **Payout** of every period whose `endsAt` + **5 minutes** has passed and whose
   `charm_board/{period}.payout.status` is not `done` (4-week season ends
   Sunday 23:59 Vietnam time, i.e. Monday 00:00; the first payout is 00:05):
   * recompute Mị lực of **every** board row from its save;
   * **dropped** (row deleted, review line `skipped`, no reward): no readable
     save (`no_save`), no pet in the Mị lực slot (`no_pet`), under 20
     (`under_min`);
   * the rest are **ranked** by recomputed charm, tie: who reached the score
     first (`reachedAt`), then uid; their board rows are overwritten with the
     recomputed values; top 100 get a reward;
   * **HELD** (no mail, review line `held` with `flags`, left for the admin):
     `mismatch` (the board value is HIGHER than the recomputed charm; a board
     value at or below it is not held: the row is overwritten and paid by the
     recomputed value),
     `over_cap` (board value above 600), `new_account` (account created on or
     after the season start). Account creation time = **Firebase Auth
     `metadata.creationTime`** (`admin.auth().getUsers`), falling back to
     `users/{uid}.joinedAt`; if neither is known the row is not held for that
     reason. A held row keeps its rank, so nobody else's rank moves;
   * every other ranked row gets **one mail** `mails/bxh_{period}_{uid}`,
     created only if absent (`create()` fails with ALREADY_EXISTS on a rerun):
     Pha lê, Giọt hoa and exactly ONE pet item of the tier, stored in the
     mail. `leaderboard.petItemPick` "randomNotOwned": the item is one the
     save does not own (`progress.petItems` + worn items), chosen by FNV-1a of
     `period:uid` (a rerun or the admin's release picks the same); owning the
     whole tier pays one item's shop price in its currency (Pha lê or xu).
     Held rows store the picked `items` on their review line for "Duyệt
     thưởng". Same table and same mail text as the app
     (`leaderboard.rewards` in `economy.json`;
     `test/fixtures/charm_rewards_fixture.json` is the golden table checked by
     both `payout.test.js` and `test/logic/charm_reward_parity_test.dart`);
   * review lines: `charm_board/{period}/review/{uid}` (`sent`, `held`,
     `skipped`, `failed`); a row the admin **released** stays released;
   * meta `payout` = `{ status: done | partial, at, rows, ranked, sent,
     created, held, skipped, failed }`. `partial` (a mail write failed) is
     retried on the next tick.

The admin page `/quan-tri` > Xếp hạng Mị lực shows sent / skipped / held, the
kill-switch toggle, and **Duyệt thưởng** for held rows only (it writes the same
`bxh_{period}_{uid}` mail, create-only, and marks the line `released`).

## Firestore rules that go with it (`firestore.rules`)

* `charm_board/{period}` (season meta, `endsAt`): signed-in read, admin write.
* Entry writes (create / update / delete) are refused once server time
  (`request.time`) is past `endsAt` + 5 minutes (`boardOpen`).
  **Missing meta doc, or a meta doc without `endsAt` = the period stays open**
  (fail-open, so the board does not stop before the function has ever run).
  The function creates the doc at its first tick; until then there is no end.
* `charm_board/{period}/review/{uid}`: admin only.
* `config/charmPayout`: admin writes `{ autoPayout: bool }`; anyone reads.
* `mails/bxh_*`: admin create only, never edited; a player cannot write any mail.

## First-deploy checklist (An)

1. Blaze plan on `tiem-hoa-som-mai`; Firebase CLI logged in as owner; Node 22 (runtime nodejs22: engines in functions/package.json and firebase.json).
2. Enable APIs once: Cloud Functions, Cloud Build, Cloud Scheduler, Eventarc,
   Artifact Registry, Cloud Run, Identity Toolkit (for the Auth lookup).
3. Add the `functions` block to `firebase.json` (below). It is absent on purpose
   so a normal `firebase deploy` cannot deploy this by accident.
4. `cd functions && npm install && npm test` (syncs `economy.json`, runs 64 tests).
5. Deploy the **rules first**: `firebase deploy --only firestore:rules`.
6. `firebase deploy --only functions --project tiem-hoa-som-mai`.
7. Check in Cloud Scheduler that `payoutCharmBoard` exists, run it once
   ("Force run"), then check Firestore: `charm_board/season-1` and
   `charm_board/season-2` exist with `endsAt` (season-1: 2026-11-09 00:00
   Vietnam time = `2026-11-08T17:00:00Z`).
8. Leave `config/charmPayout` alone (default = pay) or set `autoPayout: false`
   from `/quan-tri` to hold everything.
9. After each season: read `charm_board/{period}.payout` and the held list in
   `/quan-tri`.
10. A new season needs a new build: `leaderboard.periodKey` and `seasonStart` in
   `economy.json` are read by the app and the function; change both, release the
   app, then re-run `npm run sync` and redeploy the functions.

```json
"functions": [{
  "source": "functions",
  "codebase": "default",
  "predeploy": ["node functions/sync-economy.js"]
}]
```

`economy.json` is copied from `assets/data/economy.json` by `sync-economy.js`;
redeploy after every economy change that touches pets, stage multipliers, item
tiers or the reward table. `tu_cam.json` (the word list) is copied the same
way; redeploy after a change to `assets/data/tu_cam.json`.

## Permissions

* The functions run as the default compute service account, which already has
  Firestore access; it also needs **Firebase Authentication Viewer** (or
  `roles/firebaseauth.viewer`) for `getUsers`.
* The deployer needs `roles/cloudfunctions.admin`, `roles/iam.serviceAccountUser`
  and `roles/artifactregistry.writer` (Owner has all three).

## Cost and limits

The payout reads every board row and the save of each (one `getAll` per 100),
once per season, plus two small reads every 10 minutes. A board of a few
thousand players is well inside the free tier; it is not meant for hundreds of
thousands of rows in one run (540 s timeout).

## Tests

`npm test` (from `functions/`): `charm.test.js` (arithmetic, mirrors the Dart
test), `verify.test.js` (fix / log, default mode), `payout.test.js` (scheduler
against `fake_firestore.js`: grace, ranking, ties, drops, held, idempotency,
kill switch, partial failure, parity fixture). Rules: `tool/charm_season_rules_test.cjs`,
`tool/charm_board_rules_test.cjs`, `tool/mail_rules_test.cjs`,
`tool/gift_rules_test.cjs` (Firestore emulator, JDK 21).

# Pha lê top-up by bank transfer (SePay)

Code: `topup.js` (rules of the money), `sepay.js` (header checks, payload
readers), `topup_http.js` (the HTTP layer), `index.js` (binds them to secrets
and Cloud Functions). **Nothing here is deployed by the repo; An deploys.**

## Which SePay product is this?

SePay has two "tell my server about a payment" features:

| | Cổng thanh toán **IPN** | **Webhook** giao dịch ngân hàng |
|---|---|---|
| Dashboard asks for | IPN URL, Content Type, **Mã đơn vị**, **Secret Key** | Webhook URL, kiểu chứng thực (API Key / OAuth2 / không), Content-Type |
| Header SePay sends | `X-Secret-Key: <Secret Key>` | `Authorization: Apikey <API key>` (or `X-SePay-Signature`) |
| Fires when | a payer pays an order made through SePay's hosted checkout (`order_invoice_number` = our code) | **any** money arriving in the linked bank account whose content holds our code |
| Function here | `sepayIpn` | `sepayBankWebhook` |

The four fields An named (IPN URL, Content Type, Mã đơn vị, Secret Key) are
the **Cổng thanh toán IPN** screen, so `sepayIpn` is the endpoint for them.

**Important, please read:** the app shows its own VietQR (`qr.sepay.vn/img`
with our account, amount and `THSM...` content) instead of sending the player
to SePay's checkout page. A transfer made from that QR is a plain bank
transfer; SePay reports it through the **bank webhook**, not through the
Payment Gateway IPN. So for the screen as designed, **set up the bank webhook
(`sepayBankWebhook`)**. `sepayIpn` is ready and tested for the day orders are
created through SePay's checkout API instead (then `order_invoice_number` must
be the code our `phaleCreateOrder` made); until then the IPN screen can stay
empty. Both endpoints credit through the same code, so nothing else changes.

## The flow

1. App: `POST phaleCreateOrder {packId}` (Firebase ID token) -> an order doc
   `phale_orders/{code}` and a pointer `phale_pending/{uid}`. The pack
   (amount, Pha lê) is read from `economy.json` (`phaLeShop.packs`) on the
   server, never from the client. One open order per account: asking again
   returns the same order. It expires after 15 minutes (the app countdown).
   Needs `config/phaleShop.open == true` or it answers 503 `closed`.
2. The player pays the QR. The transfer content is the code
   (`THSM` + 10 characters from `A-HJ-NP-Z2-9`, `crypto.randomInt`, about 5e14
   combinations; it is also the order id).
3. SePay calls our endpoint. We check the header (constant-time compare, 401
   on mismatch, nothing is read from the body before that), then in ONE
   Firestore transaction: record `sepay_txns/{id}` (create-only: this is the
   idempotency key), mark the order `paid`, create the mail
   `mails/phale_{code}` and free the pointer. SePay's retries and two parallel
   calls cannot pay twice; if any write fails nothing lands and we answer 500
   so SePay retries.
4. App: `GET phaleOrderStatus?orderId=` (only reads the order doc and the
   clock; "Tôi đã chuyển" just calls this again). When it says `paid` the app
   claims the mail like any reward.

### Credit rules

- Pha lê = the pack whose price equals the **amount SePay reports**
  (`pack_50k` -> 550 ...). Paying the price of another pack pays that pack.
  The client sends nothing that decides money.
Hà Phương's rule: **time is never a cutoff.** If the money arrives with a
correct order code AND an amount equal to a pack, the Pha lê is credited, however
late the order expired and even if the order was cancelled.

| Case | Credited? | Result / what is recorded |
|---|---|---|
| Code = an order, amount = a pack, order pending | **yes** | `credited`, order `paid` |
| Same, but money came after expiry + grace (late) | **yes** | `credited`, order `late: true` (and `late: true` on the `sepay_txns` row) |
| Same, but the order was cancelled | **yes** | `credited`, order `afterCancel: true` (and on the txn row) |
| Same, order in `lech_goi` (an earlier wrong amount) | **yes** | `credited`, `statusBefore: lech_goi` |
| Code = an order, amount equals **no** pack | no | `lech_goi`, order `mismatch` with `receivedAmount`; admin resolves by hand. If the right amount arrives later it credits |
| No order has this code (or no code in the transfer) | no | `unmatched` row in `sepay_txns` for An |
| A **different** transaction on an order that is already paid | no | `duplicate_payment`: txn row + `duplicatePayment: true` and `extraTxnIds` on the order, admin refunds or decides |
| The same SePay transaction id again (retry, parallel) | no (once only) | `duplicate`: no-op, nothing written |

- The Pha lê is the pack whose price equals the **amount SePay reports**: paying
  another pack's price pays that pack (`orderedPackId` keeps what was asked).
- `late` means more than 2 minutes (`graceSeconds`) after `expiresAt`. The 2
  minutes only decide the flag, never whether to pay.
- **What the player sees** (texts approved by Nhất, in `topup.js` constants
  `MAIL_TITLE_LATE`, `MAIL_TITLE_DUPLICATE`, `MAIL_BODY_DUPLICATE` and, for the app,
  `PhaleText`). The flags `late` / `afterCancel` / `duplicatePayment` are for the
  admin: no text tells the player why money was late, and `phaleOrderStatus`
  does not return `late` or `afterCancel`.
  - On-time credit mail: "Nạp Pha lê" / "Cảm ơn bạn đã nạp ...đ. ... Mã đơn: ...".
  - Late or after-cancel credit mail `phale_{code}` (same gift, same id):
    title "Pha lê đã về ví của bạn", body "Tiền của đơn {mã đơn} về hơi muộn.
    Tiệm đã cộng {n} Pha lê cho bạn." ({n} written like 6.250).
  - Duplicate transfer: the status call returns `duplicatePayment: true`; the
    paid popup (kept polling while it is open) shows "Chuyển khoản trùng" /
    "Tiệm thấy hai lần chuyển cho cùng một đơn. Tiệm sẽ kiểm tra rồi báo bạn."
    (no refund promised). The Function also writes a **notice mail**
    `phale_dup_{code}_{txnId}` with the same text and **no gift** (`rewards.items:
    []`), created inside the same transaction as the `duplicate_payment` row. The
    txn row is create-only, so a SePay retry of the same transaction adds
    nothing: one notice per extra transaction. Players cannot create `phale_*`
    mails (rules, tested), so no mail type can be abused; a no-gift mail grants
    nothing even if someone "claimed" it.
- Why `duplicate_payment` is not credited: the first transaction already paid the
  order and the mail `phale_{code}` exists once per code. A second payment
  with the same code is most likely the player sending twice; paying it would
  need a second mail, and the player can ask for a refund. It is flagged so the
  admin sees it.
- A paid order always shows `paid` to the app, even when it had been shown as
  expired. While the order screen is open the app keeps asking, so a late
  payment appears there; if the screen was closed (or the order cancelled) the
  mail is simply waiting in the player's mailbox (Hộp thư).
- Admin lists to look at: orders with `late == true`, `afterCancel == true`,
  `duplicatePayment == true`, `status == 'lech_goi'`, and `sepay_txns` rows
  with `result in ('unmatched','duplicate_payment','lech_goi')`.
- Statuses: `pending | paid | expired | cancelled | lech_goi` (the app maps
  `lech_goi` to its `mismatch` screen). `expired` is shown by the clock for a
  pending order past `expiresAt`; `expired` and `cancelled` can become `paid`.
- `TRANSACTION_VOID` is only logged; a refund is never undone automatically.

### Why a mail, not the save blob

The balance lives inside the player's save (`users/{uid}`, written by the app).
Editing it from a function would race the app's own saves (last write wins, a
payment could vanish) and would not work while the app is closed. A mail is a
new document nobody else writes: it lands atomically with the order, waits
until the player opens the game, is claimed once (the claimed mark is keyed
by the mail id, so it cannot be claimed twice, even after a delete) and goes
through the same `grantRewards` path as every other Pha lê. Players cannot
create or edit mails (rules), and `phale_*` mails are never updated.

## Firestore (rules in `firestore.rules`)

| Doc | Written by | Readable by |
|---|---|---|
| `phale_orders/{code}`: uid (null after the player deleted the account), packId, amount, crystals, status, transferContent, bank, createdAt, expiresAt, sepayTxnId, paidAt, crystalsGranted, receivedAmount, late, afterCancel, statusBefore, duplicatePayment, extraTxnIds | Functions only | the owner (`get`), admin (`list`) |
| `phale_pending/{uid}`: open order pointer | Functions only | admin |
| `sepay_txns/{id}`: one row per SePay transaction (`ipn_<id>` / `bank_<id>`), result (credited, duplicate_payment, lech_goi, unmatched), late, afterCancel | Functions only | admin |
| `mails/phale_{code}`: the credit | Functions only | the target player |
| `config/phaleShop`: `{open: bool}` | admin | everyone |

Resolving a `lech_goi` order: look at `phale_orders/{code}` (receivedAmount,
sepayTxnId), decide, then either send a normal mail with the Pha lê from
`/quan-tri` -> Thư, or refund by bank. There is no screen for it yet.

## Secrets and settings (An, once, on your PC)

Project id `tiem-hoa-som-mai`, **2nd gen** functions, region
**`asia-southeast1`** (same as the leaderboard functions). Never put these in
the repo or in chat.

```
firebase functions:secrets:set SEPAY_SECRET_KEY --project tiem-hoa-som-mai
firebase functions:secrets:set SEPAY_API_KEY --project tiem-hoa-som-mai
firebase functions:secrets:set SEPAY_MERCHANT_ID --project tiem-hoa-som-mai
```

(each command asks for the value; paste it)

- `SEPAY_SECRET_KEY` = the **Secret Key** of the IPN screen. Checked against
  `X-Secret-Key`. It is also the HMAC key if you turn on SePay's signature.
- `SEPAY_API_KEY` = the API key you type in the bank-webhook screen
  (kiểu chứng thực "API Key"). Checked against `Authorization: Apikey ...`.
- `SEPAY_MERCHANT_ID` = the **Mã đơn vị**. Stored for later API calls; today's
  code does not read it (the checks are the two keys above).

Non-secret settings, in `functions/.env.tiem-hoa-som-mai` (create the file; it
is git-ignored with the other `.env*`):

```
SEPAY_BANK_NAME=Vietcombank
SEPAY_BANK_CODE=VCB
SEPAY_ACCOUNT_NO=<your account number>
SEPAY_ACCOUNT_NAME=<account holder>
SEPAY_CODE_PREFIX=THSM
```

In the SePay dashboard set the payment-code prefix to the same `THSM`
(Cấu hình công ty -> Cấu hình chung -> Cấu trúc mã thanh toán) so it also
fills the webhook `code` field; our code also finds it inside `content`.

## Endpoints and URLs

Deploy: `firebase deploy --only functions --project tiem-hoa-som-mai`
(or only these: `--only functions:sepayIpn,functions:sepayBankWebhook,functions:phaleCreateOrder,functions:phaleOrderStatus,functions:phaleCancelOrder`).

| Function | URL | Who calls it |
|---|---|---|
| `sepayBankWebhook` | `https://asia-southeast1-tiem-hoa-som-mai.cloudfunctions.net/sepayBankWebhook` | SePay **Webhooks**: Content-Type `application/json`, auth "API Key" |
| `sepayIpn` | `https://asia-southeast1-tiem-hoa-som-mai.cloudfunctions.net/sepayIpn` | SePay **Cổng thanh toán IPN**: Content Type `application/json` (not form) |
| `phaleCreateOrder`, `phaleOrderStatus`, `phaleCancelOrder` | same pattern | the app (Bearer ID token) |

(2nd-gen functions also have a `*.run.app` URL; either works. SePay needs the
public https URL, so the function is public; every call is checked by header.)

## First-deploy checklist (top-up)

1. Create the 3 secrets and the `.env` file above.
2. `cd functions && npm install && npm test` (all green).
3. `firebase deploy --only firestore:rules --project tiem-hoa-som-mai` (new
   rules: orders, pending, txns, `phale_*` mails, `config/phaleShop`).
4. Deploy the functions.
5. In SePay: add the bank webhook with the URL above, API-key auth, JSON.
6. Test with 10.000đ: `config/phaleShop` still closed -> app shows
   "Chưa mở bán". Set `config/phaleShop` = `{open:true}` (and
   `phaLeShop.open` in the app's `economy.json`), make an order from a test
   account, pay it, watch `sepay_txns` and the mail arrive.
7. Check `firebase functions:log --only sepayBankWebhook` for the line
   `sepay notification` (every authenticated call is logged; keys never are).

## Tests

`npm test` (fake Firestore, no emulator): `topup.test.js` covers order
creation (pack from the server table, unique code, one open order, expiry,
cancel), exact / other-pack / wrong amount, duplicate and parallel
notifications, late-after-grace, long-expired and cancelled orders (all credit,
flagged), unmatched codes, bad and missing secrets, HMAC,
void, a failing write (nothing half-lands) and that secrets never reach a log.
Rules: `tool/phale_rules_test.cjs` (emulator, 34 checks).

## Follow-up (not built)

Admin buttons in `/quan-tri` for the orders that need a human:

- **"Cộng Pha lê theo gói"** for `lech_goi` and `duplicate_payment`: pick the pack,
  write one credit mail `phale_{code}_manual` (or a normal gift mail) once, and
  mark the order as resolved by whom and when.
- **"Đánh dấu đã hoàn tiền"** for `lech_goi` and `duplicate_payment`: after the
  admin refunds by bank, mark the order/txn as refunded so it leaves the list.

Until then An reads `phale_orders` / `sepay_txns` in the Firebase console and
sends a normal mail from `/quan-tri` -> Thư.

## Account deletion (`deleteAccount`)

Callable (v2, `asia-southeast1`, ID token required). Logic and tests:
`delete_account.js`, `delete_account.test.js`. The app button is in Cài đặt,
"Xóa tài khoản và dữ liệu". It only ever touches `request.auth.uid`.

Deploy later (not done by this change): `firebase deploy --only functions:deleteAccount`.
It also needs the redeploy of the player top-up functions (`verifyIdToken(token, true)`
now refuses the ID token of a deleted user) and of the three SePay functions
(`topup.js` handles an order with no uid): `firebase deploy --only functions`.

| Data | What happens |
|---|---|
| `users/{uid}` and every sub-collection (`seat`, `mailState`, `welfare`, `redeemed`) | deleted (save, Pha lê, xu, items, pets, pending `grant` / `gift`) |
| `profiles/{uid}` (name, email, shop name) | deleted |
| `player_avatars/{uid}`, Storage `users/{uid}/avatar.jpg` | deleted |
| `shop_names/*` with this uid | deleted |
| `charm_board/{season}/entries/{uid}` and `.../review/{uid}`, every season (also a season with no meta doc) | deleted |
| `notice_replies` with this uid (góp ý, answers), Storage `reply_photos/{uid}/` | deleted |
| `mails` with `target == uid` (Hộp thư, season rewards `bxh_*`, top-up credit `phale_*`) | deleted |
| `admins/{uid}` | deleted |
| `phale_pending/{uid}` | deleted |
| `phale_orders/*` and `sepay_txns/*` with this uid | KEPT for accounting, `uid` set to null, `anonymizedAt` added. Kept: order code (doc id), pack, amount, Pha lê, status, times, bank transaction id |
| `supporters/*` with this uid | KEPT as an anonymous row: amount and date only (`name` "Ẩn danh", message, avatar, uid removed, `visible` false); `supporter_private/{id}` (phone) and the row's Storage photo deleted |
| `giftcodes/*` single-use with `usedBy == uid` | KEPT as used, `usedBy` set to `deleted` (the code cannot be redeemed again) |
| Firebase Auth user | deleted LAST, only when every step above worked |

Blocked, nothing touched, `failed-precondition` / `order-pending`: the account has a
top-up order awaiting payment, or paid or cancelled in the last
`RECENT_ORDER_MINUTES` (10), so a transfer that is still on its way is not lost.
A pending order counts until 10 minutes after its expiry.

A step that fails makes the call fail with `internal` / `partial` and leaves the Auth
user, so the app offers "Thử lại"; every step is idempotent. Logs hold step names and
counts only (no uid, email, name or order code).

A transfer that arrives for an anonymized order (SePay `topup.handlePayment`): result
`orphan`, nothing credited, no mail, `sepay_txns/{id}` with `result: 'orphan'` and
`phale_orders/{code}.orphanPayment = true`, plus a `warn` log "the admin must look at
it". The admin refunds by hand.

Not covered: Firebase / Google backups and logs (they are not used to restore a
deleted account); an ID token already issued stays valid for Firestore rules for up to
an hour after the deletion (the app signs out at once; a stale second tab could
re-create `users/{uid}` in that hour).

## Pha lê wallet and Vòng quay tuần (`wallet.js`, `gacha.js`)

`wallets/{uid}` is written only by these callables (rules: the owner reads,
nobody writes). It holds the Pha lê balance every spend is checked against,
Thẻ gacha per Sơn Hải pot (`cards`, never expire), the pity counter per pot
(`pity: {potId: {n, week}}`, reset at the start of each rotation week unless
`gacha.pityCarryOver` is true; the old count comes back as `resetFrom`), the
xu cards bought today (`xuCards: {day, n}`, VN real day), and a ledger
(`wallets/{uid}/ledger`). The first call seeds the wallet once from
`users/{uid}.progress.phaLe`; after that the save's `phaLe` is only a copy.

| callable | does |
|---|---|
| `walletSync` | seeds / reads the wallet, this week's pot, prices |
| `walletClaimMail` | claims a mail with Pha lê or Thẻ gacha (mark + credit in one transaction); gift cards go to the pot of the week the mail arrived (`gacha.giftTicketPotBy`) |
| `walletEarn` | Pha lê the app grants itself, checked: `login` (welfare doc, once per VN day), `ad` (daily cap), `collection`, `giftcode`, `adminGift`, `resale` |
| `phaleBuy` | a Pha lê pot / pet / pet item, price from economy.json |
| `phaleExchange` | Pha lê → xu packs |
| `gachaBuyCards` | cards of THIS week's pot: Pha lê (taken here) or xu (price by game day; the app takes the xu; `gacha.ticketPrice.maxCoinTicketsPerDay` per VN day, 0/null = unlimited) |
| `gachaSpin` | 1–10 cards of this week's pot, odds `gacha.table_permyriad`, pity `gacha.pityAt`, an owned pot pays `ifOwned.coins`; rewards in mail `gacha_{uid}_{n}` |

Week = `gacha.rotationStart` (a Monday, 0h VN) + 7 days × index, pot
`weeklyRotation[index % 12]`. Mails with Pha lê written by the server
(`phale_*`, `phale_iap_*`, `bxh_*` with Pha lê) carry `walletClaim: true`, and
the rules refuse the app's own claim mark on them. The other numbers come from
economy.json too: `phaLeFree` (ad Pha lê, ads per day), `phaLeExchange`,
`loginRewards` (used while config/loginRewards is missing or old).

First wallet (seed): Pha lê = min(save's phaLe, server-recorded top-ups +
`phaLeMigration.extraGiftAllowance` + `freePerDayAllowance` × whole days since
the Firebase Auth account was created; unknown creation time = 0 days, the
save's joinedAt is not trusted). Top-ups = paid `phale_orders`
(crystalsGranted) + App Store `phale_iap` rows not refunded. Anything above
the cap is NOT credited; it is kept as `seedExcess` (with `savedPhaLe`,
`seedCap`, `seedToppedUp`, `seedAccountDays`) on wallets/{uid} for An to review:

    db.collection('wallets').where('seedExcess', '>', 0)

    firebase deploy --only firestore:rules,functions:walletSync,functions:walletClaimMail,functions:walletEarn,functions:phaleBuy,functions:phaleExchange,functions:gachaBuyCards,functions:gachaSpin,functions:phaleApplePurchase,functions:appleNotifications,functions:sepayIpn,functions:sepayBankWebhook,functions:payoutCharmBoard,functions:deleteAccount

### Anti-cheat (anti_cheat.js, save_guard.js)

Thresholds: `assets/data/nguong_chong_hack.json` (Hà Phương), copied next to
the functions by sync-economy.js. `cheat_flags/{uid}` (server only) marks an
account: off Mị lực and Đánh giá, no season reward, NOT locked. Set by
`guardSave` (xu gain over maxCoinsPerGameDay per game day + server-known xu,
a game day over 60 reviews / 300 stars: the save is reverted only if the
previous save passes the same checks) and by the
rating ingest (ratingSuspicion: >= 7 game days, >= 200 reviews, >= 95% five
stars; a day > 60 reviews or < 200 s). Clear a false flag by deleting
`cheat_flags/{uid}`. Mị lực counts only pets / pet items / pots the server
sold or gave (charm.js serverOwned); xu-bought ones count 0.

`guardSave` loop hotfix (2026-11-05): two invalid saves must never be
restored back and forth. If neither save passes, flag the account and leave
its current progress untouched for admin review. Rejected saves do not
write `save_guard/{uid}`. Metadata-only writes are skipped; stale events
cannot overwrite newer progress. Checking the live progress, updating the
accepted checkpoint, flagging and restoring use a Firestore transaction.
Existing flags are preserved, and a flagged account still gets checked.

Validation: `npm test` in `functions/` (345 tests passed, including the
two-invalid-save loop, duplicate/stale events and valid rollback).
For containment followed by deployment, use the helper from the repository
root. Its default mode only reads the deployed function metadata:

```powershell
powershell -NoProfile -File tool/repair_guard_save.ps1
# Once billing is active, test -> remove old guardSave -> verify absent -> deploy:
powershell -NoProfile -File tool/repair_guard_save.ps1 -Apply
```

Runtime verified on 2026-11-05 at 22:34 VN time: `guardSave` is ACTIVE,
revision `guardsave-00003-nax`, source hash
`45fa9d452fcbe62f6de78128b02d3ea1050ce443`. Eventarc trigger
`guardsave-553848` targets this function and matches `users/{uid}` writes.
After the initial deployment the service returned HTTP 429 before reaching
the handler, despite passing its startup check. A temporary minimum of one
instance and subsequent restoration to zero refreshed the function's managed
Cloud Run revision. The exact platform cause of the scaling failure was not
established; increasing the quota or permanent minimum was not required.
Final configuration: min instances 0, max instances 10, CPU 0.1666.

Verification window 22:32-22:34 VN: all 17 request logs returned HTTP 200,
with no warnings, errors or save-guard rejections. Four real `save_guard`
checkpoints were accepted during this window. A separate no-progress probe
document was created and deleted to test Firestore-to-Eventarc delivery;
its deletion was verified with HTTP 404. No player saves were edited by the
diagnostic probe. Continue monitoring real saves and subsequent usage costs;
a successful deployment/startup alone is insufficient evidence of recovery.

The helper never changes billing settings or player data. It verifies actual
removal (the CLI can exit 0 even when deletion failed), deploys only the patched
function, and verifies ACTIVE state and a hash different from the known looping
source. An identical patched hash is allowed when retrying a failed deployment.
If billing is disabled, Google may reject both deployment and removal with
HTTP 403; billing suspension alone does not permanently disable the old code.
If deployment fails after removal, anti-cheat remains unavailable until
restored. Re-run the helper to restore it. Check the `guardsave` revision and
logs after deployment. Do not clear player flags or alter saves just to deploy
this fix.

`coinBuy` (wallet.js): xu pets and pet items are bought on the server (price
off `save_guard/{uid}.money` + a fixed one-game-day headroom (tier by the
checked save's day; the app's game day is not read; checked save older than
1 real day -> `stale-save`), recorded in
`wallets/{uid}.coinItems`), so Mị lực can count them. Xu bought before it:
one-time `wallets/{uid}.coinBackfill` from the save, capped by Hà Phương's
`charm.coinOnlyMax` (20 pet + 45 items). Pet food and xu pots stay local.
