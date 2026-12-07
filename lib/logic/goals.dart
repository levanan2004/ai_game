import 'dart:math';

import '../data/economy.dart';
import 'delivery.dart';
import 'format.dart';

/// Per-day counters. Covers every `dailyGoals` metric plus the end-of-day
/// summary lines.
class DayMetrics {
  DayMetrics();

  int bouquetsSold = 0;
  int greatCount = 0;
  int wrapHits = 0;
  int fastServed = 0;
  int customersLeft = 0;
  int stemsWilted = 0;
  int onlineDelivered = 0;
  int onlineLate = 0;
  int onlineMissed = 0;
  int onlineIncome = 0;
  int shipperWages = 0;

  /// Trips still out when the shop closed (finished during the summary).
  int tripsOutAtClose = 0;
  int newReviews = 0;
  Map<String, int> occasionServed = {};
  Map<String, int> wiltedByFlower = {};

  // Money (VND).
  int flowerIncome = 0;
  int tipIncome = 0;
  int goalRewards = 0;

  /// Paid at close by the income-slot pet (`incomeBonus`).
  int petBonus = 0;

  /// Paid at close by the pots on the shelf (`potBonuses` income).
  int potBonus = 0;
  int marketSpend = 0;
  int wrapSupplies = 0;
  int fixedCosts = 0;

  /// Hoa sắp héo: "Bán xả cuối ngày" stems and money.
  int clearanceStems = 0;
  int clearanceIncome = 0;

  /// Hoa khô: shelf sales, stems sent to the drying rack and its fee.
  int driedStemsSold = 0;
  int driedIncome = 0;
  int driedSent = 0;
  int dryingCost = 0;

  /// Shop rating when the day started (for "tăng/giảm" in the summary).
  double ratingAtStart = 0;

  /// True once end-of-day money (rewards, rent) has been applied.
  bool settled = false;

  /// Bonus xu credited via end-of-day x2 rewarded ad (R1).
  int adDoubleBonus = 0;

  /// Guard ensuring the R1 x2 bonus can only be claimed once per day.
  bool adDoubleClaimed = false;

  int get revenue => flowerIncome + tipIncome;
  int get income =>
      flowerIncome +
      tipIncome +
      goalRewards +
      onlineIncome +
      petBonus +
      potBonus +
      clearanceIncome +
      driedIncome;
  int get expenses => marketSpend + wrapSupplies + fixedCosts + dryingCost;
  int get profit => income - expenses;
  int get netProfitWithBonus => profit + adDoubleBonus;

  int value(String metric, {String? occasionId}) => switch (metric) {
    'bouquetsSold' => bouquetsSold,
    'greatCount' => greatCount,
    'wrapHits' => wrapHits,
    'revenue' => revenue,
    'fastServed' => fastServed,
    'customersLeft' => customersLeft,
    'stemsWilted' => stemsWilted,
    'occasionServed' => occasionServed[occasionId] ?? 0,
    'onlineDelivered' => onlineDelivered,
    _ => 0,
  };

  Map<String, Object?> toJson() => {
    'bouquetsSold': bouquetsSold,
    'greatCount': greatCount,
    'wrapHits': wrapHits,
    'fastServed': fastServed,
    'customersLeft': customersLeft,
    'stemsWilted': stemsWilted,
    'onlineDelivered': onlineDelivered,
    'onlineLate': onlineLate,
    'onlineMissed': onlineMissed,
    'onlineIncome': onlineIncome,
    'shipperWages': shipperWages,
    'tripsOutAtClose': tripsOutAtClose,
    'newReviews': newReviews,
    'occasionServed': occasionServed,
    'wiltedByFlower': wiltedByFlower,
    'flowerIncome': flowerIncome,
    'tipIncome': tipIncome,
    'goalRewards': goalRewards,
    if (petBonus > 0) 'petBonus': petBonus,
    if (potBonus > 0) 'potBonus': potBonus,
    'marketSpend': marketSpend,
    'wrapSupplies': wrapSupplies,
    'fixedCosts': fixedCosts,
    if (clearanceStems > 0) 'clearanceStems': clearanceStems,
    if (clearanceIncome > 0) 'clearanceIncome': clearanceIncome,
    if (driedStemsSold > 0) 'driedStemsSold': driedStemsSold,
    if (driedIncome > 0) 'driedIncome': driedIncome,
    if (driedSent > 0) 'driedSent': driedSent,
    if (dryingCost > 0) 'dryingCost': dryingCost,
    'ratingAtStart': ratingAtStart,
    'settled': settled,
    if (adDoubleBonus > 0) 'adDoubleBonus': adDoubleBonus,
    if (adDoubleClaimed) 'adDoubleClaimed': true,
  };

