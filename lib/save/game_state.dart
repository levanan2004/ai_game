import 'dart:convert';

import '../data/skins.dart' show legacyFrameSlot, skinAvatarFrameSlot, skinIdOf;

import '../logic/goals.dart';

/// One pet the shop owns: its stage and feeding bar. The id is a
/// `pets.list` id in economy.json (`meo`, `ca_chep`, …).
class OwnedPet {
  OwnedPet({
    required this.id,
    this.stage = 0,
    this.progress = 0,
    this.fedDay = 0,
    Map<String, String>? worn,
  }) : worn = worn ?? {};

  final String id;

  /// 0 ấu thú, 1 lớn, 2 trưởng thành.
  int stage;

  /// 0..100. Giọt hoa spend a full bar and raise [stage].
  int progress;

  /// Last morning it was fed. Earlier than the day means it is hungry.
  int fedDay;

  /// Equip slot (`neck`, `head`, `accessory`) to the item worn there. Items
  /// only add Mị lực; see data/pet_items.dart.
  Map<String, String> worn;

  OwnedPet copy() => OwnedPet(
    id: id,
    stage: stage,
    progress: progress,
    fedDay: fedDay,
    worn: Map.of(worn),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    if (stage > 0) 'stage': stage,
    if (progress > 0) 'progress': progress,
    if (fedDay > 0) 'fedDay': fedDay,
    if (worn.isNotEmpty) 'worn': worn,
  };

  static OwnedPet? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String || id.isEmpty) return null;
    int n(String k) => raw[k] is num ? (raw[k] as num).toInt() : 0;
    return OwnedPet(
      id: id,
      stage: n('stage').clamp(0, 2),
      progress: n('progress').clamp(0, 100),
      fedDay: n('fedDay'),
      worn: {
        for (final e in ((raw['worn'] as Map?) ?? const {}).entries)
          if (e.key is String && e.value is String)
            e.key as String: e.value as String,
      },
    );
  }
}

/// The cat's pet id. Matches `giftCat` in logic/pet.dart.
/// Most removed-notice ids one save keeps (the newest win; the board never
/// shows more than a few dozen notices).
const maxHiddenNotices = 200;

/// The newest [maxHiddenNotices] of [ids] (oldest first), without repeats.
List<String> lastHiddenNotices(Iterable<String> ids) {
  final list = ids.toSet().toList();
  return list.length <= maxHiddenNotices
      ? list
      : list.sublist(list.length - maxHiddenNotices);
}

const catPetId = 'meo';

/// A group of stems of one flower bought on the same morning.
/// Stems hung on the drying rack: [stems] dried stems after [daysLeft] days.
class DryingBatch {
  DryingBatch({
    required this.flowerId,
    required this.stems,
    required this.daysLeft,
  });

  final String flowerId;
  final int stems;
  int daysLeft;

  Map<String, Object?> toJson() => {
    'flowerId': flowerId,
    'stems': stems,
    'daysLeft': daysLeft,
  };

  static DryingBatch fromJson(Map<String, dynamic> j) => DryingBatch(
    flowerId: j['flowerId'] as String,
    stems: (j['stems'] as num).toInt(),
    daysLeft: (j['daysLeft'] as num).toInt(),
  );
}

class StockBatch {
  StockBatch({
    required this.flowerId,
    required this.count,
    required this.freshnessLeft,
  });

  final String flowerId;
  int count;

  /// Days left before the stems wilt (1 = last fresh day).
  int freshnessLeft;

  Map<String, Object?> toJson() => {
    'flowerId': flowerId,
    'count': count,
    'freshnessLeft': freshnessLeft,
  };

  static StockBatch fromJson(Map<String, dynamic> j) => StockBatch(
    flowerId: j['flowerId'] as String,
    count: (j['count'] as num).toInt(),
    freshnessLeft: (j['freshnessLeft'] as num).toInt(),
  );
}

/// One saved customer review (spec_danh_gia.md "Dữ liệu mỗi nhận xét").
class ReviewRecord {
  const ReviewRecord({
    required this.day,
    required this.customerName,
    required this.avatarId,
    required this.occasionId,
    required this.stars,
    required this.comment,
    required this.outcome,
    this.stems = const {},
    this.paperId,
    this.ribbonId,
    this.online = false,
    this.deliveryIssue,
    this.replyText,
    this.customerReply,
    this.starRaised = false,
    this.byStaff = false,
    this.cardText,
  });

  final int day;
  final String customerName;
  final String avatarId;
  final String occasionId;
  final int stars;
  final String comment;

  /// great, okay, unhappy, leftUnserved or onlineMissed.
  final String outcome;
  final Map<String, int> stems;
  final String? paperId;
  final String? ribbonId;

  /// Online-order review (chip "Đơn online" instead of the occasion).
  final bool online;

  /// `late` ("Giao trễ") or `missed` ("Lỡ đơn"). Null for an on-time order.
  final String? deliveryIssue;

  /// Owner reply, at most 80 characters. Null until the player sends one.
  final String? replyText;

  /// What the customer wrote back after [replyText]. Null until then.
  final String? customerReply;

  /// The reply was an untouched sorry or improve suggestion and added 1 star.
  final bool starRaised;

  /// The florist (staff level 2) wrapped this bouquet, not the player.
  final bool byStaff;

