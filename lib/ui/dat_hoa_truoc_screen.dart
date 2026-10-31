import 'dart:async';

import 'package:flutter/material.dart';

import '../data/dat_hoa_truoc.dart';
import '../logic/dat_hoa_truoc.dart';
import '../logic/delivery.dart';
import '../logic/price_format.dart';
import '../logic/shop_session.dart';
import '../save/game_state.dart';
import 'art.dart';
import 'common.dart';

/// "Đơn hẹn giao" (spec dat_hoa_truoc.md). Words: Nhất's
/// dat_hoa_truoc_vi.json; numbers: the server's answer.
abstract final class DhtColors {
  /// Spec "tiêu đề navy" (no hex given in the spec).
  static const navy = Color(0xFF1F3A5F);
  static const coral = Color(0xFFE26D5A);
  static const green = Color(0xFF3F7F52);
  static const yellow = Color(0xFFF2B544);
  static const cream = Color(0xFFFFF6E3);
  static const orange = Color(0xFFE8893A);
  static const grey = Color(0xFFC4B4AC);
  static const ink = Color(0xFF4A3B36);
  static const inkSoft = Color(0xFF8A7670);
}

/// 48dp "Đơn hẹn" next to Season Pass, red 10dp dot (spec "Lối vào").
class DhtButton extends StatelessWidget {
  const DhtButton({super.key, required this.session});

  static const size = 48.0;