  static DayMetrics fromJson(Map<String, dynamic> j) {
    int i(String k) => (j[k] as num?)?.toInt() ?? 0;
    Map<String, int> m(String k) => {
      for (final e in ((j[k] as Map?) ?? const {}).entries)
        e.key as String: (e.value as num).toInt(),
    };
    return DayMetrics()
      ..bouquetsSold = i('bouquetsSold')
      ..greatCount = i('greatCount')
      ..wrapHits = i('wrapHits')
      ..fastServed = i('fastServed')
      ..customersLeft = i('customersLeft')
      ..stemsWilted = i('stemsWilted')
      ..onlineDelivered = i('onlineDelivered')
      ..onlineLate = i('onlineLate')
      ..onlineMissed = i('onlineMissed')
      ..onlineIncome = i('onlineIncome')
      ..shipperWages = i('shipperWages')
      ..tripsOutAtClose = i('tripsOutAtClose')
      ..newReviews = i('newReviews')
      ..occasionServed = m('occasionServed')
      ..wiltedByFlower = m('wiltedByFlower')
      ..flowerIncome = i('flowerIncome')
      ..tipIncome = i('tipIncome')
      ..goalRewards = i('goalRewards')
      ..petBonus = i('petBonus')
      ..potBonus = i('potBonus')
      ..marketSpend = i('marketSpend')
      ..wrapSupplies = i('wrapSupplies')
      ..fixedCosts = i('fixedCosts')
      ..clearanceStems = i('clearanceStems')
      ..clearanceIncome = i('clearanceIncome')
      ..driedStemsSold = i('driedStemsSold')
      ..driedIncome = i('driedIncome')
      ..driedSent = i('driedSent')
      ..dryingCost = i('dryingCost')
      ..ratingAtStart = (j['ratingAtStart'] as num?)?.toDouble() ?? 0
      ..settled = j['settled'] == true
      ..adDoubleBonus = i('adDoubleBonus')
      ..adDoubleClaimed = j['adDoubleClaimed'] == true;
  }
}

/// Extra xu awarded when watching the end-of-day x2 rewarded ad (R1).
int endOfDayDoubleBonus(DayMetrics m) {
  if (m.profit > 0) return m.profit;
  final bonusPool = m.goalRewards + m.petBonus + m.potBonus;
  return bonusPool > 0 ? bonusPool : 0;
}

/// One "Mục tiêu hôm nay" card.
class DailyGoal {
  const DailyGoal({
    required this.templateId,
    required this.title,
    required this.metric,
    required this.compare,
    required this.target,
    required this.reward,
    this.occasionId,
  });

  final String templateId;
  final String title;
  final String metric;
  final String compare;
  final int target;
  final int reward;
  final String? occasionId;

  int progress(DayMetrics m) => m.value(metric, occasionId: occasionId);

  /// "Héo không quá N", "Không để quá N khách bỏ về": staying under the cap.
  bool get isLimit => compare == '<=';

  bool isDone(DayMetrics m) {
    final v = progress(m);
    return isLimit ? v <= target : v >= target;
  }

  /// Limit broken (more wilted stems, more walk-outs, …).
  bool isExceeded(DayMetrics m) => isLimit && progress(m) > target;