  /// Note written on the bouquet. Null when the player skipped the card.
  final String? cardText;

  ReviewRecord copyWith({
    String? replyText,
    String? customerReply,
    int? stars,
    bool? starRaised,
  }) => ReviewRecord(
    day: day,
    customerName: customerName,
    avatarId: avatarId,
    occasionId: occasionId,
    stars: stars ?? this.stars,
    comment: comment,
    outcome: outcome,
    stems: stems,
    paperId: paperId,
    ribbonId: ribbonId,
    online: online,
    deliveryIssue: deliveryIssue,
    replyText: replyText ?? this.replyText,
    customerReply: customerReply ?? this.customerReply,
    starRaised: starRaised ?? this.starRaised,
    byStaff: byStaff,
    cardText: cardText,
  );

  Map<String, Object?> toJson() => {
    'day': day,
    'customerName': customerName,
    'avatarId': avatarId,
    'occasionId': occasionId,
    'stars': stars,
    'comment': comment,
    'outcome': outcome,
    'bouquet': {'stems': stems, 'paperId': paperId, 'ribbonId': ribbonId},
    'online': online,
    'deliveryIssue': deliveryIssue,
    if (replyText != null) 'replyText': replyText,
    if (customerReply != null) 'customerReply': customerReply,
    if (starRaised) 'starRaised': true,
    if (byStaff) 'byStaff': true,
    if (cardText != null) 'cardText': cardText,
  };

  static ReviewRecord fromJson(Map<String, dynamic> j) {
    final b = (j['bouquet'] as Map<String, dynamic>?) ?? const {};
    return ReviewRecord(
      day: (j['day'] as num).toInt(),
      customerName: j['customerName'] as String,
      // Older saves stored a number; those fall back to the placeholder.
      avatarId: j['avatarId'] is String ? j['avatarId'] as String : '',
      occasionId: j['occasionId'] as String,
      stars: (j['stars'] as num).toInt(),
      comment: j['comment'] as String,
      outcome: j['outcome'] as String,
      stems: {
        for (final e in ((b['stems'] as Map?) ?? const {}).entries)
          e.key as String: (e.value as num).toInt(),
      },
      paperId: b['paperId'] as String?,
      ribbonId: b['ribbonId'] as String?,
      online: j['online'] == true,
      deliveryIssue: j['deliveryIssue'] as String?,
      replyText: j['replyText'] as String?,
      customerReply: j['customerReply'] as String?,
      starRaised: j['starRaised'] == true,
      byStaff: j['byStaff'] == true,
      cardText: j['cardText'] as String?,
    );
  }
}

/// Horizontal bar across the shop, and the wooden display stand.
const barPotSlots = 5;
const displayPotSlots = 6;
const defaultPotId = 'sage';

/// A slot list of [length], missing entries filled with the free bucket.
List<String> fillPotSlots(List<String>? raw, int length) {
  final out = <String>[...?raw];
  while (out.length < length) {
    out.add(defaultPotId);
  }
  if (out.length > length) out.removeRange(length, out.length);
  return out;
}

/// Where the day loop is: market -> preparing -> open -> summary.
enum DayPhase { market, preparing, open, summary }

/// One garden bed. An empty [flowerId] is bare soil. [stage] 0 is the sprout,
/// 1 the leafy plant, 2 a bloom ready to cut. [nextAtMs] is when the next
/// watering comes due, in epoch milliseconds.
class GardenPlot {
  GardenPlot({
    this.tilled = false,
    this.flowerId,
    this.stage = 0,
    this.nextAtMs = 0,
  });

  bool tilled;
  String? flowerId;
  int stage;
  int nextAtMs;

  GardenPlot copy() => GardenPlot(
    tilled: tilled,
    flowerId: flowerId,
    stage: stage,
    nextAtMs: nextAtMs,
  );

  Map<String, Object?> toJson() => {
    'tilled': tilled,
    if (flowerId != null) 'flowerId': flowerId,
    if (stage != 0) 'stage': stage,
    if (nextAtMs != 0) 'nextAtMs': nextAtMs,
  };

  static GardenPlot fromJson(Map<String, dynamic> j) => GardenPlot(
    tilled: j['tilled'] == true,
    flowerId: j['flowerId'] as String?,
    stage: (j['stage'] as num?)?.toInt() ?? 0,
    nextAtMs: (j['nextAtMs'] as num?)?.toInt() ?? 0,
  );
}

/// [count] dry beds. Each one needs a shovel before it can be planted.
List<GardenPlot> freshGardenPlots(int count) => [
  for (var i = 0; i < count; i++) GardenPlot(),
];

/// One regular's story in the save (spec §9):
/// `{stepsDone: {step: stars|'poorEnding'|'skipped'}, unread: [step], retries}`
/// plus the days the visit rules need (block `unlock` keys).
class RegularProgress {
  RegularProgress({
    Map<int, Object>? stepsDone,
    List<int>? unread,
    this.retries = 0,
    Map<int, int>? doneDay,
    this.lastVisitDay = 0,
    this.retryAfterDay = 0,
    this.scheduledDay = 0,
    this.holidayDueDay = 0,
    this.inviteUnseen = false,
  }) : stepsDone = stepsDone ?? {},
       unread = unread ?? [],
       doneDay = doneDay ?? {};