  final ShopSession session;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([session.dht, session]),
      builder: (context, _) {
        if (!session.dhtEntryVisible) return const SizedBox.shrink();
        final label = session.dhtText.t('dht_entry_button');
        return GestureDetector(
          key: const Key('dht-button'),
          behavior: HitTestBehavior.opaque,
          onTap: session.openDht,
          child: Semantics(
            button: true,
            label: label,
            child: SizedBox.square(
              dimension: size,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: DhtColors.coral, width: 2),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 20,
                            color: DhtColors.coral,
                          ),
                          Text(
                            label,
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 9,
                              height: 1.1,
                              fontWeight: FontWeight.w700,
                              color: DhtColors.navy,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (session.dhtDot)
                    Positioned(
                      right: 0,
                      top: 0,
                      child: Container(
                        key: const Key('dht-dot'),
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: DhtColors.coral,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

String _hh(int h) => '$h:00';

class DhtScreen extends StatefulWidget {
  const DhtScreen({super.key, required this.session});

  final ShopSession session;

  @override
  State<DhtScreen> createState() => _DhtScreenState();
}

class _DhtScreenState extends State<DhtScreen> {
  int _tab = 0;
  int? _expanded;
  String? _hint;
  Timer? _toastTimer;
  Timer? _tick;

  ShopSession get s => widget.session;
  DhtText get t => s.dhtText;

  @override
  void initState() {
    super.initState();
    s.dht.addListener(_onDht);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    s.dht.removeListener(_onDht);
    _toastTimer?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  void _onDht() {
    if (s.dht.doneCoins != null) {
      _toastTimer?.cancel();
      _toastTimer = Timer(const Duration(seconds: 2), s.dht.clearDone);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([s.dht, s]),
      builder: (context, _) => Material(
        color: DhtColors.cream,
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  _header(),
                  _tabs(),
                  Expanded(child: _body()),
                  if (_tab == 0) _footer(),
                ],
              ),
              if (s.dht.doneCoins != null) _toast(s.dht.doneCoins!),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final v = s.dht.view;
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          SizedBox.square(
            dimension: 48,
            child: IconButton(
              key: const Key('dht-back'),
              onPressed: s.closeDht,
              icon: const Icon(Icons.arrow_back_rounded),
              color: DhtColors.navy,
            ),
          ),
          Expanded(
            child: Text(
              t.t('dht_title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: DhtColors.navy,
              ),
            ),
          ),
          if (v != null)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                t.t('dht_count', {
                  'so_don': v.waiting.length,
                  'so_don_toi_da': v.maxActive,
                }),
                key: const Key('dht-count'),
                style: const TextStyle(fontSize: 14, color: DhtColors.navy),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tabs() {
    Widget tab(int i, String key) => Expanded(
      child: InkWell(
        key: Key('dht-tab-$i'),
        onTap: () => setState(() => _tab = i),
        child: SizedBox(
          height: 48,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                t.t(key),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _tab == i ? DhtColors.green : DhtColors.inkSoft,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                height: 3,
                color: _tab == i ? DhtColors.green : Colors.transparent,
              ),
            ],
          ),
        ),
      ),
    );
    return Row(
      children: [tab(0, 'dht_tab_waiting'), tab(1, 'dht_tab_delivered')],
    );
  }

  Widget _body() {
    final c = s.dht;
    switch (c.phase) {
      case DhtPhase.loading:
      case DhtPhase.idle:
        return ListView(
          key: const Key('dht-loading'),
          padding: const EdgeInsets.all(12),
          children: [
            for (var i = 0; i < 3; i++)
              Container(
                height: 64,
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            Center(child: Text(t.t('dht_loading'))),
          ],
        );
      case DhtPhase.error:
        return Center(
          key: const Key('dht-error'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 48,
                color: DhtColors.inkSoft,
              ),
              const SizedBox(height: 8),
              Text(t.t('dht_error')),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: FilledButton(
                  key: const Key('dht-retry'),
                  style: FilledButton.styleFrom(
                    backgroundColor: DhtColors.coral,
                  ),
                  onPressed: c.retry,
                  child: Text(t.t('dht_btn_retry')),
                ),
              ),
            ],
          ),
        );
      case DhtPhase.locked:
        final cfg = s.e.datHoaTruoc;
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              c.intro
                  ? '${t.t('dht_intro_title')}\n${t.t('dht_intro_body')}'
                  : t.t('dht_locked', {'hang': cfg?.minShopRank ?? ''}),
              textAlign: TextAlign.center,
            ),
          ),
        );
      case DhtPhase.ready:
        final v = c.view!;
        final list = _tab == 0 ? v.waiting : v.finished;
        if (list.isEmpty) {
          return Center(
            key: const Key('dht-empty'),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.shopping_basket_outlined,
                    size: 96,
                    color: DhtColors.grey,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    t.t(_tab == 0 ? 'dht_empty' : 'dht_empty_delivered'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: DhtColors.inkSoft),
                  ),
                ],
              ),
            ),
          );
        }
        final sorted = [...list]
          ..sort((a, b) {
            final d = a.dueDay.compareTo(b.dueDay);
            if (d != 0) return d;
            return s.e.datHoaTruoc!
                .window(a.window)
                .fromHour
                .compareTo(s.e.datHoaTruoc!.window(b.window).fromHour);
          });
        return ListView(
          key: const Key('dht-list'),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          children: [
            if (_hint != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _hint!,
                  key: const Key('dht-hint'),
                  style: const TextStyle(color: DhtColors.coral),
                ),
              ),
            for (final o in sorted) _card(o),
          ],
        );
    }
  }

  Widget _footer() {
    final v = s.dht.view;
    if (v == null || s.dht.phase != DhtPhase.ready) return const SizedBox();
    if (v.slotsLeft <= 0 || v.offers.isEmpty) return const SizedBox();
    if (!v.canAcceptMore) {
      return SizedBox(
        height: 64,
        child: Center(
          child: Text(
            t.t('dht_full'),
            key: const Key('dht-full'),
            style: const TextStyle(color: DhtColors.inkSoft),
          ),
        ),
      );
    }
    return SizedBox(
      height: 64,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: SizedBox(
          width: double.infinity,
          height: 48,
          child: FilledButton(
            key: const Key('dht-new'),
            style: FilledButton.styleFrom(backgroundColor: DhtColors.coral),
            onPressed: s.dht.busy ? null : () => _offerDialog(v.offers.first),
            child: Text(
              t.t('dht_btn_new'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }

  String _when(DhtWindow w) => '${_hh(w.fromHour)}–${_hh(w.toHour)}';

  Future<void> _offerDialog(DhtOffer offer) async {
    final cfg = s.e.datHoaTruoc!;
    final req = dhtRequest(s.e, owned: s.owned, offer: offer);
    final deposit = dhtDeposit(s.e, cfg, dhtRequestPrice(s.e, req));
    final who = dhtCustomer(s, offer.seed);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('dht-accept-dialog'),
        title: Text(t.t('dht_accept_title')),
        content: Text(
          t.t('dht_accept_body', {
            'ten': who.$1,
            'so_luong': offer.stems,
            'gio_hen': _when(cfg.window(offer.window)),
            'ngay_hen': offer.dueDay,
            'tien_coc': coinFull(deposit),
          }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.t('dht_accept_cancel')),
          ),
          FilledButton(
            key: const Key('dht-accept-ok'),
            style: FilledButton.styleFrom(backgroundColor: DhtColors.coral),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t.t('dht_accept_ok')),
          ),
        ],
      ),
    );
    if (ok == true) await s.dhtAccept(offer);
  }

  Future<void> _cancelDialog(DhtOrder o) async {
    final cfg = s.e.datHoaTruoc!;
    final v = s.dht.view!;
    final free = o.dueDay - v.day >= cfg.freeCancelBeforeDays;
    final penalty =
        ((o.price * cfg.lateCancelPenaltyFraction) / 1000).round() * 1000;
    final limit = v.cancelsLeft <= 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('dht-cancel-dialog'),
        title: Text(t.t('dht_cancel_title')),
        content: Text(
          limit
              ? t.t('dht_cancel_limit')
              : '${free ? t.t('dht_cancel_body_free', {'tien_coc': coinFull(o.deposit)}) : t.t('dht_cancel_body_late', {'tien_coc': coinFull(o.deposit), 'tien_phat': coinFull(penalty)})}\n\n${t.t('dht_cancel_left', {'n': v.cancelsLeft})}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.t('dht_cancel_keep')),
          ),
          if (!limit)
            FilledButton(
              key: const Key('dht-cancel-ok'),
              style: FilledButton.styleFrom(backgroundColor: DhtColors.coral),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t.t('dht_cancel_ok')),
            ),
        ],
      ),
    );
    if (ok == true) await s.dhtCancel(o);
  }

  Future<void> _removeDialog(DhtOrder o) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.t('dht_remove_title')),
        content: Text(t.t('dht_remove_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.t('dht_remove_keep')),
          ),
          FilledButton(
            key: const Key('dht-remove-ok'),
            style: FilledButton.styleFrom(backgroundColor: DhtColors.coral),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t.t('dht_remove_ok')),
          ),
        ],
      ),
    );
    if (ok == true) await s.dht.remove(o.id);
  }

  Widget _card(DhtOrder o) {
    final cfg = s.e.datHoaTruoc!;
    final w = cfg.window(o.window);
    final who = dhtCustomer(s, o.seed);
    final today = o.dueDay == s.state.day;
    final online = s.dhtOnline(o.id);
    final hour = dhtHourNow(s);
    final open = s.state.phase == DayPhase.open;
    final st = _state(o, online, today, open, hour, w, cfg);
    final expanded = _expanded == o.id;
    final req = o.request;
    final flowers = req == null
        ? const <MapEntry<String, int>>[]
        : req.stems.entries.toList();
    final dim = o.status == DhtStatus.missed;
    return Opacity(
      opacity: dim ? 0.5 : 1,
      child: GestureDetector(
        key: Key('dht-card-${o.id}'),
        onTap: () => setState(() => _expanded = expanded ? null : o.id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          constraints: BoxConstraints(minHeight: expanded ? 120 : 64),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: st.border,
              width: st.border == DhtColors.yellow ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClipOval(
                    child: ArtImage(
                      Art.customer(who.$2),
                      size: 40,
                      fallback: const CircleAvatar(
                        radius: 20,
                        child: Icon(Icons.person),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.t('dht_card_title', {'ten': who.$1}),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: DhtColors.ink,
                          ),
                        ),
                        Text(
                          '${t.t('dht_card_day', {'ngay_hen': o.dueDay})} · ${t.t('${'dht_window_'}${w.id}')} · ${t.t('dht_card_time', {'gio_hen': _when(w)})}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: DhtColors.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (today && o.status == DhtStatus.waiting && open)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Row(
                        children: [
                          Icon(
                            Icons.timer_outlined,
                            size: 16,
                            color: hour > w.toHour
                                ? DhtColors.coral
                                : DhtColors.inkSoft,
                          ),
                          Text(
                            t.t('dht_card_countdown', {
                              'so_phut': ((w.toHour - hour) * 60)
                                  .clamp(0, 9999)
                                  .round(),
                            }),
                            key: Key('dht-countdown-${o.id}'),
                            style: TextStyle(
                              fontSize: 12,
                              color: hour > w.toHour
                                  ? DhtColors.coral
                                  : DhtColors.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (final f in flowers.take(3))
                    Container(
                      width: 48,
                      height: 48,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: BoxDecoration(
                        color: DhtColors.cream,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Stack(
                        children: [
                          Center(
                            child: FlowerIcon(flowerId: f.key, radius: 14),
                          ),
                          Positioned(
                            right: 2,
                            bottom: 0,
                            child: Text(
                              t.t('dht_card_qty', {'so_luong': f.value}),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (flowers.length > 3)
                    Text(t.t('dht_card_more', {'n': flowers.length - 3})),
                  const Spacer(),
                  if (st.action != null) st.action!,
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (st.badge != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: st.badgeColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        st.badge!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  Text(
                    st.label,
                    key: Key('dht-state-${o.id}'),
                    style: TextStyle(fontSize: 12, color: st.labelColor),
                  ),
                  if (o.status == DhtStatus.waiting)
                    Text(
                      t.t('dht_deposit_label', {
                        'tien_coc': coinFull(o.deposit),
                      }),
                      style: const TextStyle(
                        fontSize: 12,
                        color: DhtColors.inkSoft,
                      ),
                    ),
                ],
              ),
              if (st.hint != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    st.hint!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: DhtColors.inkSoft,
                    ),
                  ),
                ),
              if (st.progress)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: const LinearProgressIndicator(
                      minHeight: 8,
                      color: DhtColors.green,
                      backgroundColor: DhtColors.cream,
                    ),
                  ),
                ),
              if (expanded &&
                  o.status == DhtStatus.waiting &&
                  online?.status != OrderStatus.dispatched)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: Key('dht-cancel-${o.id}'),
                    onPressed: () => _cancelDialog(o),
                    child: Text(
                      t.t('dht_cancel'),
                      style: const TextStyle(color: DhtColors.coral),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _btn(String key, String label, Color c, VoidCallback? onTap) =>
      SizedBox(
        height: 48,
        child: FilledButton(
          key: Key(key),
          style: FilledButton.styleFrom(
            backgroundColor: c,
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          onPressed: onTap,
          child: Text(label),
        ),
      );

  _CardState _state(
    DhtOrder o,
    OnlineOrder? online,
    bool today,
    bool open,
    double hour,
    DhtWindow w,
    DhtConfig cfg,
  ) {
    switch (o.status) {
      case DhtStatus.delivered:
      case DhtStatus.late:
        return _CardState(
          label: t.t('dht_state_da_giao'),
          labelColor: DhtColors.green,
          badge: o.status == DhtStatus.late ? t.t('dht_late') : null,
          badgeColor: DhtColors.coral,
          action: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle, color: DhtColors.green),
              Text(
                t.t('dht_delivered_reward', {'coinsPaid': coinFull(o.paid)}),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        );
      case DhtStatus.missed:
        return _CardState(
          label: t.t('dht_state_het_han'),
          hint: t.t('dht_missed_hint'),
          action: _btn(
            'dht-remove-${o.id}',
            t.t('dht_btn_remove'),
            DhtColors.grey,
            () => _removeDialog(o),
          ),
        );
      case DhtStatus.cancelled:
        return _CardState(
          label: t.t('dht_cancel'),
          action: _btn(
            'dht-remove-${o.id}',
            t.t('dht_btn_remove'),
            DhtColors.grey,
            () => _removeDialog(o),
          ),
        );
      case DhtStatus.customerCancelled:
        return _CardState(
          label: t.t('dht_customer_cancel', {
            'ten': dhtCustomer(s, o.seed).$1,
            'tien_coc': coinFull(o.deposit),
          }),
          action: _btn(
            'dht-remove-${o.id}',
            t.t('dht_btn_remove'),
            DhtColors.grey,
            () => _removeDialog(o),
          ),
        );
      case DhtStatus.waiting:
        break;
    }
    final prepareOk =
        today &&
        online != null &&
        online.status == OrderStatus.accepted &&
        (s.state.phase == DayPhase.preparing || open);
    final late = today && open && hour > w.toHour;
    final beyond = today && open && hour > w.toHour + cfg.graceHours;
    final lateBadge = late ? t.t('dht_late') : null;
    final lateColor = beyond ? DhtColors.coral : DhtColors.orange;
    final lateHint = beyond
        ? t.t('dht_late_beyond_hint', {
            'phan_tram': (cfg.lateBeyondPayFactor * 100).round(),
          })
        : late
        ? t.t('dht_late_grace_hint')
        : null;
    if (online != null && s.tableOrder == online) {
      return _CardState(
        label: t.t('dht_state_dang_chuan_bi'),
        progress: true,
        badge: lateBadge,
        badgeColor: lateColor,
        hint: lateHint,
        action: _btn(
          'dht-act-${o.id}',
          t.t('dht_btn_prepare'),
          DhtColors.green,
          null,
        ),
      );
    }
    if (online != null &&
        (online.status == OrderStatus.packed ||
            online.status == OrderStatus.dispatched)) {
      final sent =
          online.dhtReleased || online.status == OrderStatus.dispatched;
      final early = dhtTooEarly(s, o);
      return _CardState(
        label: t.t('dht_state_san_sang'),
        labelColor: DhtColors.ink,
        border: DhtColors.yellow,
        badge: lateBadge,
        badgeColor: lateColor,
        hint: lateHint,
        action: _btn(
          'dht-act-${o.id}',
          t.t('dht_btn_deliver'),
          DhtColors.coral,
          sent || !open
              ? null
              : () {
                  if (early) {
                    setState(() => _hint = t.t('dht_too_early'));
                    return;
                  }
                  setState(() => _hint = null);
                  s.dhtDeliver(o);
                },
        ),
      );
    }
    return _CardState(
      label: t.t('dht_state_cho_chuan_bi'),
      badge: lateBadge,
      badgeColor: lateColor,
      hint: lateHint,
      action: _btn(
        'dht-act-${o.id}',
        t.t('dht_btn_prepare'),
        DhtColors.green,
        prepareOk ? () => s.dhtPrepare(o.id) : null,
      ),
    );
  }

  Widget _toast(int coins) => Positioned(
    left: 0,
    right: 0,
    bottom: 80,
    child: Center(
      child: Container(
        key: const Key('dht-toast'),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: DhtColors.navy,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          t.t('dht_done_toast', {'coinsPaid': coinFull(coins)}),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}

class _CardState {
  const _CardState({
    required this.label,
    this.labelColor = DhtColors.inkSoft,
    this.border = DhtColors.grey,
    this.badge,
    this.badgeColor = DhtColors.orange,
    this.hint,
    this.action,
    this.progress = false,
  });

  final String label;
  final Color labelColor;
  final Color border;
  final String? badge;
  final Color badgeColor;
  final String? hint;
  final Widget? action;
  final bool progress;
}
