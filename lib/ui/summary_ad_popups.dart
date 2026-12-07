import 'package:flutter/material.dart';

import '../logic/format.dart';
import '../logic/rewarded_ad.dart';
import '../logic/shop_session.dart';
import '../theme/tokens.dart';
import 'common.dart';

/// R1: End-of-day rewarded ad prompt offering to double today's reward.
class SummaryDoubleAdPopup extends StatelessWidget {
  const SummaryDoubleAdPopup({super.key, required this.session});

  final ShopSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final inFlight = s.summaryX2InFlight;
    final notice = s.summaryX2Notice;
    final bonus = s.summaryX2Amount;
    final declineLabel = notice != null ? 'Đóng' : 'Để sau';

    return Stack(
      key: const Key('summary-x2-popup'),
      children: [
        const Positioned.fill(child: ColoredBox(color: AppColors.bgOverlay)),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320, maxHeight: 540),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: SizedBox(
                width: 320,
                child: CardBox(
                  radius: AppRadius.lg,
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: AppColors.accentSoft,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.accentBase,
                            width: 2.5,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const CoinIcon(size: 32),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Nhân đôi thưởng cuối ngày!',
                        textAlign: TextAlign.center,
                        style: AppText.title(size: 20, weight: 800),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(
                            color: AppColors.primaryBase,
                            width: AppBorder.thin,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CoinIcon(size: 18),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '+${formatK(bonus)} xu',
                                style: AppText.number(
                                  size: 18,
                                  color: AppColors.primaryPressed,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Bạn đã hoàn thành Ngày ${s.state.day}! Xem một quảng cáo ngắn để nhận thêm +${formatK(bonus)} xu (x2 phần thưởng hôm nay) nhé.',
                        textAlign: TextAlign.center,
                        style: AppText.body(size: 13.5, weight: 700),
                      ),
                      if (notice != null) ...[
                        const SizedBox(height: 10),
                        _AdNoticeBanner(text: notice),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: _BusyChunkyButton(
                          buttonKey: const Key('summary-x2-watch'),
                          label: inFlight
                              ? 'Đang mở quảng cáo...'
                              : 'Xem quảng cáo x2',
                          busy: inFlight,
                          onPressed: inFlight ? null : s.acceptSummaryX2Ad,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: ChunkyButton(
                          key: const Key('summary-x2-decline'),
                          label: declineLabel,
                          kind: ButtonKind.ghost,
                          fontSize: 15,
                          enabled: !inFlight,
                          onPressed: inFlight ? null : s.declineSummaryX2Ad,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// R2: Mandatory ad gate shown after every 5 completed days with friendly
/// operating-cost copy and safe fallback if no ad is available.
class MandatoryAdPopup extends StatelessWidget {
  const MandatoryAdPopup({super.key, required this.session});

  final ShopSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final inFlight = s.mandatoryAdInFlight;
    final notice = s.mandatoryAdNotice;
    final fallbackReady = s.mandatoryAdFallbackReady && !inFlight;

    return Stack(
      key: const Key('mandatory-ad-popup'),
      children: [
        const Positioned.fill(child: ColoredBox(color: AppColors.bgOverlay)),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320, maxHeight: 540),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: SizedBox(
                width: 320,
                child: CardBox(
                  radius: AppRadius.lg,
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.secondarySoft,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          border: Border.all(
                            color: AppColors.secondaryBase,
                            width: AppBorder.thin,
                          ),
                        ),
                        child: Text(
                          'Mốc ${s.state.day} ngày · Mỗi $mandatoryAdIntervalDays ngày',
                          style: AppText.caption(
                            size: 11,
                            weight: 800,
                            color: AppColors.onSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Giúp tụi mình duy trì tiệm hoa',
                        textAlign: TextAlign.center,
                        style: AppText.title(size: 19, weight: 800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tiệm Hoa Sớm Mai đã đi cùng bạn ${s.state.day} ngày rồi! Mỗi $mandatoryAdIntervalDays ngày, xem một quảng cáo ngắn để giúp tụi mình trang trải chi phí vận hành, duy trì máy chủ và làm thêm nhiều hoa mới nhé.',
                        textAlign: TextAlign.center,
                        style: AppText.body(size: 13.5, weight: 700),
                      ),
                      if (notice != null) ...[
                        const SizedBox(height: 10),
                        _AdNoticeBanner(text: notice),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: _BusyChunkyButton(
                          buttonKey: const Key('mandatory-ad-watch'),
                          label: inFlight
                              ? 'Đang mở quảng cáo...'
                              : 'Xem quảng cáo để tiếp tục',
                          busy: inFlight,
                          onPressed: inFlight ? null : s.watchMandatoryAd,
                        ),
                      ),
                      if (fallbackReady) ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          height: 44,
                          child: ChunkyButton(
                            key: const Key('mandatory-ad-fallback-continue'),
                            label: 'Tiếp tục sang ngày mới',
                            kind: ButtonKind.secondary,
                            fontSize: 15,
                            onPressed: s.continuePastUnavailableMandatoryAd,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AdNoticeBanner extends StatelessWidget {
  const _AdNoticeBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: AppColors.accentBase,
          width: AppBorder.thin,
        ),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: AppText.caption(
          size: 12,
          weight: 700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}

class _BusyChunkyButton extends StatelessWidget {
  const _BusyChunkyButton({
    required this.buttonKey,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final Key buttonKey;
  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: ChunkyButton(
            key: buttonKey,
            label: busy ? '' : label,
            fontSize: 15,
            enabled: !busy,
            onPressed: onPressed,
          ),
        ),
        if (busy)
          IgnorePointer(
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSize.shadowOffset),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: AppColors.onPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: AppText.button(
                      size: 14,
                      color: AppColors.onPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