  static const poorEnding = 'poorEnding';
  static const skipped = 'skipped';

  /// Step to review stars (4 or 5), or [poorEnding] / [skipped].
  final Map<int, Object> stepsDone;

  /// Letters not opened yet in the notebook.
  final List<int> unread;

  /// Failed tries of the current step.
  int retries;

  /// Game day each closed step was closed (`minGapDays`, anniversaries).
  final Map<int, int> doneDay;

  /// Last day this regular came in (`customerCooldownDays`). 0 = never.
  int lastVisitDay;

  /// After a failed or missed try: not before this day. 0 = no retry.
  int retryAfterDay;

  /// Day picked for a `scheduledDay` visit (the invitation). 0 = none yet.
  int scheduledDay;

  /// First day of the holiday the current step was due on. 0 = none.
  int holidayDueDay;

  /// A new invitation the notebook has not shown yet (badge).
  bool inviteUnseen;

  bool get met => stepsDone.isNotEmpty || retries > 0 || lastVisitDay > 0;

  Map<String, Object?> toJson() => {
    'stepsDone': {for (final e in stepsDone.entries) '${e.key}': e.value},
    if (unread.isNotEmpty) 'unread': unread,
    if (retries > 0) 'retries': retries,
    if (doneDay.isNotEmpty)
      'doneDay': {for (final e in doneDay.entries) '${e.key}': e.value},
    if (lastVisitDay > 0) 'lastVisitDay': lastVisitDay,
    if (retryAfterDay > 0) 'retryAfterDay': retryAfterDay,
    if (scheduledDay > 0) 'scheduledDay': scheduledDay,
    if (holidayDueDay > 0) 'holidayDueDay': holidayDueDay,
    if (inviteUnseen) 'inviteUnseen': true,
  };

  static RegularProgress fromJson(Map<String, dynamic> j) {
    int i(String k) => (j[k] as num?)?.toInt() ?? 0;
    return RegularProgress(
      stepsDone: {
        for (final e in ((j['stepsDone'] as Map?) ?? const {}).entries)
          if (int.tryParse('${e.key}') != null &&
              (e.value is num || e.value == poorEnding || e.value == skipped))
            int.parse('${e.key}'): e.value is num
                ? (e.value as num).toInt()
                : e.value as String,
      },
      unread: [
        for (final s in (j['unread'] as List?) ?? const [])
          if (s is num) s.toInt(),
      ],
      retries: i('retries'),
      doneDay: {
        for (final e in ((j['doneDay'] as Map?) ?? const {}).entries)
          if (int.tryParse('${e.key}') != null && e.value is num)
            int.parse('${e.key}'): (e.value as num).toInt(),
      },
      lastVisitDay: i('lastVisitDay'),
      retryAfterDay: i('retryAfterDay'),
      scheduledDay: i('scheduledDay'),
      holidayDueDay: i('holidayDueDay'),
      inviteUnseen: j['inviteUnseen'] == true,
    );
  }
}

/// Everything saved between sessions (browser localStorage on web).
///
/// Progress is committed only at day boundaries (spec_popup_va_mo_dau.md
/// "Tiến độ lưu tới sáng nay"): the save is always a start-of-day state in
/// the market phase. Leaving mid-day replays the day from that morning.
class GameState {
  GameState({
    required this.money,
    required this.day,
    required this.lifetimeBouquetsSold,
    required this.stock,
    required this.reviews,
    required this.goals,
    required this.metrics,
    required this.phase,
    this.elapsed = 0,
    List<double>? pendingArrivals,
    List<String>? recentOrderLines,
    Map<String, int>? upgradeLevels,
    List<String>? unlockedItems,
    this.adsDaysLeft = 0,
    this.tutorialDone = false,
    this.reviewIntroSeen = false,
    this.rankSeen = 1,
    Map<String, int>? shipperLevels,
    this.ordersFromDay = 0,
    this.dhtAck = 0,
    this.musicOn = true,
    this.sfxOn = true,
    this.ownerAvatar = defaultOwnerAvatar,
    this.ownerAvatarRev = 0,
    this.shopName,
    this.priceMultiplier = 1,
    this.shovels = 0,
    this.earlyClosesInARow = 0,
    bool hasCat = false,
    int petStage = 0,
    int petProgress = 0,
    int petFedDay = 0,
    List<OwnedPet>? pets,
    this.petIncome,
    this.petCharm,
    this.biscuits = 0,
    this.drops = 0,
    this.stones = 0,
    this.phaLe = 0,
    List<String>? petSeats,
    List<String>? petBowls,
    this.petSeat,
    this.petBowl,
    List<String>? ownedSkins,
    Map<String, String>? equippedSkins,
    this.appliedGiftId,
    this.strayCatSeen = false,
    Map<String, int>? seeds,
    List<GardenPlot>? plots,
    Map<String, int>? potCounts,
    Map<String, int>? petItems,
    List<String>? potShopSeenIds,
    List<String>? hiddenNotices,
    this.potShopHintShown = false,
    this.gachaIntroShown = false,
    this.gachaIconHidden = false,
    this.weatherFxOff = false,
    this.freshnessDebt = 0,
    this.gachaSeenWeek = -1,
    this.gachaReminderWeek = -1,
    this.gachaResetNoticeWeek = -1,
    List<String>? claimedSets,
    List<String>? barPots,
    List<String>? displayPots,
    List<int>? recentRevenue,
    this.lastBadEventDay = 0,
    this.lastMandatoryAdDay = 0,
    this.accountUid,
    this.appliedGrantId,
    this.saveSeed = 0,
    Map<String, RegularProgress>? regulars,
    this.lifetimeGreat = 0,
    this.lifetimeGreatMissing = false,
    this.notebookIntroSeen = false,
    this.dryingUnlocked = false,
    List<DryingBatch>? drying,
    Map<String, int>? driedStock,
  }) : drying = drying ?? [],
       driedStock = driedStock ?? {},
       pendingArrivals = pendingArrivals ?? [],
       regulars = regulars ?? {},
       seeds = seeds ?? {},
       plots = plots ?? [],
       potCounts = potCounts ?? {},
       petItems = petItems ?? {},
       potShopSeenIds = potShopSeenIds ?? [],
       hiddenNotices = hiddenNotices ?? [],
       claimedSets = claimedSets ?? [],
       barPots = fillPotSlots(barPots, barPotSlots),
       displayPots = fillPotSlots(displayPots, displayPotSlots),
       recentOrderLines = recentOrderLines ?? [],
       upgradeLevels = upgradeLevels ?? {},
       unlockedItems = unlockedItems ?? [],
       shipperLevels = shipperLevels ?? {},
       recentRevenue = recentRevenue ?? [],
       petSeats = petSeats ?? [],
       petBowls = petBowls ?? [],
       ownedSkins = ownedSkins ?? [],
       equippedSkins = equippedSkins ?? {},
       pets = pets ?? [] {
    // Older saves only knew the cat: it becomes an owned pet in both slots.
    if (hasCat && ownedPet(catPetId) == null) {
      this.pets.add(
        OwnedPet(
          id: catPetId,
          stage: petStage.clamp(0, 2),
          progress: petProgress.clamp(0, 100),
          fedDay: petFedDay,
        ),
      );
      petIncome ??= catPetId;
      petCharm ??= catPetId;
    }
    _fillSlots();
  }

