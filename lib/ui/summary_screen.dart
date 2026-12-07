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
import 'game_toast.dart';
import 'hoa_sap_heo_view.dart';
import 'pot_text.dart';
import 'pot_widgets.dart';
import 'season_text.dart';
import 'summary_ad_popups.dart';

/// Tổng kết cuối ngày (spec_cho_va_tong_ket.md §2).
class SummaryScreen extends StatefulWidget {
  const SummaryScreen({
    super.key,
    required this.session,
    this.deferX2Prompt = false,
  });

  final ShopSession session;
  final bool deferX2Prompt;

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen>
    with SingleTickerProviderStateMixin {
  // 5 sections, 80 ms apart, each sliding in over `slow`.
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 80 * 4 + AppMotion.slow.inMilliseconds),
  )..forward();

  /// Form B of the Tiệm Chậu Hoa reminder: the pot it names, kept while the
  /// screen is up even though the flag goes on the moment it appears.
  PotDef? _nudge;
  bool _nudgeHidden = false;

  /// Hoa sắp héo: the pick sheet was closed tonight.
  bool _dryClosed = false;

  @override
  void initState() {
    super.initState();
    // The day was too short for Bảng Đánh giá (season.review.not_counted).
    if (widget.session.ratingBoard.shortDay) {
      widget.session.ratingBoard.shortDay = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showGameToast(context, SeasonText.reviewNotCounted);
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _nudgeCard(ShopSession s, PotDef pot) {
    return Container(
      key: const Key('pot-nudge'),
      padding: const EdgeInsets.fromLTRB(8, 0, 6, 0),
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.accentBase, width: 1.2),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 26,
            height: 26,
            child: FittedBox(
              child: PotArt(pot: pot, base: 26 / 1.1, shadow: false),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Đủ xu mua chậu ${s.potShortName(pot)} rồi!',
              key: const Key('pot-nudge-title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.title(
                size: 11.5,
                weight: 800,
                color: AppColors.onSecondary,
              ),
            ),
          ),
          GestureDetector(
            key: const Key('pot-nudge-later'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _nudgeHidden = true),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                'Để sau',
                style: AppText.body(
                  size: 11,
                  weight: 800,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
          GestureDetector(
            key: const Key('pot-nudge-go'),
            behavior: HitTestBehavior.opaque,
            onTap: () => s.openPotShop(group: s.potGroupOf(pot), focus: pot.id),
            child: Container(
              width: 50,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.primaryBase,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Xem',
                style: AppText.body(
                  size: 11,
                  weight: 800,
                  color: AppColors.textInverse,
                ).copyWith(height: 1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(int i, Widget child) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, c) {
        final total = _c.duration!.inMilliseconds;
        final t = ((_c.value * total - i * 80) / AppMotion.slow.inMilliseconds)
            .clamp(0.0, 1.0);
        final v = Curves.easeOutCubic.transform(t);
        return Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: c),
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => _buildScreen(context, s),
    );
  }

  Widget _buildScreen(BuildContext context, ShopSession s) {
    final e = s.e;
    final m = s.state.metrics;
    final profit = m.profit;
    final displayProfit = m.netProfitWithBonus;
    final dryPending = !_dryClosed && dryCandidates(s).isNotEmpty;
    final rank = s.rank;
    final nextRank = e.shopRanks.where((r) => r.rank == rank.rank + 1);
    final rating = s.rating.average;
    final delta =
        double.parse(rating.toStringAsFixed(1)) -
        double.parse(m.ratingAtStart.toStringAsFixed(1));
    final hired = s.shippersHired;
    final upkeep = m.fixedCosts - e.fixedCostsTotal - m.shipperWages;
    final onlineLabel = m.tripsOutAtClose > 0
        ? 'Tiền đơn online (gồm ${m.tripsOutAtClose} đơn giao sau giờ đóng cửa)'
        : 'Tiền đơn online';
    // A null amount: a hint line instead of a number.
    final rows = <(String, int?)>[
      ('Tiền hoa', m.flowerIncome),
      ('Tiền boa', m.tipIncome),
      if (hired > 0) (onlineLabel, m.onlineIncome),
      ('Thưởng mục tiêu', m.goalRewards),
      if (m.petBonus > 0) ('Thú cưng giúp thu nhập', m.petBonus),
      if (m.potBonus > 0)
        (PotText.summaryPotBonusLabel, m.potBonus)
      else if (s.ownsStatPot)
        (PotText.summaryPotBonusEmpty, null),
      ('Nhập hoa buổi sáng', -m.marketSpend),
      // TODO(Phú): paper/ribbon per-use cost has no line in the spec.
      if (m.wrapSupplies > 0) ('Giấy gói và nơ', -m.wrapSupplies),
      ('Tiền thuê và điện nước', -e.fixedCostsTotal),
      if (upkeep > 0) ('Phí duy trì nâng cấp', -upkeep),
      if (hired > 0) ('Lương shipper', -m.shipperWages),
      // Hoa sắp héo (Nhất's summary lines).
      if (m.clearanceIncome > 0)
        (
          s.data.wilting.text.get('summary', 'clearanceLine'),
          m.clearanceIncome,
        ),
      if (m.driedIncome > 0)
        (s.data.wilting.text.get('summary', 'driedLine'), m.driedIncome),
      if (m.driedSent > 0)
        (
          s.data.wilting.text.get('summary', 'driedSentLine', {
            'n': m.driedSent,
          }),
          -m.dryingCost,
        ),
    ];
    final rowGap = rows.length <= 5 ? 22.0 : (104 / rows.length);
    final wilted = m.wiltedByFlower.entries
        .where((w) => w.value > 0)
        .map((w) => '${w.value} cành ${e.flower(w.key).nameVi.toLowerCase()}')
        .toList();
    // Strip priority: wilted flowers, then a loss-day tip, then praise.
    final String strip;
    var praise = false;
    if (wilted.isNotEmpty) {
      strip = 'Bỏ đi ${wilted.join(', ')} đã héo';
    } else if (profit < 0) {
      strip = m.customersLeft > 0
          ? 'Bó nhanh hơn chút để khách không bỏ về nhé.'
          : 'Nhập vừa đủ hoa để ngày mai đỡ tốn vốn nhé.';
    } else if (s.state.day == 1) {
      // End of day 1 tip (spec_popup_va_mo_dau.md §6).
      strip = 'Có tiền rồi thì ghé Nâng cấp để tiệm xịn hơn nhé.';
    } else {
      strip = 'Không có cành nào bị héo, giỏi lắm!';
      praise = true;
    }
    // The reminder takes the strip's place only when the strip is the plain
    // praise (no wilted branch, no loss, not day 1). Otherwise the flag stays
    // off and it tries again another day.
    if (praise && _nudge == null) {
      final pot = s.potNudgeCardPot;
      if (pot != null) {
        _nudge = pot;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          s.markPotHintShown();
        });
      }
    }
    final nudge = _nudgeHidden ? null : _nudge;

    return OpaqueScreen(
      color: AppColors.bgShop,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 16,
            child: Text(
              'Tổng kết Ngày ${s.state.day}',
              textAlign: TextAlign.center,
              style: AppText.title(size: 22, weight: 800),
            ),
          ),
          // Thời tiết hôm nay (weather_summary_*), tap for the lines.
          Positioned(
            right: 12,
            top: 14,
            child: WeatherSummaryCard(session: s),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 46,
            child: Text(
              s.eventSummaryNote ??
                  s.state.shopName ??
                  '${rank.nameVi} · ${e.openHour}:00 đến ${e.closeHour}:00',
              textAlign: TextAlign.center,
              style: AppText.caption(size: 11),
            ),
          ),
          Positioned(
            left: 12,
            top: 72,
            width: 336,
            height: 86,
            child: _section(
              0,
              CardBox(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Column(
                        children: [
                          const SizedBox(height: 10),
                          Text(
                            m.adDoubleClaimed
                                ? 'Lãi hôm nay (đã x2 QC)'
                                : 'Lãi hôm nay',
                            style: AppText.caption(weight: 800),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const CoinIcon(size: 24),
                              const SizedBox(width: 6),
                              TweenAnimationBuilder<double>(
                                tween: Tween(
                                  begin: 0,
                                  end: displayProfit.toDouble(),
                                ),
                                duration: AppMotion.celebrate,
                                curve: Curves.easeOutCubic,
                                builder: (context, v, _) => Text(
                                  formatSignedK(v.round()),
                                  key: const Key('summary-profit'),
                                  style: AppText.display(
                                    size: 30,
                                    color: displayProfit >= 0
                                        ? AppColors.statusSuccess
                                        : AppColors.statusDanger,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: SizedBox(
                              height: 22,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Tiền mặt: ${formatK(s.state.money)}',
                                      style: AppText.caption(size: 11),
                                    ),
                                    if (rewardedAdsOffered) ...[
                                      const SizedBox(width: 8),
                                      _SummaryAdChip(session: s),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (s.canOfferSummaryX2 &&
                        !s.summaryX2PromptOpen &&
                        !s.mandatoryAdPromptOpen)
                      Positioned(
                        right: 8,
                        top: 6,
                        child: _SummaryX2Chip(session: s),
                      ),
                  ],
                ),
              ),
            ),
          ),
          for (final (i, (label, value, color)) in [
            ('Bó đã bán', m.bouquetsSold, AppColors.primaryBase),
            ('Khách bỏ về', m.customersLeft, AppColors.statusWarning),
            ('Cành bị héo', m.stemsWilted, AppColors.freshnessWilting),
          ].indexed)
            Positioned(
              left: 12 + i * 116.0,
              top: 170,
              width: 104,
              height: 64,
              child: _section(
                1,
                CardBox(
                  shadow: false,
                  radius: 16,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$value',
                        style: AppText.number(size: 22, color: color),
                      ),
                      const SizedBox(height: 6),
                      Text(label, style: AppText.caption(size: 11)),
                    ],
                  ),
                ),
              ),
            ),
          if (hired > 0)
            Positioned(
              left: 12,
              top: 236,
              width: 336,
              height: 16,
              child: _section(
                1,
                Text.rich(
                  TextSpan(
                    style: AppText.caption(size: 11),
                    children: [
                      const TextSpan(text: 'Đơn online: '),
                      TextSpan(text: '${m.onlineDelivered} đúng giờ'),
                      const TextSpan(text: ' · '),
                      TextSpan(
                        text: '${m.onlineLate} trễ',
                        style: TextStyle(
                          color: m.onlineLate > 0
                              ? AppColors.statusDanger
                              : AppColors.textSecondary,
                        ),
                      ),
                      const TextSpan(text: ' · '),
                      TextSpan(
                        text: '${m.onlineMissed} bị lỡ',
                        style: TextStyle(
                          color: m.onlineMissed > 0
                              ? AppColors.statusDanger
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  key: const Key('summary-online'),
                ),
              ),
            ),
          Positioned(
            left: 12,
            top: hired > 0 ? 254 : 246,
            width: 336,
            height: 168,
            child: _section(
              2,
              CardBox(
                shadow: false,
                child: Stack(
                  children: [
                    Positioned(
                      left: 12,
                      top: 6,
                      child: Text(
                        'Thu chi',
                        style: AppText.title(size: 15, weight: 800),
                      ),
                    ),
                    for (var i = 0; i < rows.length; i++)
                      Positioned(
                        left: 12,
                        right: 12,
                        top: 42 - 9 + i * rowGap,
                        child: _moneyRow(rows[i].$1, rows[i].$2),
                      ),
                    Positioned(
                      left: 12,
                      right: 12,
                      top: 144,
                      child: Container(
                        height: 1,
                        color: AppColors.surfaceBorder,
                      ),
                    ),
                    Positioned(
                      left: 12,
                      right: 12,
                      top: 148,
                      child: Row(
                        children: [
                          Text(
                            'Cộng',
                            style: AppText.body(size: 12, weight: 800),
                          ),
                          const Spacer(),
                          Text(
                            formatSignedK(profit),
                            style: AppText.number(
                              size: 14,
                              color: profit >= 0
                                  ? AppColors.statusSuccess
                                  : AppColors.statusDanger,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 12,
            top: 426,
            width: 164,
            height: 78,
            child: _section(
              3,
              CardBox(
                shadow: false,
                radius: 16,
                child: Stack(
                  children: [
                    Positioned(
                      left: 12,
                      top: 8,
                      child: Text(
                        'Đánh giá',
                        style: AppText.caption(size: 11, weight: 800),
                      ),
                    ),
                    const Positioned(
                      left: 12,
                      top: 34,
                      child: StarIcon(radius: 10),
                    ),
                    Positioned(
                      left: 36,
                      top: 32,
                      child: Text(
                        formatRating(rating),
                        style: AppText.number(size: 20),
                      ),
                    ),
                    if (delta.abs() >= 0.05)
                      Positioned(
                        right: 10,
                        top: 34,
                        child: Container(
                          height: 20,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            color: delta > 0
                                ? AppColors.secondarySoft
                                : AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '${delta > 0 ? 'tăng' : 'giảm'} ${formatRating(delta.abs())}',
                            style: AppText.caption(
                              size: 10,
                              weight: 800,
                              color: delta > 0
                                  ? AppColors.statusSuccess
                                  : AppColors.primaryPressed,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: 12,
                      top: 58,
                      child: Text(
                        '${m.newReviews} nhận xét mới',
                        style: AppText.caption(size: 10),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 184,
            top: 426,
            width: 164,
            height: 78,
            child: _section(
              3,
              CardBox(
                shadow: false,
                radius: 16,
                child: Stack(
                  children: [
                    Positioned(
                      left: 12,
                      top: 8,
                      child: Text(
                        'Hạng tiệm',
                        style: AppText.caption(size: 11, weight: 800),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      right: 8,
                      top: 26,
                      child: Text(
                        rank.nameVi,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.title(size: 14, weight: 800),
                      ),
                    ),
                    if (nextRank.isEmpty)
                      Positioned(
                        left: 12,
                        top: 56,
                        child: Text(
                          'Hạng cao nhất',
                          style: AppText.caption(size: 10),
                        ),
                      )
                    else ...[
                      Positioned(
                        left: 12,
                        top: 50,
                        child: ProgressBar(
                          width: 140,
                          height: 8,
                          fraction:
                              (s.state.lifetimeBouquetsSold -
                                  rank.minBouquetsSold) /
                              (nextRank.first.minBouquetsSold -
                                  rank.minBouquetsSold),
                          color: AppColors.primaryBase,
                        ),
                      ),
                      Positioned(
                        left: 12,
                        top: 60,
                        child: Text(
                          'Còn ${nextRank.first.minBouquetsSold - s.state.lifetimeBouquetsSold} bó để lên hạng',
                          style: AppText.caption(size: 10),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 12,
            top: 508,
            width: 336,
            height: 28,
            child: _section(
              4,
              nudge != null
                  ? _nudgeCard(s, nudge)
                  : Container(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSunken,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          if (wilted.isNotEmpty) ...[
                            const FlowerIcon(flowerId: 'daisy', radius: 8),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              strip,
                              key: const Key('summary-strip'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.caption(
                                size: 11,
                                weight: 800,
                                color: wilted.isEmpty && profit >= 0
                                    ? AppColors.statusSuccess
                                    : AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          if (supportersEnabled)
            Positioned(
              left: 12,
              top: 540,
              width: 336,
              height: 52,
              child: _DonateEntry(onTap: s.openDonors),
            ),
          Positioned(
            left: 12,
            top: 592,
            width: 160,
            height: 48,
            child: ChunkyButton(
              label: 'Xem nhận xét',
              kind: ButtonKind.ghost,
              fontSize: 15,
              onPressed: () => s.openReviews(todayOnly: true),
            ),
          ),
          Positioned(
            left: 184,
            top: 592,
            width: 164,
            height: 48,
            child: ChunkyButton(
              key: const Key('next-day'),
              label: 'Sang ngày mới',
              fontSize: 16,
              onPressed: s.startNextDay,
            ),
          ),
          if (dryPending)
            Positioned.fill(
              child: DryPickSheet(
                session: s,
                onClose: () => setState(() => _dryClosed = true),
              ),
            ),
          if (!widget.deferX2Prompt &&
              s.summaryX2PromptOpen &&
              !dryPending &&
              !s.mandatoryAdPromptOpen)
            Positioned.fill(child: SummaryDoubleAdPopup(session: s)),
          if (s.mandatoryAdPromptOpen)
            Positioned.fill(child: MandatoryAdPopup(session: s)),
        ],
      ),
    );
  }

  // Expanded label (not Flexible + Spacer, which split the free width in
  // half) so every amount ends on the card's right edge: one column.
  Widget _moneyRow(String label, int? v) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.body(
            size: 12,
            weight: 700,
            color: AppColors.textSecondary,
          ),
        ),
      ),
      if (v != null)
        Text(
          formatSignedK(v),
          textAlign: TextAlign.right,
          style: AppText.number(
            size: 13,
            color: v < 0 ? AppColors.statusDanger : AppColors.statusSuccess,
          ),
        ),
    ],
  );
}

/// Optional Pha lê reward on the day summary. Xu from an ad is small next
/// to a few hundred days of income. Opens the confirm sheet only.
class _SummaryAdChip extends StatelessWidget {
  const _SummaryAdChip({required this.session});

  final ShopSession session;

  @override
  Widget build(BuildContext context) {
    PlayAnalytics.rewardedEntrySeen(
      RewardedAdKind.phaLe.name,
      place: 'summary',
    );
    return GestureDetector(
      key: const Key('summary-reward-ad'),
      onTap: () =>
          session.openRewardedAd(RewardedAdKind.phaLe, place: 'summary'),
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
          'Xem quảng cáo +$rewardedPhaLeAmount Pha lê',
          style: AppText.caption(
            size: 11,
            weight: 800,
            color: AppColors.textInverse,
          ),
        ),
      ),
    );
  }
}

/// Re-entry chip at the Profit Card top-right when R1 x2 was declined.
class _SummaryX2Chip extends StatelessWidget {
  const _SummaryX2Chip({required this.session});

  final ShopSession session;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('summary-x2-chip'),
      onTap: session.openSummaryX2Prompt,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 20,
        padding: const EdgeInsets.symmetric(horizontal: 7),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.accentSoft,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: AppColors.accentBase,
            width: AppBorder.thin,
          ),
        ),
        child: Text(
          'x2 +${formatK(session.summaryX2Amount)}',
          style: AppText.caption(
            size: 10,
            weight: 800,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// spec_dai_thien_nhan.md §1: 52px card above "Sang ngày mới".
class _DonateEntry extends StatelessWidget {
  const _DonateEntry({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('summary-donate'),
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceCard,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: AppColors.surfaceBorder,
            width: AppBorder.thin,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            ArtImage(Art.nav('sen'), size: 32),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Game miễn phí, ủng hộ tùy tâm',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption(
                  size: 11,
                  weight: 800,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlineButton(
              key: const Key('summary-donate-button'),
              label: 'Ủng hộ',
              width: 76,
              height: 28,
              fontSize: 13,
              onTap: onTap,
            ),
          ],
        ),
      ),
    );
  }
}
