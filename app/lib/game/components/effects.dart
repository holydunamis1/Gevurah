import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../tuning.dart';

enum EffectKind { impact, stars, perfect, sweat, dust, speed }

/// A short-lived effect: an impact flash, a burst of stars, or a ring for a
/// perfect response. It removes itself when finished. With Reduce Motion it is
/// a fixed-size flash that fades, with no movement.
class Effect extends PositionComponent {
  Effect({required this.kind, required this.color, this.reduceMotion = false, this.radius = 60});

  final EffectKind kind;
  final Color color;
  final bool reduceMotion;
  final double radius;

  double _ms = 0;

  double get durationMs {
    if (reduceMotion) {
      return GameTuning.reducedFlashMs;
    }
    switch (kind) {
      case EffectKind.impact:
      case EffectKind.perfect:
        return GameTuning.impactMs;
      case EffectKind.stars:
        return GameTuning.starsMs;
      case EffectKind.sweat:
      case EffectKind.dust:
      case EffectKind.speed:
        return GameTuning.impactMs * 1.4;
    }
  }

  /// 0 at the start, 1 when finished.
  double get progress => (_ms / durationMs).clamp(0.0, 1.0);

  bool get finished => _ms >= durationMs;

  @override
  void update(double dt) {
    _ms += dt * 1000;
    if (finished && isMounted) {
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final double t = progress;
    final double fade = 1 - t;
    final Paint p = Paint()..color = color.withValues(alpha: fade);
    if (reduceMotion) {
      canvas.drawCircle(Offset.zero, radius * 0.6, p);
      return;
    }
    switch (kind) {
      case EffectKind.impact:
        final Paint ring = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5 * fade + 1
          ..color = color.withValues(alpha: fade);
        canvas.drawCircle(Offset.zero, radius * (0.3 + 0.7 * t), ring);
        for (int i = 0; i < 8; i++) {
          final double a = i * math.pi / 4;
          final Offset from = Offset(math.cos(a), math.sin(a)) * (radius * (0.35 + 0.5 * t));
          final Offset to = Offset(math.cos(a), math.sin(a)) * (radius * (0.55 + 0.7 * t));
          canvas.drawLine(from, to, ring);
        }
      case EffectKind.perfect:
        final Paint ring = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = color.withValues(alpha: fade);
        canvas.drawCircle(Offset.zero, radius * (0.5 + 0.9 * t), ring);
      case EffectKind.sweat:
        // Droplets thrown out and pulled down.
        for (int i = 0; i < 7; i++) {
          final double a = -math.pi * (0.1 + 0.8 * (i / 6)) + 0.0;
          final double d = radius * (0.3 + 0.9 * t) * (0.6 + 0.4 * ((i * 37) % 10) / 10);
          final Offset c = Offset(math.cos(a) * d, math.sin(a) * d + radius * 0.8 * t * t);
          canvas.drawOval(Rect.fromCenter(center: c, width: 4.5 * (1 - t * 0.5), height: 7 * (1 - t * 0.5)), p);
        }
      case EffectKind.dust:
        // Puffs kicked up at the feet.
        for (int i = 0; i < 5; i++) {
          final double dir = i.isEven ? 1.0 : -1.0;
          final Offset c = Offset(dir * radius * (0.2 + 0.25 * i) * (0.4 + t), -radius * 0.25 * t * (1 + i * 0.2));
          canvas.drawCircle(c, radius * (0.10 + 0.08 * t), Paint()..color = color.withValues(alpha: 0.55 * fade));
        }
      case EffectKind.speed:
        // Streaks trailing behind a heavy punch (drawn pointing left).
        final Paint line = Paint()
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: 0.8 * fade);
        for (int i = -2; i <= 2; i++) {
          final double y = i * radius * 0.14;
          final double len = radius * (0.5 + 0.12 * (3 - i.abs())) * (0.4 + t);
          canvas.drawLine(Offset(-radius * 0.2 * t, y), Offset(-radius * 0.2 * t - len, y), line);
        }
      case EffectKind.stars:
        for (int i = 0; i < 5; i++) {
          final double a = i * 2 * math.pi / 5 + t * 2;
          final Offset c = Offset(math.cos(a), math.sin(a) * 0.5) * (radius * 0.5) + Offset(0, -radius * 0.9 * t);
          _star(canvas, c, 7 * (1 - t * 0.4), p);
        }
    }
  }

  void _star(Canvas canvas, Offset c, double r, Paint paint) {
    final Path path = Path();
    for (int i = 0; i < 10; i++) {
      final double rr = i.isEven ? r : r * 0.45;
      final double a = -math.pi / 2 + i * math.pi / 5;
      final Offset o = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
      if (i == 0) {
        path.moveTo(o.dx, o.dy);
      } else {
        path.lineTo(o.dx, o.dy);
      }
    }
    canvas.drawPath(path..close(), paint);
  }
}