  /// Public open. Beta saves (version 3 and older) do not load, on this
  /// device or from the cloud, so a beta morning cannot come back.
  static const schemaVersion = 4;

  /// spec_danh_gia.md: keep at most 50 reviews in the browser save.
  static const maxSavedReviews = 50;

  int money;
  int day;
  int lifetimeBouquetsSold;
  List<StockBatch> stock;

  /// Oldest first.
  List<ReviewRecord> reviews;
  List<DailyGoal> goals;
  DayMetrics metrics;
  DayPhase phase;

  /// Real seconds since the shop opened today.
  double elapsed;

  /// Arrival times (seconds since opening) not yet spawned today.
  List<double> pendingArrivals;

  /// Recently used request lines, for orders.json `noRepeatLast`.
  List<String> recentOrderLines;

  /// Upgrade id to owned level (missing = not owned).
  Map<String, int> upgradeLevels;

  /// Flower, paper and ribbon ids unlocked (start items included).
  List<String> unlockedItems;

  /// Days of the consumable ad left, today included (0 = not running).
  int adsDaysLeft;

  /// First-day tutorial finished or skipped (spec_popup_va_mo_dau.md §6).
  bool tutorialDone;

  /// The full review card has been shown once. Later sales use a short line.
  bool reviewIntroSeen;

  /// Highest shop rank already celebrated with the rank-up popup.
  int rankSeen;

  /// Shipper id to owned level (missing or 0 = not hired). Level 1 is the hire.
  Map<String, int> shipperLevels;

  /// First morning online orders appear. 0 = no shipper hired yet.
  int ordersFromDay;

  /// Đặt hoa trước: last server coin event (seq) already in [money].
  int dhtAck;

  /// Background music switch (spec_cai_dat.md). Default on.
  bool musicOn;

  /// Effect switch under the music switch. Default on; ambience counts.
  bool sfxOn;

  /// Preset id, `google`, or a Storage path from "Tải ảnh lên".
  String ownerAvatar;

  /// Cache-buster for an uploaded photo. 0 for presets.
  int ownerAvatarRev;

  /// Null on a save from before naming existed. The title screen asks once.
  String? shopName;

  /// Walk-in price level from Giá bán. 1 is the normal price. Old saves
  /// omit it and stay at 1.
  double priceMultiplier;

  /// Seed packets waiting to be planted, keyed by flower id.
  Map<String, int> seeds;

  /// Shovels waiting to turn a dry bed into fresh soil.
  int shovels;

  /// Days closed before the clock hit closing time, in a row. Two means the
  /// next open day must stay until closing time.
  int earlyClosesInARow;

  /// Pets the shop owns, in the order they arrived.
  List<OwnedPet> pets;

  /// Pet in the "Thu nhập" slot: only its abilities work.
  String? petIncome;

  /// Pet in the "Mị lực" slot (the charm board, later). May be the same
  /// pet as [petIncome].
  String? petCharm;

  OwnedPet? ownedPet(String id) {
    for (final pet in pets) {
      if (pet.id == id) return pet;
    }
    return null;
  }

  bool ownsPet(String id) => ownedPet(id) != null;

