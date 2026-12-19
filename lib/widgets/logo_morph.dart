import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Draws the SawAI wordmark turning into the app icon.
///
/// [progress] runs 0 → 1 over [LogoMorphPainter.duration]:
///   100–700 ms    w, a, S fold into the A (easeInCubic, 70 ms apart)
///   100–520 ms    I slides behind the A (easeInCubic)
///   100–600 ms    gradient tightens from "AI" to the A (easeInOutCubic)
///   200–480 ms    road dashes shrink away (easeInCubic)
///   250–1100 ms   A moves to the centre and grows (easeInOutCubic)
///   640–1400 ms   tile grows from a circle (easeOutBack), corners settle 800–1400
///   950–1600 ms   glow and shadow fade in (easeInOutCubic)
///   1150–1790 ms  dashes pop back, top to bottom (easeOutBack, 120 ms apart)
///
/// Shapes come straight from sawai_logo.svg and sawai_icon.svg, so the last
/// frame matches the app icon. Everything is drawn in "stage units": the
/// wordmark is 972 units wide and the finished tile is 420.
class LogoMorphPainter extends CustomPainter {
  LogoMorphPainter(this.progress, {this.ink = navy}) : super(repaint: progress);

  final Animation<double> progress;

  /// Wordmark colour outside the tile (navy on a light screen).
  final Color ink;

  static const duration = Duration(milliseconds: 2000);

  static const navy = Color(0xFF161A3A);
  static const _orange = Color(0xFFFF7A3D);
  static const _pink = Color(0xFFEC4B7C);
  static const _violet = Color(0xFF6C47FF);
  static const _amber = Color(0xFFFFB224);

  // Wordmark units → stage units. Glyphs span x 36..4028 (centre 2032);
  // the A is centred on (3267.6, -375).
  static const _sw = 0.2434;
  static const _si = 0.72 * 420 / 1024; // A scale inside the icon
  static const _ax0 = (3267.6 - 2032) * _sw;
  static const _tile = 420.0;

  // (path, centre x, start ms, end ms)
  static final _letters = [
    (_svgPath(_dS), 422.5, 240.0, 700.0),
    (_svgPath(_da), 1251.0, 170.0, 630.0),
    (_svgPath(_dw), 2239.0, 100.0, 560.0),
  ];
  static final _aLeft = _svgPath('M2790 0L3011.5 0L3267.6 -402.2L3267.6 -750Z');
  static final _aRight = _svgPath('M3745.2 0L3523.7 0L3267.6 -402.2L3267.6 -750Z');
  static final _iBar = _svgPath('M3820.2 -750H4027.8V0H3820.2Z');

  // Road dashes, top to bottom: (shape, pop-in start ms)
  static final _dashes = [
    (RRect.fromLTRBR(3253.1, -337.8, 3282.2, -277.5, const Radius.circular(14.5)), 1150.0),
    (RRect.fromLTRBR(3247.9, -241.3, 3287.3, -160.9, const Radius.circular(19.7)), 1270.0),
    (RRect.fromLTRBR(3241.6, -120.6, 3293.5, -16.0, const Radius.circular(25.9)), 1390.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value * duration.inMilliseconds;
    final k = math.min(size.width * 0.68 / 972, 0.36); // stage units → pixels
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(k);

    // The A slides to the centre and grows to its size in the icon.
    final q = Curves.easeInOutCubic.transform(_seg(t, 250, 1100));
    final ax = _lerp(_ax0, 0, q), sa = _lerp(_sw, _si, q);

    // Tile: grows from a circle with a little overshoot, then the corners
    // settle to the icon's radius (230 of 1024).
    final z = math.max(0.0, _tile * Curves.easeOutBack.transform(_seg(t, 640, 1400)));
    final rr = _lerp(.5, 230 / 1024, Curves.easeInOutCubic.transform(_seg(t, 800, 1400)));
    final tile = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(ax, 0), width: z, height: z),
      Radius.circular(z * rr),
    );
    if (z > 0) {
      final shade = Curves.easeInOutCubic.transform(_seg(t, 1000, 1600));
      if (shade > 0) _shadow(canvas, Offset(ax, z / 2 + 16), z * .44, z * .07, shade);
      canvas.drawRRect(tile, Paint()..color = navy);
      final glow = Curves.easeInOutCubic.transform(_seg(t, 950, 1600));
      if (glow > 0) {
        canvas.drawRRect(
          tile,
          Paint()
            ..shader = ui.Gradient.radial(Offset(ax, z / 2), z * .8, [
              _violet.withValues(alpha: .55 * glow),
              _violet.withValues(alpha: 0),
            ]),
        );
      }
    }

