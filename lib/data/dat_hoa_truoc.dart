import 'dart:convert';

/// Đặt hoa trước: economy.json `datHoaTruoc` (Hà Phương). Only what the
/// client shows or gates on; the server owns every amount
/// (functions/dat_hoa_truoc.js).
class DhtWindow {
  const DhtWindow({
    required this.id,
    required this.fromHour,
    required this.toHour,
  });

  final String id;
  final int fromHour;
  final int toHour;
}

class DhtConfig {
  const DhtConfig({
    required this.minShopRank,
    required this.minShippers,
    required this.minDay,
    required this.cap,
    required this.maxActive,
    required this.windows,
    required this.depositFraction,
    required this.premiumWrapChance,
    required this.earlyHours,
    required this.graceHours,
    required this.lateBeyondPayFactor,
    required this.lateCancelPenaltyFraction,
    required this.freeCancelBeforeDays,
    required this.maxCancelsPerWeek,
  });

  final int minShopRank;
  final int minShippers;
  final int minDay;
  final int cap;
  final int maxActive;
  final List<DhtWindow> windows;
  final double depositFraction;
  final double premiumWrapChance;
  final double earlyHours;
  final double graceHours;
  final double lateBeyondPayFactor;
  final double lateCancelPenaltyFraction;
  final int freeCancelBeforeDays;
  final int maxCancelsPerWeek;

  /// unlock `_note`: "Ngày 6 hiện thẻ giới thiệu" = the day before minDay.
  int get introDay => minDay - 1;

  DhtWindow window(String id) =>
      windows.firstWhere((w) => w.id == id, orElse: () => windows.first);

  static DhtConfig? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final u = raw['unlock'] as Map<String, dynamic>;
    final p = raw['perDay'] as Map<String, dynamic>;
    final lt = raw['leadTime'] as Map<String, dynamic>;
    final on = raw['onTime'] as Map<String, dynamic>;
    final late = raw['late'] as Map<String, dynamic>;
    final c = raw['cancel'] as Map<String, dynamic>;
    num n(Map<String, dynamic> m, String k) => m[k] as num;
    return DhtConfig(
      minShopRank: n(u, 'minShopRank').toInt(),
      minShippers: n(u, 'minShippers').toInt(),
      minDay: n(u, 'minDay').toInt(),
      cap: n(p, 'cap').toInt(),
      maxActive: n(p, 'maxActive').toInt(),
      windows: [
        for (final w in lt['windows'] as List)
          DhtWindow(
            id: w['id'] as String,
            fromHour: (w['fromHour'] as num).toInt(),
            toHour: (w['toHour'] as num).toInt(),
          ),
      ],
      depositFraction: n(
        raw['payment'] as Map<String, dynamic>,
        'depositFraction',
      ).toDouble(),
      premiumWrapChance: n(
        raw['bouquet'] as Map<String, dynamic>,
        'premiumWrapChance',
      ).toDouble(),
      earlyHours: n(on, 'earlyHours').toDouble(),
      graceHours: n(late, 'graceHours').toDouble(),
      lateBeyondPayFactor: n(
        late['lateBeyondGrace'] as Map<String, dynamic>,
        'payFactor',
      ).toDouble(),
      lateCancelPenaltyFraction: n(
        c,
        'playerLateCancelPenaltyFraction',
      ).toDouble(),
      freeCancelBeforeDays: n(c, 'playerFreeCancelBeforeDays').toInt(),
      maxCancelsPerWeek: n(c, 'maxPlayerCancelsPerWeek').toInt(),
    );
  }
}

/// Nhất's dat_hoa_truoc_vi.json (v12). `{token}`s are filled by code.
class DhtText {
  const DhtText(this._m);

  static const asset = 'assets/data/dat_hoa_truoc_strings.json';
  static const empty = DhtText({});

  final Map<String, String> _m;

  static DhtText parse(String json) => DhtText({
    for (final e in (jsonDecode(json) as Map<String, dynamic>).entries)
      if (!e.key.startsWith('_') && e.value is String) e.key: e.value as String,
  });

  String t(String key, [Map<String, Object> args = const {}]) {
    var s = _m[key] ?? key;
    for (final a in args.entries) {
      s = s.replaceAll('{${a.key}}', '${a.value}');
    }
    return s;
  }
}
