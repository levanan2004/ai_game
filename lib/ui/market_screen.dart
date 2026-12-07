import 'package:flutter/material.dart';

import '../data/economy.dart';
import '../logic/format.dart';
import '../logic/platform_flags.dart';
import '../logic/play_analytics.dart';
import '../logic/rewarded_ad.dart';
import '../logic/shop_session.dart';
import '../theme/tokens.dart';
import 'art.dart';
import 'common.dart';
import 'weather_view.dart';
import 'frame_metrics.dart';
import 'gio_cao_diem_text.dart';
import 'market_board.dart';
import 'paint.dart';
import 'popups.dart';
import 'tutorial_overlay.dart';

/// Chợ hoa buổi sáng (spec_cho_va_tong_ket.md §1).
class MarketScreen extends StatefulWidget {
  const MarketScreen({super.key, required this.session});

  final ShopSession session;

  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  bool _scrolled = false;
  bool _board = false;

  ShopSession get session => widget.session;

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    final next = n.metrics.pixels > 0.5;
    if (next != _scrolled) setState(() => _scrolled = next);
    return false;
  }

  /// Credit banner (the only banner left; the holiday note became the
  /// poster from spec_popup_va_mo_dau.md §4).
  /// TODO(Phú): credit banner copy is not in a spec.
  String? _banner() {
    final s = session;
    if (!s.onCredit) return null;
    return 'Đang mua chịu, tối đa ${formatK(s.e.minMarketBudget)}';
  }

  @override
  Widget build(BuildContext context) {
    final s = session;
    final e = s.e;
    final banner = _banner();
    final poster = s.posterHoliday;
    final metrics = FrameMetrics.maybeOf(context);
    // The market paints from the window edge, so the status bar sits in the
    // green header and the gesture bar sits in the white footer.
    final edgeTop = metrics?.edgeTop ?? 0;
    final edgeBottom = metrics?.edgeBottom ?? 0;
    // cho_hoa_bg.png is 1080×360, so the full strip at width 360 is 120 tall.
    // 8 px of it tucks under the 56 px header.
    final photoTop = 48.0 + edgeTop;
    const photoH = 120.0;
    final posterTop = photoTop + photoH + 8;
    final bannerTop = poster == null ? photoTop + photoH : posterTop + 84 + 8;
    // Market card (Phú 25/10): 56 tall under the poster / banner.
    final cardTop = bannerTop + (banner == null ? 0 : 46) + 8;
    final listTop = cardTop + 56;
    final unlocked = [
      for (final f in e.flowers)
        if (s.owned.contains(f.id)) f,
    ];
    final locked = [
      for (final f in e.flowers)
        if (!s.owned.contains(f.id) && f.unlockCost > 0) f,
    ];
    final empty = s.cart.isEmpty;
    final headerH = listTop - photoTop;
    return OpaqueScreen(
      color: AppColors.bgBase,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: photoTop,
            width: 360,
            bottom: 84 + edgeBottom,
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: ListView.separated(
                padding: EdgeInsets.fromLTRB(12, headerH, 12, 12),
                itemCount:
                    unlocked.length + (locked.isEmpty ? 0 : 1 + locked.length),
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  if (i < unlocked.length) {
                    return _FlowerRow(session: s, flower: unlocked[i]);
                  }
                  final j = i - unlocked.length;
                  if (j == 0) return const _SoonHeader();
                  return _LockedRow(session: s, flower: locked[j - 1]);
                },
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: photoTop,
            width: 360,
            height: photoH,
            child: Image.asset(
              Art.scene('cho_hoa_bg'),
              width: 360,
              height: photoH,
              fit: BoxFit.cover,
              alignment: Alignment.center,
            ),
          ),
          if (listTop > photoTop + photoH)
            Positioned(
              left: 0,
              top: photoTop + photoH,
              width: 360,
              height: listTop - (photoTop + photoH),
              child: const ColoredBox(color: AppColors.bgBase),
            ),
          Positioned(
            left: 0,
            top: photoTop,
            width: 360,
            height: headerH,
            child: const Listener(
              behavior: HitTestBehavior.opaque,
              child: SizedBox.expand(),
            ),
          ),
          if (_scrolled)
            Positioned(
              left: 0,
              top: listTop,
              width: 360,
              height: 4,
              child: const ColoredBox(color: AppColors.surfaceBorderStrong),
            ),
          Positioned(
            left: 0,
            top: 0,
            child: TopBar(
              session: s,
              showRating: false,
              dayLabel: '${dayName(s)} · Sáng',
              money: s.state.money - s.cartTotal,
              extraTop: edgeTop,
            ),
          ),
          Positioned(
            right: 12,
            top: 56 + edgeTop,
            child: GestureDetector(
              key: const Key('market-garden'),
              onTap: s.gardenUnlocked
                  ? s.openGarden
                  : () => showTapHint(
                      context,
                      'Mở vào ngày ${s.e.gardenOpenDay}',
                    ),
              behavior: HitTestBehavior.opaque,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: AppColors.primaryPressed,
                    width: AppBorder.thin,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    'Vườn',
                    style: AppText.caption(
                      size: 13,
                      weight: 800,
                      color: AppColors.primaryPressed,
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Thời tiết board: today's forecast (thoi_tiet_block, Nhất v15).
          Positioned(
            right: 12,
            top: 56 + edgeTop + 30,
            child: WeatherForecastChip(session: s),
          ),
          Positioned(
            left: 16,
            top: 56 + edgeTop,
            width: 250,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.bgBase.withValues(alpha: 0.86),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Text(
                  'Chợ hoa buổi sáng',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.title(size: 22, weight: 800),
                ),
              ),
            ),
          ),
          if (poster == null)
            Positioned(
              left: 16,
              top: 96 + edgeTop,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.bgBase.withValues(alpha: 0.86),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  child: Text(
                    'Mua hoa theo bó. Hoa tươi được vài ngày, hết hạn là héo.',
                    style: AppText.caption(size: 11),
                  ),
                ),
              ),
            )
          else
            Positioned(
              left: 12,
              top: posterTop,
              width: 336,
              height: 84,
              child: _HolidayPoster(
                session: s,
                holiday: poster.$1,
                daysUntil: poster.$2,
              ),
            ),
          if (banner != null)
            Positioned(
              left: 12,
              top: bannerTop,
              width: 336,
              height: 34,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.accentSoft,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: AppColors.accentBase,
                    width: AppBorder.thin,
                  ),
                ),
                padding: EdgeInsets.fromLTRB(
                  12,
                  0,
                  rewardedAdsOffered ? 6 : 12,
                  0,
                ),
                alignment: Alignment.centerLeft,
                child: Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            banner,
                            key: const Key('market-banner'),
                            style: AppText.caption(
                              size: 11,
                              weight: 800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (rewardedAdsOffered) ...[
                      const SizedBox(width: 8),
                      _MarketCreditAdPill(session: s),
                    ],
                  ],
                ),
              ),
            ),
          Positioned(
            left: 12,
            top: cardTop,
            width: 336,
            height: 56,
            child: MarketCard(
              session: s,
              onOpen: () => setState(() => _board = true),
            ),
          ),
          Positioned(
            left: 0,
            bottom: 0,
            width: 360,
            height: 84 + edgeBottom,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: AppColors.surfaceCard,
                border: Border(
                  top: BorderSide(
                    color: AppColors.surfaceBorder,
                    width: AppBorder.thin,
                  ),
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    left: 24,
                    top: 8,
                    child: Text(
                      '${s.cartBundles} bó · ${s.cartStems} cành',
                      style: AppText.caption(weight: 800),
                    ),
                  ),
                  Positioned(
                    left: 24,
                    top: 28,
                    child: Text(
                      formatK(s.cartTotal),
                      key: const Key('cart-total'),
                      style: AppText.number(size: 20),
                    ),
                  ),
                  Positioned(
                    left: 148,
                    top: 12,
                    width: 200,
                    height: 56,
                    child: KeyedSubtree(
                      key: TutorialTargets.marketBuy,
                      child: ChunkyButton(
                        key: const Key('market-buy'),
                        label: empty ? 'Mở cửa luôn' : 'Mua & mở cửa',
                        kind: empty ? ButtonKind.ghost : ButtonKind.primary,
                        onPressed: s.buyAndGoToShop,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_board)
            Positioned.fill(
              child: MarketBoardSheet(
                session: s,
                onClose: () => setState(() => _board = false),
              ),
            ),
        ],
      ),
    );
  }
}