    // S, a, w and the A's left half: navy outside the tile, white inside it.
    void inkShapes(Color color) {
      for (final (path, cx, a, b) in _letters) {
        final op = 1 - _seg(t, a + 160, b);
        if (op <= 0) continue;
        final p = Curves.easeInCubic.transform(_seg(t, a, b));
        _at(canvas, _lerp((cx - 2032) * _sw, ax, p), sa * _lerp(1, .3, p), cx,
            () => canvas.drawPath(path, Paint()..color = color.withValues(alpha: op)));
      }
      _at(canvas, ax, sa, 3267.6, () => canvas.drawPath(_aLeft, Paint()..color = color));
    }

    inkShapes(ink);
    if (z > 0) {
      canvas
        ..save()
        ..clipRRect(tile);
      inkShapes(const Color(0xFFFFFFFF));
      canvas.restore();
    }

    // I: slides left behind the A.
    final opI = 1 - _seg(t, 260, 520);
    if (opI > 0) {
      final p = Curves.easeInCubic.transform(_seg(t, 100, 520));
      _at(canvas, _lerp((3924 - 2032) * _sw, ax, p), sa * _lerp(1, .5, p), 3924,
          () => canvas.drawPath(_iBar, Paint()..shader = _gradient(4027.8, .5, opI)));
    }

    // A's right half and the road dashes.
    final g = Curves.easeInOutCubic.transform(_seg(t, 100, 600));
    final out = 1 - Curves.easeInCubic.transform(_seg(t, 200, 480));
    _at(canvas, ax, sa, 3267.6, () {
      canvas.drawPath(
        _aRight,
        Paint()..shader = _gradient(_lerp(4027.8, 3745.2, g), _lerp(.5, .55, g), 1),
      );
      final amber = Paint()..color = _amber;
      for (final (dash, start) in _dashes) {
        final s = math.max(out, Curves.easeOutBack.transform(_seg(t, start, start + 400)));
        if (s <= 0) continue;
        final c = dash.center;
        canvas
          ..save()
          ..translate(c.dx, c.dy)
          ..scale(s)
          ..translate(-c.dx, -c.dy)
          ..drawRRect(dash, amber)
          ..restore();
      }
    });

    canvas.restore();
  }

  @override
  bool shouldRepaint(LogoMorphPainter old) => old.progress != progress || old.ink != ink;

  /// Draws [draw] with wordmark coordinates placed at stage x, scaled by [s]
  /// around wordmark point (cx, -375).
  static void _at(Canvas canvas, double x, double s, double cx, VoidCallback draw) {
    canvas
      ..save()
      ..translate(x, 0)
      ..scale(s)
      ..translate(-cx, 375);
    draw();
    canvas.restore();
  }

  static ui.Gradient _gradient(double x2, double mid, double opacity) => ui.Gradient.linear(
        const Offset(3267.6, 0),
        Offset(x2, 0),
        [
          _orange.withValues(alpha: opacity),
          _pink.withValues(alpha: opacity),
          _violet.withValues(alpha: opacity),
        ],
        [0, mid, 1],
      );

  static void _shadow(Canvas canvas, Offset c, double rx, double ry, double opacity) {
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..scale(1, ry / rx)
      ..drawCircle(
        Offset.zero,
        rx,
        Paint()
          ..shader = ui.Gradient.radial(Offset.zero, rx, [
            navy.withValues(alpha: .32 * opacity),
            navy.withValues(alpha: 0),
          ]),
      )
      ..restore();
  }

  static double _seg(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);
  static double _lerp(double a, double b, double p) => a + (b - a) * p;
}

