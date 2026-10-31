import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Phú's Season Pass skin (assets/images/season_pass/, 31/10).
abstract final class SpArt {
  static const _dir = 'assets/images/season_pass/';
  static const nen = '${_dir}pass_nen.webp';
  static const banner = '${_dir}pass_banner.webp';
  static const cellFree = '${_dir}pass_o_thuong.webp';
  static const cellPremium = '${_dir}pass_o_cao_cap.webp';
  static const cellPremiumLocked = '${_dir}pass_o_cao_cap_khoa.webp';
  static const claimed = '${_dir}pass_da_nhan.webp';
  static const lock = '${_dir}pass_o_khoa.webp';
  static const tierBadge = '${_dir}pass_huy_hieu_bac.webp';
  static const barTrack = '${_dir}pass_thanh_nen.webp';
  static const barFill = '${_dir}pass_thanh_day.webp';
  static const buyButton = '${_dir}pass_nut_mua_cao_cap.webp';
  static const missionCard = '${_dir}pass_the_nhiem_vu.webp';
  static const tabs = '${_dir}pass_tab.webp';

  /// Stretchable source columns (px) of each sliced piece; the rest keeps
  /// its shape (flowers, gold ornaments), scaled to the drawn height.
  static const bannerStretch = [(150.0, 330.0)];
  static const trackStretch = [(70.0, 450.0)];
  static const fillStretch = [(60.0, 330.0)];
  static const buyStretch = [(80.0, 160.0), (240.0, 320.0)];
  static const cardStretch = [(45.0, 110.0)];
  // Rows of pass_the_nhiem_vu between the top leaves and the rose, and the
  // source-pixel scale of its corners when used as a dialog (9-slice).
  static const cardVStretch = [(50.0, 135.0)];
  static const dialogScale = 0.8;

  /// One half of pass_tab (174 px), the ornament in the middle kept.
  static const tabStretch = [(12.0, 60.0), (114.0, 160.0)];

  /// Inner (fillable) span of pass_thanh_nen, as fractions of its width.
  static const trackInnerLeft = 38 / 519;
  static const trackInnerRight = 482 / 519;
}

/// Draws [asset] (or the [half] of it: 0 left, 1 right) into its box,
/// stretching only the [stretch] source columns horizontally; the height is
/// always the box height. [clipRight] (0..1 of the box width) cuts it off
/// on the right (the progress fill). Draws nothing until loaded or when
/// the file is missing, so a test without art stays quiet.
class SpSliced extends StatefulWidget {
  const SpSliced(
    this.asset, {
    super.key,
    this.stretch = const [],
    this.half,
    this.clipRight,
    this.vstretch = const [],
    this.scale,
    this.child,
  });

  final String asset;
  final List<(double, double)> stretch;
  final int? half;
  final double? clipRight;

  /// Source rows to stretch vertically (9-slice); empty: the height is
  /// always the box height.
  final List<(double, double)> vstretch;

  /// Box pixels per source pixel for the fixed pieces of a 9-slice.
  final double? scale;
  final Widget? child;

  @override
  State<SpSliced> createState() => _SpSlicedState();
}