  /// "a/b" on the card, limits included ("0/2" under "Không để quá 2 …").
  /// Revenue is shown in money format.
  String progressLabel(DayMetrics m) {
    final v = progress(m);
    if (metric == 'revenue') return '${formatK(v)}/${formatK(target)}';
    // A cap on wilted stems counts what wilted, so a held cap does not read
    // as "0 of 3 done" next to its check.
    if (isLimit && metric == 'stemsWilted') return 'Đã héo $v/$target';
    return '$v/$target';
  }

  Map<String, Object?> toJson() => {
    'templateId': templateId,
    'title': title,
    'metric': metric,
    'compare': compare,
    'target': target,
    'reward': reward,
    'occasionId': occasionId,
  };

  static DailyGoal fromJson(Map<String, dynamic> j) => DailyGoal(
    templateId: j['templateId'] as String,
    title: retitleGoal(j['title'] as String),
    metric: j['metric'] as String,
    compare: j['compare'] as String,
    target: (j['target'] as num).toInt(),
    reward: (j['reward'] as num).toInt(),
    occasionId: j['occasionId'] as String?,
  );
}

T weightedPick<T>(List<T> items, double Function(T) weight, Random rng) {
  final total = items.fold<double>(0, (a, b) => a + weight(b));
  var r = rng.nextDouble() * total;
  for (final it in items) {
    r -= weight(it);
    if (r < 0) return it;
  }
  return items.last;
}

/// `dailyGoals._rules`.
List<DailyGoal> pickDailyGoals(
  Economy e, {
  required int shopRank,
  required bool isHoliday,
  required List<OccasionDef> unlockedOccasions,
  required Set<String> ownedUpgrades,
  required Random rng,
  int shippersHired = 0,
}) {
  DailyGoal build(GoalTemplate t) {
    final target = cappedGoalTarget(
      targetBase: t.targetBase,
      targetPerRank: t.targetPerRank,
      shopRank: shopRank,
      metric: t.metric,
      requiresShippers: t.requiresShippersHired,
      shippersHired: shippersHired,
    );
    final reward = t.rewardBase + t.rewardPerRank * (shopRank - 1);
    OccasionDef? occ;
    if (t.metric == 'occasionServed' && unlockedOccasions.isNotEmpty) {
      occ = weightedPick<OccasionDef>(unlockedOccasions, (o) => o.weight, rng);
    }
    final targetText = t.metric == 'revenue' ? formatK(target) : '$target';
    final title = t.titleVi
        .replaceAll('{target}', targetText)
        .replaceAll('{occasion}', occ?.nameVi ?? '');
    return DailyGoal(
      templateId: t.id,
      title: title,
      metric: t.metric,
      compare: t.compare,
      target: target,
      reward: reward,
      occasionId: occ?.id,
    );
  }

  final out = <DailyGoal>[];
  if (isHoliday) {
    final holidayTemplates = e.goalTemplates.where((t) => t.holidayOnly);
    if (holidayTemplates.isNotEmpty) out.add(build(holidayTemplates.first));
  }
  final pool = e.goalTemplates.where((t) {
    if (t.holidayOnly || t.weight <= 0) return false;
    if (isHoliday && t.noHoliday) return false;
    if (t.requiresUpgrade != null &&
        !ownedUpgrades.contains(t.requiresUpgrade)) {
      return false;
    }
    if (t.requiresShippersHired > shippersHired) return false;
    if (t.metric == 'occasionServed' && unlockedOccasions.isEmpty) return false;
    return true;
  }).toList();
  while (out.length < e.goalCardsPerDay && pool.isNotEmpty) {
    final t = weightedPick(pool, (t) => t.weight, rng);
    pool.remove(t);
    out.add(build(t));
  }
  return out;
}

final _oldWalkOutTitle = RegExp(r'^Tối đa (\d+) khách bỏ về$');

/// Today's goals are saved with their title, so a game saved before the
/// rename still says "Tối đa N khách bỏ về"; show the new wording instead.
String retitleGoal(String title) {
  final m = _oldWalkOutTitle.firstMatch(title);
  return m == null ? title : 'Không để quá ${m.group(1)} khách bỏ về';
}