/// Parses the absolute M, L, H, V, Q and Z commands used by the logo files.
Path _svgPath(String d) {
  final tokens = RegExp(r'[MLHVQZ]|-?\d*\.?\d+').allMatches(d).map((m) => m[0]!).toList();
  final path = Path();
  var i = 0, cmd = 'M';
  var x = 0.0, y = 0.0;
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp(r'^[A-Z]$').hasMatch(tokens[i])) {
      cmd = tokens[i++];
      if (cmd == 'Z') {
        path.close();
        continue;
      }
    }
    switch (cmd) {
      case 'M':
        x = n();
        y = n();
        path.moveTo(x, y);
        cmd = 'L'; // numbers after a move are lines
      case 'L':
        x = n();
        y = n();
        path.lineTo(x, y);
      case 'H':
        x = n();
        path.lineTo(x, y);
      case 'V':
        y = n();
        path.lineTo(x, y);
      case 'Q':
        final cx = n(), cy = n();
        x = n();
        y = n();
        path.quadraticBezierTo(cx, cy, x, y);
      default:
        i++;
    }
  }
  return path;
}

// Letter outlines from sawai_logo.svg (wordmark units, baseline at y = 0).
const _dS =
    'M36.20 -245.79H246.99Q251.79 -214.59 275.79 -191.69Q299.79 -168.79 340.39 -156.29Q380.99 -143.79 435.79 -143.79Q512.20 -143.79 555.90 -163.59Q599.60 -183.39 599.60 -221.19Q599.60 -249.60 574.60 -265.90Q549.60 -282.20 478.59 -289.00L339.39 -302.20Q183.59 -316.00 114.00 -372.40Q44.40 -428.80 44.40 -525.20Q44.40 -603.20 89.80 -657.00Q135.20 -710.79 217.49 -738.59Q299.79 -766.39 410.19 -766.39Q518.39 -766.39 602.09 -735.49Q685.79 -704.59 735.29 -649.00Q784.79 -593.40 789.39 -519.00H578.60Q574.80 -545.80 553.50 -565.20Q532.20 -584.60 495.00 -595.40Q457.79 -606.20 405.99 -606.20Q336.19 -606.20 295.29 -587.60Q254.39 -569.00 254.39 -533.20Q254.39 -506.99 278.49 -491.19Q302.59 -475.39 366.79 -468.59L516.39 -453.99Q622.79 -444.19 686.99 -419.49Q751.19 -394.79 780.09 -351.99Q808.99 -309.19 808.99 -244.79Q808.99 -166.19 761.99 -107.39Q714.99 -48.59 630.09 -16.09Q545.19 16.39 431.99 16.39Q315.59 16.39 227.39 -16.40Q139.19 -49.20 89.10 -108.40Q39.00 -167.59 36.20 -245.79Z';
const _da =
    'M1414.80 0.0 1388.60 -205.80 1416.40 -285.39 1388.60 -363.99 1414.80 -571.39H1626.79L1590.79 -285.99L1626.79 0.0ZM1462.60 -285.39Q1449.00 -194.59 1407.70 -126.70Q1366.40 -58.80 1302.50 -21.20Q1238.60 16.39 1157.80 16.39Q1074.20 16.39 1010.50 -21.40Q946.80 -59.20 911.10 -127.40Q875.40 -195.59 875.40 -285.39Q875.40 -376.19 911.10 -444.19Q946.80 -512.19 1010.50 -549.99Q1074.20 -587.79 1157.80 -587.79Q1238.60 -587.79 1302.50 -550.49Q1366.40 -513.19 1408.20 -445.49Q1450.00 -377.79 1462.60 -285.39ZM1081.79 -285.39Q1081.79 -242.79 1099.29 -210.09Q1116.79 -177.39 1147.89 -158.59Q1178.99 -139.79 1219.39 -139.79Q1260.79 -139.79 1297.79 -158.59Q1334.80 -177.39 1363.10 -210.09Q1391.40 -242.79 1405.20 -285.39Q1391.40 -328.00 1363.10 -361.00Q1334.80 -394.00 1297.79 -412.80Q1260.79 -431.60 1219.39 -431.60Q1178.99 -431.60 1147.89 -412.80Q1116.79 -394.00 1099.29 -361.00Q1081.79 -328.00 1081.79 -285.39Z';
const _dw =
    'M2504.59 -114.99H2441.19L2602.60 -571.39H2806.99L2593.39 0.0H2384.80L2205.79 -474.00H2274.19L2093.19 0.0H1884.60L1671.40 -571.39H1876.59L2038.39 -114.99H1973.79L2142.80 -571.39H2337.59Z';