class _SpSlicedState extends State<SpSliced> {
  ImageStream? _stream;
  ImageInfo? _info;
  late final _listener = ImageStreamListener((info, _) {
    if (mounted) setState(() => _info = info);
  }, onError: (_, _) {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(SpSliced old) {
    super.didUpdateWidget(old);
    if (old.asset != widget.asset) _resolve();
  }

  void _resolve() {
    final s = AssetImage(
      widget.asset,
    ).resolve(createLocalImageConfiguration(context));
    if (s.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = s..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _SlicePainter(
      _info?.image,
      widget.stretch,
      widget.half,
      widget.clipRight,
      widget.vstretch,
      widget.scale,
    ),
    child: widget.child,
  );
}

class _SlicePainter extends CustomPainter {
  _SlicePainter(
    this.img,
    this.stretch,
    this.half,
    this.clipRight, [
    this.vstretch = const [],
    this.scale,
  ]);

  final List<(double, double)> vstretch;
  final double? scale;

  static List<(double, double, bool)> _cuts(
    List<(double, double)> st,
    double len,
  ) {
    final cuts = <(double, double, bool)>[];
    var at = 0.0;
    for (final (a, b) in st) {
      if (a > at) cuts.add((at, a, false));
      cuts.add((a, b, true));
      at = b;
    }
    if (at < len) cuts.add((at, len, false));
    return cuts;
  }

  /// Destination sizes of [cuts]: fixed pieces at [k], stretched ones
  /// share what is left of [size] (all shrink alike if nothing is left).
  static List<double> _sizes(
    List<(double, double, bool)> cuts,
    double k,
    double size,
  ) {
    final fixed = cuts.where((c) => !c.$3).fold(0.0, (s, c) => s + c.$2 - c.$1);
    final flex = cuts.where((c) => c.$3).fold(0.0, (s, c) => s + c.$2 - c.$1);
    final room = size - fixed * k;
    if (flex == 0 || room < 0) {
      final all = fixed + flex;
      return [for (final c in cuts) (c.$2 - c.$1) * size / all];
    }
    return [
      for (final c in cuts)
        c.$3 ? room * (c.$2 - c.$1) / flex : (c.$2 - c.$1) * k,
    ];
  }

  void _paint9(Canvas canvas, Size size, ui.Image im) {
    final w = im.width.toDouble(), h = im.height.toDouble();
    final k = scale ?? 1;
    final xs = _cuts(stretch, w), ys = _cuts(vstretch, h);
    final dws = _sizes(xs, k, size.width), dhs = _sizes(ys, k, size.height);
    final paint = Paint()..filterQuality = FilterQuality.medium;
    var dy = 0.0;
    for (var j = 0; j < ys.length; j++) {
      var dx = 0.0;
      for (var i = 0; i < xs.length; i++) {
        canvas.drawImageRect(
          im,
          Rect.fromLTRB(xs[i].$1, ys[j].$1, xs[i].$2, ys[j].$2),
          Rect.fromLTWH(dx, dy, dws[i] + 0.5, dhs[j] + 0.5),
          paint,
        );
        dx += dws[i];
      }
      dy += dhs[j];
    }
  }

  final ui.Image? img;
  final List<(double, double)> stretch;
  final int? half;
  final double? clipRight;

  @override
  void paint(Canvas canvas, Size size) {
    final im = img;
    if (im == null || size.isEmpty) return;
    if (vstretch.isNotEmpty) return _paint9(canvas, size, im);
    final h = im.height.toDouble();
    final full = im.width.toDouble();
    final w = half == null ? full : full / 2;
    final x0 = half == 1 ? full / 2 : 0.0;
    // Source columns: fixed pieces between the stretch ranges.
    final cuts = <(double, double, bool)>[];
    var at = 0.0;
    for (final (a, b) in stretch) {
      if (a > at) cuts.add((at, a, false));
      cuts.add((a, b, true));
      at = b;
    }
    if (at < w) cuts.add((at, w, false));
    var k = size.height / h;
    final fixed = cuts.where((c) => !c.$3).fold(0.0, (s, c) => s + c.$2 - c.$1);
    final flex = cuts.where((c) => c.$3).fold(0.0, (s, c) => s + c.$2 - c.$1);
    final squeeze = fixed * k > size.width || flex == 0;
    if (squeeze) k = size.width / w;
    final room = size.width - fixed * k;
    canvas.save();
    if (clipRight != null) {
      canvas.clipRect(
        Rect.fromLTWH(0, 0, size.width * clipRight!.clamp(0, 1), size.height),
      );
    }
    final paint = Paint()..filterQuality = FilterQuality.medium;
    var dx = 0.0;
    for (final (a, b, s) in cuts) {
      final dw = s && !squeeze ? room * (b - a) / flex : (b - a) * k;
      canvas.drawImageRect(
        im,
        Rect.fromLTRB(x0 + a, 0, x0 + b, h),
        // +0.5: no hairline seams between pieces.
        Rect.fromLTWH(dx, 0, dw + 0.5, size.height),
        paint,
      );
      dx += dw;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SlicePainter old) =>
      old.img != img ||
      old.half != half ||
      old.clipRight != clipRight ||
      old.vstretch != vstretch ||
      old.scale != scale ||
      old.stretch != stretch;
}

/// A whole picture filling its box (cells, badge, overlays); nothing when
/// the file is missing.
class SpPic extends StatelessWidget {
  const SpPic(this.asset, {super.key, this.fit = BoxFit.fill});

  final String asset;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => Image.asset(
    asset,
    fit: fit,
    filterQuality: FilterQuality.medium,
    errorBuilder: (_, _, _) => const SizedBox.shrink(),
  );
}
