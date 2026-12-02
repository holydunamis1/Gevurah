import 'dart:math' as math;
import 'dart:ui';

/// How one boxer is built. Every number is a fraction of the figure's height.
class BoxerBuild {
  const BoxerBuild({
    this.heightK = 1,
    this.shoulderW = 0.40,
    this.waistW = 0.22,
    this.legW = 0.085,
    this.armW = 0.075,
    this.headR = 0.105,
    this.belly = 0,
    this.muscle = true,
    this.hunch = 0,
  });

  final double heightK;
  final double shoulderW;
  final double waistW;
  final double legW;
  final double armW;
  final double headR;

  /// Extra round belly, 0 to 1.
  final double belly;

  /// Drawn pecs and abs.
  final bool muscle;

  /// Forward slouch of the head and shoulders, as a fraction of height.
  final double hunch;
}

/// The colours of one boxer.
class BoxerLook {
  const BoxerLook({
    required this.skin,
    required this.trunks,
    required this.stripe,
    required this.glove,
    required this.hair,
    this.build = const BoxerBuild(),
    this.headband,
    this.crestHair = false,
    this.emblem = '',
    this.emblemColor = const Color(0xFFFFFFFF),
  });

  final Color skin;
  final Color trunks;
  final Color stripe;
  final Color glove;
  final Color hair;
  final BoxerBuild build;
  final Color? headband;

  /// Spiky hair standing up.
  final bool crestHair;

  /// A small badge on the trunks: 'cross', 'star', 'crown', 'flame', 'laurel'
  /// or '' for none.
  final String emblem;
  final Color emblemColor;

  BoxerLook copyWith({Color? trunks, Color? glove, Color? headband, bool clearHeadband = false, String? emblem, Color? emblemColor}) => BoxerLook(
        skin: skin,
        trunks: trunks ?? this.trunks,
        stripe: stripe,
        glove: glove ?? this.glove,
        hair: hair,
        build: build,
        headband: clearHeadband ? null : (headband ?? this.headband),
        crestHair: crestHair,
        emblem: emblem ?? this.emblem,
        emblemColor: emblemColor ?? this.emblemColor,
      );
}

/// One moment of a boxer's body. Glove positions are from the middle of the
/// shoulders, in figure heights, y growing downward; the boxer faces +x.
class BoxerPose {
  const BoxerPose({
    this.lean = 0,
    this.frontX = 0.20,
    this.frontY = 0.02,
    this.backX = 0.10,
    this.backY = 0.08,
    this.step = 0,
    this.hurt = false,
    this.glow = 0,
    this.bob = 0,
  });

  /// Upper body lean, in figure heights (positive is towards the opponent).
  final double lean;
  final double frontX;
  final double frontY;
  final double backX;
  final double backY;

  /// The whole body shifted towards the opponent (a step in), in figure heights.
  final double step;

  /// Eyes squeezed shut, mouth open.
  final bool hurt;

  /// 0 to 1: a coloured halo behind the figure.
  final double glow;

  /// Vertical bounce, in figure heights (up is positive).
  final double bob;
}

/// Draws a big cartoon boxer, bare-chested and bloodless. The origin is the
/// middle of the feet; the figure stands up the negative y axis and faces +x.
abstract final class BoxerArt {
  static const Color ink = Color(0xFF1B1B1F);
  static const Color white = Color(0xFFFFFFFF);

  static Color shade(Color c, double k) {
    return Color.lerp(c, const Color(0xFF000000), k) ?? c;
  }

  static Color tint(Color c, double k) {
    return Color.lerp(c, white, k) ?? c;
  }