class _FlowerRow extends StatelessWidget {
  const _FlowerRow({required this.session, required this.flower});

  final ShopSession session;
  final FlowerDef flower;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final f = flower;
    final qty = s.cart[f.id] ?? 0;
    final n = s.stockCount(f.id);
    final oldest = s.oldestBatch(f.id);
    final stockText = n == 0
        ? 'Kho: trống'
        : 'Kho: $n cành, còn ${oldest!.freshnessLeft} ngày';
    final fr = s.freshnessFraction(f.id);
    final canAdd = s.canAddBundle(f.id);
    return SizedBox(
      height: 76,
      child: CardBox(
        radius: 16,
        borderWidth: 1,
        child: Stack(
          children: [
            Positioned(
              left: 10,
              top: 11,
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.surfaceSunken,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: FlowerIcon(flowerId: f.id, radius: 18),
              ),
            ),
            Positioned(
              left: 74,
              top: 6,
              child: Row(
                children: [
                  Text(f.nameVi, style: AppText.title(size: 15, weight: 800)),
                  if (s.onlineStemDemand(f.id) > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      key: Key('online-need-${f.id}'),
                      height: 16,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: Color.alphaBlend(
                          AppColors.statusInfo.withValues(alpha: 0.15),
                          const Color(0xFFFFFFFF),
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Đơn online: ${s.onlineStemDemand(f.id)}',
                        style: AppText.caption(
                          size: 10,
                          weight: 800,
                          color: AppColors.statusInfo,
                        ),
                      ),
                    ),
                  ],
                  if (s.holidayToday?.featuredFlowers.contains(f.id) ??
                      false) ...[
                    const SizedBox(width: 6),
                    const _HotTag(),
                  ],
                ],
              ),
            ),
            Positioned(
              left: 74,
              top: 28,
              child: Text(
                'Bó ${f.bundleSize} cành · tươi ${s.fullFreshness(f)} ngày',
                style: AppText.caption(size: 11),
              ),
            ),
            Positioned(
              left: 74,
              top: 48,
              child: Row(
                children: [
                  Text(stockText, style: AppText.caption(size: 10)),
                  if (n > 0) ...[
                    const SizedBox(width: 6),
                    ProgressBar(
                      width: 28,
                      height: 4,
                      fraction: fr,
                      color: freshnessColor(fr),
                    ),
                  ],
                ],
              ),
            ),
            Positioned(
              right: 12,
              top: 8,
              child: Row(
                children: [
                  Text(
                    '${formatK(s.bundlePrice(f))}/bó',
                    style: AppText.number(size: 14),
                  ),
                  if (s.priceChange(f) != null) ...[
                    const SizedBox(width: 3),
                    PriceArrow(
                      key: Key('price-arrow-${f.id}'),
                      change: s.priceChange(f),
                    ),
                  ],
                ],
              ),
            ),
            Positioned(
              left: 228,
              top: 36,
              child: _StepButton(
                key: Key('minus-${f.id}'),
                plus: false,
                enabled: qty > 0,
                disabledHint: 'Chưa chọn bó ${f.nameVi.toLowerCase()} nào',
                onTap: () => s.removeBundle(f.id),
              ),
            ),
            Positioned(
              left: 256,
              width: 40,
              top: 40,
              child: Text(
                '$qty',
                textAlign: TextAlign.center,
                style: AppText.number(size: 16),
              ),
            ),
            Positioned(
              left: 296,
              top: 36,
              child: KeyedSubtree(
                key: f.id == s.e.unlockedFlowers.first
                    ? TutorialTargets.rosePlus
                    : null,
                child: _StepButton(
                  key: Key('plus-${f.id}'),
                  plus: true,
                  enabled: canAdd,
                  disabledHint: 'Hết tiền nhập hoa hôm nay rồi',
                  onTap: () => s.addBundle(f.id),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    super.key,
    required this.plus,
    required this.enabled,
    required this.disabledHint,
    required this.onTap,
  });

  final bool plus;
  final bool enabled;
  final String disabledHint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : () => showTapHint(context, disabledHint),
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: plus ? AppColors.primaryBase : AppColors.surfaceCard,
            shape: BoxShape.circle,
            border: plus
                ? null
                : Border.all(
                    color: AppColors.surfaceBorderStrong,
                    width: AppBorder.thin,
                  ),
          ),
          alignment: Alignment.center,
          child: Text(
            plus ? '+' : '–',
            style: AppText.number(
              size: 16,
              color: plus ? AppColors.textInverse : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _SoonHeader extends StatelessWidget {
  const _SoonHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 0, 0),
      child: Text(
        'Sắp mở khóa',
        key: const Key('soon-header'),
        style: AppText.heading(size: 14),
      ),
    );
  }
}

class _LockedRow extends StatelessWidget {
  const _LockedRow({required this.session, required this.flower});

  final ShopSession session;
  final FlowerDef flower;

  static const _grey = ColorFilter.matrix(<double>[
    0.2126,
    0.7152,
    0.0722,
    0,
    0,
    0.2126,
    0.7152,
    0.0722,
    0,
    0,
    0.2126,
    0.7152,
    0.0722,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: Key('locked-${flower.id}'),
      onTap: () => session.openUpgrades(tab: 1),
      child: SizedBox(
        height: 56,
        child: CardBox(
          radius: 16,
          borderWidth: 1,
          child: Stack(
            children: [
              Positioned(
                left: 8,
                top: 8,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSunken,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Opacity(
                    opacity: 0.5,
                    child: ColorFiltered(
                      colorFilter: _grey,
                      child: FlowerIcon(flowerId: flower.id, radius: 14),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 58,
                top: 0,
                bottom: 0,
                right: 88,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    flower.nameVi,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.title(
                      size: 15,
                      weight: 800,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 12,
                top: 0,
                bottom: 0,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    formatK(flower.unlockCost),
                    style: AppText.number(
                      size: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Đang hot" on holiday flowers during the holiday (spec §4).
class _HotTag extends StatelessWidget {
  const _HotTag();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('hot-tag'),
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.primaryBase,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      alignment: Alignment.center,
      child: Text(
        'Đang hot',
        style: AppText.caption(
          size: 10,
          weight: 800,
          color: AppColors.textInverse,
        ),
      ),
    );
  }
}

/// Advance holiday poster, 336×84 at y 86 (poster_ngay_le_v0.1.png).
class _HolidayPoster extends StatelessWidget {
  const _HolidayPoster({
    required this.session,
    required this.holiday,
    required this.daysUntil,
  });

  final ShopSession session;
  final HolidayDef holiday;
  final int daysUntil;

  /// Tết lines from Nhất (26/10); other holidays keep the old lines.
  String _topLine() {
    if (holiday.id == 'tet') {
      if (daysUntil < 0) return GioCaoDiemText.tetLater;
      if (daysUntil == 0) return GioCaoDiemText.tetDay1;
      if (daysUntil == 1) return GioCaoDiemText.tetTomorrow;
    }
    return daysUntil <= 1 ? 'Ngày mai là' : 'Còn $daysUntil ngày tới';
  }

  @override
  Widget build(BuildContext context) {
    final s = session;
    final featured = holiday.featuredFlowers.take(3).toList();
    final names = [
      for (final id in holiday.featuredFlowers)
        shortFlowerName(s.e.flower(id).nameVi),
    ];
    return Container(
      key: const Key('holiday-poster'),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: AppColors.primaryBase,
          width: AppBorder.thick,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 16,
            top: 10,
            child: Text(
              _topLine(),
              style: AppText.caption(
                size: 11,
                weight: 700,
                color: AppColors.primaryPressed,
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16.0 + featured.length * 40,
            top: 26,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(holiday.nameVi, style: AppText.heading(size: 19)),
            ),
          ),
          Positioned(
            left: 16,
            right: 16.0 + featured.length * 40,
            top: 56,
            child: Text(
              'Khách thích: ${names.join(', ')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption(size: 11, weight: 700),
            ),
          ),
          for (var i = 0; i < featured.length; i++)
            Positioned(
              right: 12.0 + (featured.length - 1 - i) * 40,
              top: 16,
              width: 38,
              height: 52,
              child: _PosterFlower(
                flowerId: featured[i],
                locked: !s.owned.contains(featured[i]),
              ),
            ),
        ],
      ),
    );
  }
}

class _PosterFlower extends StatelessWidget {
  const _PosterFlower({required this.flowerId, required this.locked});

  final String flowerId;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Opacity(
          opacity: locked ? 0.5 : 1,
          child: ArtImage(
            Art.flower(flowerId),
            size: 44,
            fallback: FlowerIcon(flowerId: flowerId, radius: 14),
          ),
        ),
        if (locked)
          Positioned(
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(
                  color: AppColors.surfaceBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: Text('Khóa', style: AppText.caption(size: 9, weight: 800)),
            ),
          ),
      ],
    );
  }
}

class _MarketCreditAdPill extends StatelessWidget {
  const _MarketCreditAdPill({required this.session});

  final ShopSession session;

  @override
  Widget build(BuildContext context) {
    PlayAnalytics.rewardedEntrySeen(
      RewardedAdKind.xu.name,
      place: 'market_credit',
    );
    return GestureDetector(
      key: const Key('market-credit-ad'),
      onTap: () =>
          session.openRewardedAd(RewardedAdKind.xu, place: 'market_credit'),
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 22,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.primaryBase,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Text(
          '+${formatK(rewardedXuAmount)} QC',
          style: AppText.caption(
            size: 10.5,
            weight: 800,
            color: AppColors.textInverse,
          ),
        ),
      ),
    );
  }
}