  /// Adds a pet at ấu thú. The very first pet takes both slots; after that
  /// the player decides in the slot picker, so a slot emptied on purpose
  /// stays empty. Returns false when it is already owned.
  bool addPet(String id, {int fedDay = 0}) {
    if (ownsPet(id)) return false;
    final first = pets.isEmpty;
    pets.add(OwnedPet(id: id, fedDay: fedDay));
    _fillSlots();
    if (first) {
      petIncome ??= id;
      petCharm ??= id;
    }
    return true;
  }

  /// Slots pointing at a pet no longer owned are cleared.
  void _fillSlots() {
    if (petIncome != null && !ownsPet(petIncome!)) petIncome = null;
    if (petCharm != null && !ownsPet(petCharm!)) petCharm = null;
  }

  OwnedPet? get _cat => ownedPet(catPetId);

  /// The cream cat. False until a gift, the day-5 stray, or a purchase.
  bool get hasCat => _cat != null;
  set hasCat(bool value) {
    if (value) {
      addPet(catPetId);
    } else {
      pets.removeWhere((p) => p.id == catPetId);
      _fillSlots();
    }
  }

  /// The cat's stage: 0 ấu thú, 1 lớn, 2 trưởng thành. 0 without a cat.
  int get petStage => _cat?.stage ?? 0;
  set petStage(int value) => _cat?.stage = value;

  /// The cat's bar, 0..100.
  int get petProgress => _cat?.progress ?? 0;
  set petProgress(int value) => _cat?.progress = value;

  /// Last morning the cat was fed.
  int get petFedDay => _cat?.fedDay ?? 0;
  set petFedDay(int value) => _cat?.fedDay = value;

  /// Bánh mật waiting to be eaten.
  int biscuits;

  /// Giọt hoa. Gifts and the mysterious guest both add these. Breakthrough
  /// spends them: 10, then 100. [stones] is an older save of the same thing.
  int drops;

  /// Older saves stored giọt hoa here. Counted with [drops] and folded in
  /// on the next breakthrough.
  int stones;

  /// Seat skins the player owns.
  List<String> petSeats;

  /// Bowl skins the player owns.
  List<String> petBowls;

  /// Seat on the floor. Null until the first cushion arrives.
  String? petSeat;

  /// Bowl on the floor. Null until the first bowl arrives.
  String? petBowl;

  /// Skin trang trí bought (shop slots and the toy/room background). The
  /// cushion and bowl keep their own lists [petSeats]/[petBowls].
  List<String> ownedSkins;

  /// Slot id -> skin id worn, for every slot but choNgoi/batAn ([petSeat],
  /// [petBowl]). A missing slot wears its free skin.
  Map<String, String> equippedSkins;

  /// Last gift shipment already added. The same id does nothing again.
  String? appliedGiftId;

  /// Pha lê held. Only rewards add it (no shop yet). Old saves load 0.
  int phaLe;

  /// The day-5 stray kitten was already accepted or turned away.
  bool strayCatSeen;

  /// Sổ tay khách quen: progress per regular id (spec §9).
  Map<String, RegularProgress> regulars;

  /// Great bouquets since the start (`minLifetimeGreat`). Saves from before
  /// the notebook start at 0.
  int lifetimeGreat;

  /// Not saved: the save is from before the notebook (no `lifetimeGreat`).
  /// The session fills [lifetimeGreat] in (`bonusExtra.lifetimeGreatMigration`).
  bool lifetimeGreatMissing;

  /// The "Sổ tay khách quen" unlock popup was shown.
  bool notebookIntroSeen;

  /// Hoa sắp héo: "Giàn phơi hoa" bought.
  bool dryingUnlocked;

  /// Stems on the drying rack (dried stems they will give).
  List<DryingBatch> drying;

  /// Dried stems on the "Kệ hoa khô", by flower id. Never wilt.
  Map<String, int> driedStock;

  /// Garden beds. An old save leaves this empty; the session fills it.
  List<GardenPlot> plots;

  /// Pot id to copies bought. The free sage bucket is not stored here.
  Map<String, int> potCounts;

  /// Pet item id to copies owned (worn or not). Nothing hands items out yet.
  Map<String, int> petItems;

  /// Pots on sale the player has already seen in Tiệm Chậu Hoa. A pot on
  /// sale that is not here lights the red dot on Bản đồ → Tiệm Chậu Hoa.
  List<String> potShopSeenIds;

  /// Tin tức the player removed (notice ids, oldest first, at most
  /// [maxHiddenNotices]). Kept in the save so a removed notice stays removed on
  /// every device of the account, not only in this browser.
  List<String> hiddenNotices;

  /// The one-time reminder about Tiệm Chậu Hoa (hint box or Tổng kết card)
  /// has been shown, or the player found the shop by themselves.
  bool potShopHintShown;

  /// Vòng quay tuần: the one-time intro popup was closed (never again).
  bool gachaIntroShown;

  /// Ẩn biểu tượng Vòng quay trên màn tiệm (Cài đặt).
  bool gachaIconHidden;

  /// Hiệu ứng thời tiết off (Cài đặt): no overlay; weather still counts.
  bool weatherFxOff;

  /// Thời tiết `apply.wiltSpeed`: fraction of a freshness point carried.
  double freshnessDebt;

  /// Rotation week the wheel was last opened in (-1 never): the red dot
  /// shows until the new week is opened.
  int gachaSeenWeek;