  /// A small badge of radius [r] centred on [c].
  static void _emblem(Canvas canvas, String kind, Offset c, double r, Color color) {
    final Paint fill = Paint()..color = color;
    switch (kind) {
      case 'cross':
        canvas.drawRect(Rect.fromCenter(center: c, width: r * 0.55, height: r * 2), fill);
        canvas.drawRect(Rect.fromCenter(center: c.translate(0, -r * 0.2), width: r * 1.5, height: r * 0.55), fill);
      case 'star':
        final Path star = Path();
        for (int i = 0; i < 10; i++) {
          final double a = -math.pi / 2 + i * math.pi / 5;
          final double rad = i.isEven ? r : r * 0.42;
          final Offset p = c + Offset(math.cos(a) * rad, math.sin(a) * rad);
          i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(star..close(), fill);
      case 'crown':
        canvas.drawPath(
          Path()
            ..moveTo(c.dx - r, c.dy + r * 0.6)
            ..lineTo(c.dx - r, c.dy - r * 0.5)
            ..lineTo(c.dx - r * 0.45, c.dy + r * 0.05)
            ..lineTo(c.dx, c.dy - r * 0.8)
            ..lineTo(c.dx + r * 0.45, c.dy + r * 0.05)
            ..lineTo(c.dx + r, c.dy - r * 0.5)
            ..lineTo(c.dx + r, c.dy + r * 0.6)
            ..close(),
          fill,
        );
      case 'flame':
        canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy - r)
            ..quadraticBezierTo(c.dx + r * 1.1, c.dy, c.dx, c.dy + r)
            ..quadraticBezierTo(c.dx - r * 1.1, c.dy, c.dx, c.dy - r)
            ..close(),
          fill,
        );
      case 'laurel':
        canvas.drawArc(Rect.fromCircle(center: c, radius: r), math.pi * 0.15, math.pi * 1.7, false, Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.45);
    }
  }

  /// Draws the boxer at height [h]. [face] draws the face with its centre at
  /// the origin and its radius [headR]; when null a friendly default is drawn.
  static void paint(
    Canvas canvas,
    BoxerLook look,
    BoxerPose pose,
    double h, {
    void Function(Canvas canvas, double headR)? face,
    Color glowColor = const Color(0xFFFFD166),
  }) {
    final BoxerBuild b = look.build;
    final double fh = h * b.heightK;
    final double step = pose.step * h;
    final double lean = pose.lean * h;
    final double bob = pose.bob * h;
    final double hipY = -0.40 * fh - bob * 0.3;
    final double shoulderY = -0.73 * fh - bob;
    final double sw = b.shoulderW * fh;
    final double ww = b.waistW * fh;
    final Offset shoulderMid = Offset(step + lean, shoulderY);
    final Offset hunchOff = Offset(b.hunch * fh, 0);
    final Offset headC = Offset(step + lean * 1.15 + hunchOff.dx, -0.86 * fh - bob * 1.2 + (b.hunch > 0 ? 0.03 * fh : 0));
    final Color skin = look.skin;
    final Color skinShade = shade(skin, 0.18);

    if (pose.glow > 0) {
      canvas.drawCircle(Offset(step, -0.5 * fh), 0.62 * fh, Paint()..color = glowColor.withValues(alpha: 0.38 * pose.glow));
      canvas.drawCircle(Offset(step, -0.5 * fh), 0.50 * fh, Paint()..color = glowColor.withValues(alpha: 0.30 * pose.glow));
    }

    // Floor shadow.
    canvas.drawOval(Rect.fromCenter(center: Offset(step, 0), width: 0.55 * fh, height: 0.07 * fh), Paint()..color = const Color(0x33000000));

    // Back arm first, so the body covers its root.
    _arm(canvas, look, pose, shoulderMid, Offset(-sw / 2 + lean * 0.2 + step, shoulderY + 0.01 * fh), pose.backX, pose.backY, fh, back: true);

    // Legs and shoes.
    final Paint leg = Paint()
      ..color = skin
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = b.legW * fh;
    for (final double sx in <double>[-1, 1]) {
      final Offset top = Offset(step * 0.6 + sx * ww * 0.30, hipY);
      final Offset foot = Offset(step * 0.6 + sx * (0.10 * fh + (sx > 0 ? 0.04 * fh : 0)), -0.03 * fh);
      canvas.drawLine(top, foot, leg);
      canvas.drawOval(Rect.fromCenter(center: foot.translate(0.03 * fh, 0.015 * fh), width: 0.14 * fh, height: 0.06 * fh), Paint()..color = ink);
    }

    // Trunks.
    final Path trunks = Path()
      ..moveTo(step * 0.6 - ww * 0.62, hipY - 0.07 * fh)
      ..lineTo(step * 0.6 + ww * 0.62, hipY - 0.07 * fh)
      ..lineTo(step * 0.6 + ww * 0.95, hipY + 0.17 * fh)
      ..lineTo(step * 0.6 + 0.02 * fh, hipY + 0.17 * fh)
      ..lineTo(step * 0.6, hipY + 0.06 * fh)
      ..lineTo(step * 0.6 - 0.02 * fh, hipY + 0.17 * fh)
      ..lineTo(step * 0.6 - ww * 0.95, hipY + 0.17 * fh)
      ..close();
    canvas.drawPath(trunks, Paint()..color = look.trunks);
    canvas.drawRect(Rect.fromLTRB(step * 0.6 - ww * 0.62, hipY - 0.07 * fh, step * 0.6 + ww * 0.62, hipY - 0.03 * fh), Paint()..color = look.stripe);
    if (look.emblem.isNotEmpty) {
      _emblem(canvas, look.emblem, Offset(step * 0.6 + ww * 0.34, hipY + 0.06 * fh), 0.055 * fh, look.emblemColor);
    }

    // Torso: broad shoulders tapering to the waist.
    final Path torso = Path()
      ..moveTo(shoulderMid.dx - sw / 2, shoulderY)
      ..quadraticBezierTo(shoulderMid.dx, shoulderY - 0.05 * fh, shoulderMid.dx + sw / 2, shoulderY)
      ..lineTo(step * 0.6 + ww / 2 + b.belly * 0.08 * fh, hipY - 0.05 * fh)
      ..lineTo(step * 0.6 - ww / 2 - b.belly * 0.08 * fh, hipY - 0.05 * fh)
      ..close();
    canvas.drawPath(torso, Paint()..color = skin);
    if (b.belly > 0) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(step * 0.6 + lean * 0.3, hipY - 0.13 * fh), width: (ww + 0.12 * fh * b.belly), height: 0.17 * fh * (1 + b.belly)),
        Paint()..color = tint(skin, 0.18),
      );
    }
    if (b.muscle) {
      final Paint line = Paint()
        ..color = skinShade
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.011 * fh
        ..strokeCap = StrokeCap.round;
      final double cx = (shoulderMid.dx + step * 0.6) / 2;
      // Pecs.
      for (final double sx in <double>[-1, 1]) {
        canvas.drawArc(Rect.fromCenter(center: Offset(shoulderMid.dx + sx * sw * 0.20, shoulderY + 0.07 * fh), width: sw * 0.42, height: 0.11 * fh), 0.15, math.pi - 0.3, false, line);
      }
      // Abs.
      canvas.drawLine(Offset(cx, shoulderY + 0.11 * fh), Offset(step * 0.6, hipY - 0.06 * fh), line);
      for (int i = 0; i < 3; i++) {
        final double y = shoulderY + (0.13 + i * 0.05) * fh;
        canvas.drawLine(Offset(cx - ww * 0.22, y), Offset(cx + ww * 0.22, y), line);
      }
    }
    // Shoulders (deltoids).
    for (final double sx in <double>[-1, 1]) {
      canvas.drawCircle(Offset(shoulderMid.dx + sx * sw / 2, shoulderY + 0.01 * fh), 0.062 * fh, Paint()..color = tint(skin, 0.05));
    }

    // Neck and head.
    canvas.drawRect(Rect.fromCenter(center: Offset((headC.dx + shoulderMid.dx) / 2, (headC.dy + shoulderY) / 2 + 0.02 * fh), width: 0.09 * fh, height: 0.10 * fh), Paint()..color = skinShade);
    final double hr = b.headR * fh;
    canvas.drawCircle(headC.translate(-hr * 0.98, 0.1 * hr), hr * 0.22, Paint()..color = skin);
    canvas.drawCircle(headC.translate(hr * 0.98, 0.1 * hr), hr * 0.22, Paint()..color = skin);
    canvas.drawCircle(headC, hr, Paint()..color = skin);
    if (look.crestHair) {
      final Path crest = Path()..moveTo(headC.dx - hr, headC.dy - hr * 0.2);
      for (int i = 0; i < 6; i++) {
        final double x = headC.dx - hr + (i + 0.5) * hr * 2 / 6;
        crest.lineTo(x, headC.dy - hr * 1.55);
        crest.lineTo(headC.dx - hr + (i + 1) * hr * 2 / 6, headC.dy - hr * 0.7);
      }
      crest.lineTo(headC.dx + hr, headC.dy - hr * 0.2);
      crest.close();
      canvas.drawPath(crest, Paint()..color = look.hair);
    } else {
      canvas.drawArc(Rect.fromCircle(center: headC, radius: hr * 1.04), math.pi * 1.02, math.pi * 0.96, true, Paint()..color = look.hair);
    }
    final Color? band = look.headband;
    if (band != null) {
      canvas.drawRect(Rect.fromLTRB(headC.dx - hr, headC.dy - hr * 0.42, headC.dx + hr, headC.dy - hr * 0.14), Paint()..color = band);
      canvas.drawPath(
        Path()
          ..moveTo(headC.dx - hr, headC.dy - hr * 0.30)
          ..lineTo(headC.dx - hr * 1.55, headC.dy - hr * 0.05)
          ..lineTo(headC.dx - hr * 1.4, headC.dy - hr * 0.5)
          ..close(),
        Paint()..color = band,
      );
    }
    canvas.save();
    canvas.translate(headC.dx, headC.dy);
    if (face != null) {
      face(canvas, hr);
    } else {
      _defaultFace(canvas, hr, pose.hurt);
    }
    canvas.restore();

    // Front arm last: it comes forward over the body.
    _arm(canvas, look, pose, shoulderMid, Offset(sw / 2 + lean * 0.2 + step, shoulderY + 0.01 * fh), pose.frontX, pose.frontY, fh, back: false);
  }

  static void _arm(Canvas canvas, BoxerLook look, BoxerPose pose, Offset mid, Offset shoulder, double gx, double gy, double fh, {required bool back}) {
    final BoxerBuild b = look.build;
    final Offset glove = Offset(mid.dx + gx * fh, mid.dy + gy * fh);
    final Offset elbow = Offset((shoulder.dx + glove.dx) / 2 + (back ? -0.02 : 0.0) * fh, (shoulder.dy + glove.dy) / 2 + 0.09 * fh);
    final Paint arm = Paint()
      ..color = back ? shade(look.skin, 0.08) : look.skin
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = b.armW * fh;
    canvas.drawPath(
      Path()
        ..moveTo(shoulder.dx, shoulder.dy)
        ..quadraticBezierTo(elbow.dx, elbow.dy, glove.dx, glove.dy),
      arm,
    );
    if (b.muscle) {
      // The bicep bulge.
      final Offset bi = Offset((shoulder.dx + elbow.dx) / 2, (shoulder.dy + elbow.dy) / 2 - 0.015 * fh);
      canvas.drawCircle(bi, b.armW * fh * 0.78, Paint()..color = back ? shade(look.skin, 0.04) : tint(look.skin, 0.06));
    }
    final double gr = 0.098 * fh;
    final double ang = math.atan2(glove.dy - elbow.dy, glove.dx - elbow.dx);
    canvas.save();
    canvas.translate(glove.dx, glove.dy);
    canvas.rotate(ang);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(-gr * 0.9, 0), width: gr * 0.9, height: gr * 1.5), Radius.circular(gr * 0.2)), Paint()..color = white);
    canvas.drawCircle(Offset.zero, gr, Paint()..color = back ? shade(look.glove, 0.12) : look.glove);
    canvas.drawCircle(Offset(-gr * 0.25, -gr * 0.35), gr * 0.28, Paint()..color = white.withValues(alpha: 0.5));
    canvas.drawOval(Rect.fromCenter(center: Offset(gr * 0.1, gr * 0.78), width: gr * 0.9, height: gr * 0.55), Paint()..color = shade(look.glove, 0.2));
    canvas.restore();
  }

  static void _defaultFace(Canvas canvas, double hr, bool hurt) {
    final Paint line = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = hr * 0.12
      ..strokeCap = StrokeCap.round;
    for (final double sx in <double>[-1, 1]) {
      final Offset c = Offset(hr * 0.36 + sx * hr * 0.30, -hr * 0.05);
      if (hurt) {
        canvas.drawLine(c.translate(-hr * 0.14, -hr * 0.14), c.translate(hr * 0.14, hr * 0.14), line);
        canvas.drawLine(c.translate(-hr * 0.14, hr * 0.14), c.translate(hr * 0.14, -hr * 0.14), line);
      } else {
        canvas.drawOval(Rect.fromCenter(center: c, width: hr * 0.28, height: hr * 0.34), Paint()..color = white);
        canvas.drawCircle(c.translate(hr * 0.05, 0), hr * 0.08, Paint()..color = ink);
        canvas.drawLine(c.translate(-hr * 0.18, -hr * 0.30 - sx * hr * 0.04), c.translate(hr * 0.18, -hr * 0.22 + sx * hr * 0.06), line);
      }
    }
    final Offset mc = Offset(hr * 0.42, hr * 0.50);
    if (hurt) {
      canvas.drawOval(Rect.fromCenter(center: mc, width: hr * 0.30, height: hr * 0.26), Paint()..color = ink);
    } else {
      canvas.drawArc(Rect.fromCenter(center: mc.translate(0, -hr * 0.12), width: hr * 0.72, height: hr * 0.46), 0.15, math.pi - 0.3, false, line);
    }
  }
}