  /// Week `spin.pity.reminder` / `spin.pity.reset_notice` were shown in.
  int gachaReminderWeek;
  int gachaResetNoticeWeek;

  /// Pot collections (`potCollections` ids) whose reward was claimed.
  List<String> claimedSets;

  /// Pot id in each of the 5 horizontal-bar slots.
  List<String> barPots;

  /// Pot id in each of the 6 display-shelf slots.
  List<String> displayPots;

  /// Revenue of the last three open days, oldest first. Event prices use this.
  List<int> recentRevenue;

  /// Day number of the last bad event. 0 means none yet.
  int lastBadEventDay;

  /// Last game day whose 5-day mandatory ad gate was satisfied. 0 means none yet.
  int lastMandatoryAdDay;

  /// Google account this morning belongs to. Null until someone signs in.
  String? accountUid;

  /// Last compensation id already added into [money]. A repeat of the same
  /// id does nothing, so a later login cannot pay it twice.
  String? appliedGrantId;

  /// Made once per save (new game, or backfilled on an old save). Daily
  /// market prices hash it so a reload shows the same prices. Players can
  /// read and edit it: never use it for leaderboards or events.
  /// 0 = not made yet.
  int saveSeed;

  static const defaultOwnerAvatar = 'minh_anh';

  void addReview(ReviewRecord r) {
    reviews.add(r);
    if (reviews.length > maxSavedReviews) {
      reviews.removeRange(0, reviews.length - maxSavedReviews);
    }
  }

  Map<String, Object?> toJson() => {
    'version': schemaVersion,
    'money': money,
    'day': day,
    'lifetimeBouquetsSold': lifetimeBouquetsSold,
    'stock': [for (final s in stock) s.toJson()],
    'reviews': [for (final r in reviews) r.toJson()],
    'goals': [for (final g in goals) g.toJson()],
    'metrics': metrics.toJson(),
    'phase': phase.name,
    'elapsed': elapsed,
    'pendingArrivals': pendingArrivals,
    'recentOrderLines': recentOrderLines,
    'upgradeLevels': upgradeLevels,
    'unlockedItems': unlockedItems,
    'adsDaysLeft': adsDaysLeft,
    'tutorialDone': tutorialDone,
    'reviewIntroSeen': reviewIntroSeen,
    'rankSeen': rankSeen,
    'shipperLevels': shipperLevels,
    'ordersFromDay': ordersFromDay,
    'dhtAck': dhtAck,
    'musicOn': musicOn,
    'sfxOn': sfxOn,
    'ownerAvatar': ownerAvatar,
    'ownerAvatarRev': ownerAvatarRev,
    if (shopName != null) 'shopName': shopName,
    'priceMultiplier': priceMultiplier,
    if (seeds.isNotEmpty) 'seeds': seeds,
    if (shovels > 0) 'shovels': shovels,
    if (earlyClosesInARow > 0) 'earlyClosesInARow': earlyClosesInARow,
    if (pets.isNotEmpty) 'pets': [for (final p in pets) p.toJson()],
    if (petIncome != null) 'petIncome': petIncome,
    if (petCharm != null) 'petCharm': petCharm,
    // The cat also keeps its old keys so an older build still finds it.
    if (hasCat) 'hasCat': true,
    if (petStage > 0) 'petStage': petStage,
    if (petProgress > 0) 'petProgress': petProgress,
    if (petFedDay > 0) 'petFedDay': petFedDay,
    if (biscuits > 0) 'biscuits': biscuits,
    if (drops > 0) 'drops': drops,
    if (stones > 0) 'stones': stones,
    if (phaLe > 0) 'phaLe': phaLe,
    if (petSeats.isNotEmpty) 'petSeats': petSeats,
    if (petBowls.isNotEmpty) 'petBowls': petBowls,
    if (petSeat != null) 'petSeat': petSeat,
    if (petBowl != null) 'petBowl': petBowl,
    if (ownedSkins.isNotEmpty) 'ownedSkins': ownedSkins,
    if (equippedSkins.isNotEmpty) 'equippedSkins': equippedSkins,
    if (appliedGiftId != null) 'appliedGiftId': appliedGiftId,
    if (strayCatSeen) 'strayCatSeen': true,
    if (regulars.isNotEmpty)
      'regulars': {for (final r in regulars.entries) r.key: r.value.toJson()},
    'lifetimeGreat': lifetimeGreat,
    if (notebookIntroSeen) 'notebookIntroSeen': true,
    if (dryingUnlocked) 'dryingUnlocked': true,
    if (drying.isNotEmpty) 'drying': [for (final d in drying) d.toJson()],
    if (driedStock.isNotEmpty) 'driedStock': driedStock,
    'plots': [for (final p in plots) p.toJson()],
    if (potCounts.isNotEmpty) 'potCounts': potCounts,
    if (petItems.isNotEmpty) 'petItems': petItems,
    if (potShopSeenIds.isNotEmpty) 'potShopSeenIds': potShopSeenIds,
    if (hiddenNotices.isNotEmpty) 'hiddenNotices': hiddenNotices,
    if (potShopHintShown) 'potShopHintShown': true,
    if (gachaIntroShown) 'gachaIntroShown': true,
    if (gachaIconHidden) 'gachaIconHidden': true,
    if (weatherFxOff) 'weatherFxOff': true,
    if (freshnessDebt != 0) 'freshnessDebt': freshnessDebt,
    if (gachaSeenWeek >= 0) 'gachaSeenWeek': gachaSeenWeek,
    if (gachaReminderWeek >= 0) 'gachaReminderWeek': gachaReminderWeek,
    if (gachaResetNoticeWeek >= 0) 'gachaResetNoticeWeek': gachaResetNoticeWeek,
    if (claimedSets.isNotEmpty) 'claimedSets': claimedSets,
    'barPots': barPots,
    'displayPots': displayPots,
    if (recentRevenue.isNotEmpty) 'recentRevenue': recentRevenue,
    if (lastBadEventDay > 0) 'lastBadEventDay': lastBadEventDay,
    if (lastMandatoryAdDay > 0) 'lastMandatoryAdDay': lastMandatoryAdDay,
    if (accountUid != null) 'accountUid': accountUid,
    if (appliedGrantId != null) 'appliedGrantId': appliedGrantId,
    if (saveSeed != 0) 'saveSeed': saveSeed,
  };

  String encode() => jsonEncode(toJson());

  /// Missing, corrupt, or older-format data returns null (= new game).
  static GameState? decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final j = jsonDecode(raw);
      if (j is! Map<String, dynamic>) return null;
      final version = j['version'];
      if (version != schemaVersion) return null;
      return GameState(
        money: (j['money'] as num).toInt(),
        day: (j['day'] as num).toInt(),
        lifetimeBouquetsSold: (j['lifetimeBouquetsSold'] as num).toInt(),
        stock: [
          for (final s in j['stock'] as List)
            StockBatch.fromJson(s as Map<String, dynamic>),
        ],
        reviews: [
          for (final r in j['reviews'] as List)
            ReviewRecord.fromJson(r as Map<String, dynamic>),
        ],
        goals: [
          for (final g in j['goals'] as List)
            DailyGoal.fromJson(g as Map<String, dynamic>),
        ],
        metrics: DayMetrics.fromJson(j['metrics'] as Map<String, dynamic>),
        phase: DayPhase.values.byName(j['phase'] as String),
        elapsed: (j['elapsed'] as num).toDouble(),
        pendingArrivals: [
          for (final t in j['pendingArrivals'] as List) (t as num).toDouble(),
        ],
        recentOrderLines: (j['recentOrderLines'] as List).cast<String>(),
        upgradeLevels: {
          for (final e in (j['upgradeLevels'] as Map).entries)
            e.key as String: (e.value as num).toInt(),
        },
        unlockedItems: (j['unlockedItems'] as List).cast<String>(),
        adsDaysLeft: (j['adsDaysLeft'] as num).toInt(),
        tutorialDone: j['tutorialDone'] == true,
        reviewIntroSeen: j['reviewIntroSeen'] == true,
        rankSeen: (j['rankSeen'] as num?)?.toInt() ?? 1,
        shipperLevels: {
          for (final e in ((j['shipperLevels'] as Map?) ?? const {}).entries)
            e.key as String: (e.value as num).toInt(),
        },
        ordersFromDay: (j['ordersFromDay'] as num?)?.toInt() ?? 0,
        dhtAck: (j['dhtAck'] as num?)?.toInt() ?? 0,
        musicOn: j['musicOn'] != false,
        sfxOn: j['sfxOn'] != false,
        ownerAvatar:
            j['ownerAvatar'] is String &&
                (j['ownerAvatar'] as String).isNotEmpty
            ? j['ownerAvatar'] as String
            : defaultOwnerAvatar,
        ownerAvatarRev: (j['ownerAvatarRev'] as num?)?.toInt() ?? 0,
        potCounts: {
          for (final e in ((j['potCounts'] as Map?) ?? const {}).entries)
            e.key as String: (e.value as num).toInt(),
        },
        petItems: {
          for (final e in ((j['petItems'] as Map?) ?? const {}).entries)
            if (e.key is String && e.value is num && (e.value as num) > 0)
              e.key as String: (e.value as num).toInt(),
        },
        potShopSeenIds: [
          for (final id in (j['potShopSeenIds'] as List?) ?? const [])
            if (id is String) id,
        ],
        hiddenNotices: lastHiddenNotices([
          for (final id in (j['hiddenNotices'] as List?) ?? const [])
            if (id is String && id.isNotEmpty && id.length <= 80) id,
        ]),
        potShopHintShown: j['potShopHintShown'] == true,
        gachaIntroShown: j['gachaIntroShown'] == true,
        gachaIconHidden: j['gachaIconHidden'] == true,
        weatherFxOff: j['weatherFxOff'] == true,
        freshnessDebt: (j['freshnessDebt'] as num?)?.toDouble() ?? 0,
        gachaSeenWeek: j['gachaSeenWeek'] is num
            ? (j['gachaSeenWeek'] as num).toInt()
            : -1,
        gachaReminderWeek: j['gachaReminderWeek'] is num
            ? (j['gachaReminderWeek'] as num).toInt()
            : -1,
        gachaResetNoticeWeek: j['gachaResetNoticeWeek'] is num
            ? (j['gachaResetNoticeWeek'] as num).toInt()
            : -1,
        claimedSets: [
          for (final id in (j['claimedSets'] as List?) ?? const [])
            if (id is String) id,
        ],
        barPots: (j['barPots'] as List?)?.cast<String>(),
        displayPots: (j['displayPots'] as List?)?.cast<String>(),
        recentRevenue: [
          for (final n in (j['recentRevenue'] as List?) ?? const [])
            (n as num).toInt(),
        ],
        lastBadEventDay: (j['lastBadEventDay'] as num?)?.toInt() ?? 0,
        lastMandatoryAdDay: (j['lastMandatoryAdDay'] as num?)?.toInt() ?? 0,
        saveSeed: (j['saveSeed'] as num?)?.toInt() ?? 0,
        accountUid:
            j['accountUid'] is String && (j['accountUid'] as String).isNotEmpty
            ? j['accountUid'] as String
            : null,
        appliedGrantId:
            j['appliedGrantId'] is String &&
                (j['appliedGrantId'] as String).isNotEmpty
            ? j['appliedGrantId'] as String
            : null,
        shopName:
            j['shopName'] is String && (j['shopName'] as String).isNotEmpty
            ? j['shopName'] as String
            : null,
        priceMultiplier: (j['priceMultiplier'] as num?)?.toDouble() ?? 1,
        shovels: (j['shovels'] as num?)?.toInt() ?? 0,
        earlyClosesInARow: (j['earlyClosesInARow'] as num?)?.toInt() ?? 0,
        // `pets` wins; a save without it migrates the cat (hasCat).
        pets: j['pets'] is List
            ? [for (final p in j['pets'] as List) ?OwnedPet.fromJson(p)]
            : null,
        hasCat: j['pets'] is! List && j['hasCat'] == true,
        petStage: (j['petStage'] as num?)?.toInt() ?? 0,
        petProgress: (j['petProgress'] as num?)?.toInt() ?? 0,
        petFedDay: (j['petFedDay'] as num?)?.toInt() ?? 0,
        petIncome: j['petIncome'] is String ? j['petIncome'] as String : null,
        petCharm: j['petCharm'] is String ? j['petCharm'] as String : null,
        biscuits: (j['biscuits'] as num?)?.toInt() ?? 0,
        drops: (j['drops'] as num?)?.toInt() ?? 0,
        stones: (j['stones'] as num?)?.toInt() ?? 0,
        phaLe: j['phaLe'] is num && (j['phaLe'] as num) > 0
            ? (j['phaLe'] as num).toInt()
            : 0,
        petSeats: [
          for (final id in (j['petSeats'] as List?) ?? const [])
            if (id is String) skinIdOf(id),
        ],
        petBowls: [
          for (final id in (j['petBowls'] as List?) ?? const [])
            if (id is String) skinIdOf(id),
        ],
        petSeat: j['petSeat'] is String && (j['petSeat'] as String).isNotEmpty
            ? skinIdOf(j['petSeat'] as String)
            : null,
        petBowl: j['petBowl'] is String && (j['petBowl'] as String).isNotEmpty
            ? skinIdOf(j['petBowl'] as String)
            : null,
        ownedSkins: [
          for (final id in (j['ownedSkins'] as List?) ?? const [])
            if (id is String) skinIdOf(id),
        ],
        // Pot frames were worn under `khungChau`; they are avatar frames now.
        equippedSkins: {
          for (final e in ((j['equippedSkins'] as Map?) ?? const {}).entries)
            if (e.key is String && e.value is String)
              (e.key == legacyFrameSlot
                  ? skinAvatarFrameSlot
                  : e.key as String): skinIdOf(
                e.value as String,
              ),
        },
        appliedGiftId:
            j['appliedGiftId'] is String &&
                (j['appliedGiftId'] as String).isNotEmpty
            ? j['appliedGiftId'] as String
            : null,
        strayCatSeen: j['strayCatSeen'] == true,
        regulars: {
          for (final r in ((j['regulars'] as Map?) ?? const {}).entries)
            if (r.value is Map)
              r.key as String: RegularProgress.fromJson(
                (r.value as Map).cast<String, dynamic>(),
              ),
        },
        lifetimeGreat: (j['lifetimeGreat'] as num?)?.toInt() ?? 0,
        lifetimeGreatMissing: j['lifetimeGreat'] is! num,
        notebookIntroSeen: j['notebookIntroSeen'] == true,
        dryingUnlocked: j['dryingUnlocked'] == true,
        drying: [
          for (final d in (j['drying'] as List?) ?? const [])
            if (d is Map) DryingBatch.fromJson(d.cast<String, dynamic>()),
        ],
        driedStock: {
          for (final e in ((j['driedStock'] as Map?) ?? const {}).entries)
            if ((e.value as num).toInt() > 0)
              e.key as String: (e.value as num).toInt(),
        },
        seeds: {
          for (final e in ((j['seeds'] as Map?) ?? const {}).entries)
            if ((e.value as num).toInt() > 0)
              e.key as String: (e.value as num).toInt(),
        },
        plots: [
          for (final p in (j['plots'] as List?) ?? const [])
            GardenPlot.fromJson(p as Map<String, dynamic>),
        ],
      );
    } catch (_) {
      return null;
    }
  }
}

/// True for a beta morning. The public client starts that account over.
bool preLaunchProgress(Object? version) =>
    version is num && version < GameState.schemaVersion;
