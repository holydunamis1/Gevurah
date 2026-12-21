import 'package:flutter/widgets.dart';

import '../../core/input/input_strategy.dart';
import '../../core/input/tap_swipe_strategy.dart';
import '../tuning.dart';

/// Turns touches into timestamped gestures for the fight controller. A tap is
/// stamped when the finger lands (that is the moment the player chose); a
/// sideways swipe is stamped when it passes the swipe distance. Timestamps come
/// from [nowMs], the same clock the controller runs on, read at the instant the
/// touch arrives, so frame rate does not blur them.
class FightTouchLayer extends StatefulWidget {
  const FightTouchLayer({super.key, required this.onGesture, required this.nowMs, required this.child, this.onTapSide, this.onSwipeUp});

  final void Function(RawGesture gesture) onGesture;

  /// The tap game: every finger that lands is a punch, from the left hand when
  /// it lands on the left half of the screen. Gestures are not sent then.
  final void Function(bool left)? onTapSide;

  /// The tap game: a quick swipe up (see [GameTuning.uppercutSwipePx]) is an uppercut. The
  /// finger's first touch has already punched; the swipe adds the uppercut.
  final VoidCallback? onSwipeUp;
  final double Function() nowMs;
  final Widget child;

  @override
  State<FightTouchLayer> createState() => _FightTouchLayerState();
}

class _Touch {
  _Touch(this.start, this.startMs);

  final Offset start;
  final double startMs;
  bool fired = false;
}

class _FightTouchLayerState extends State<FightTouchLayer> {
  final Map<int, _Touch> _touches = <int, _Touch>{};

  void _down(PointerDownEvent e) {
    final void Function(bool left)? side = widget.onTapSide;
    if (side != null) {
      final double w = context.size?.width ?? 0;
      side(w <= 0 || e.localPosition.dx < w / 2);
      if (widget.onSwipeUp != null) {
        _touches[e.pointer] = _Touch(e.position, widget.nowMs());
      }
      return;
    }
    _touches[e.pointer] = _Touch(e.position, widget.nowMs());
  }

  void _move(PointerMoveEvent e) {
    final _Touch? t = _touches[e.pointer];
    if (t == null || t.fired) {
      return;
    }
    final Offset d = e.position - t.start;
    if (widget.onTapSide != null) {
      // The tap game: only a quick, mostly vertical swipe up counts.
      if (-d.dy >= GameTuning.uppercutSwipePx && -d.dy >= d.dx.abs() * 1.5 && widget.nowMs() - t.startMs <= GameTuning.uppercutSwipeMs) {
        t.fired = true;
        widget.onSwipeUp?.call();
      }
      return;
    }
    if (d.dx.abs() >= InputTuning.minSwipePx || d.dy.abs() >= InputTuning.minSwipePx) {
      t.fired = true;
      final double now = widget.nowMs();
      widget.onGesture(RawGesture.swipe(now, dx: d.dx, dy: d.dy, durationMs: now - t.startMs));
    }
  }

  void _up(PointerUpEvent e) {
    final _Touch? t = _touches.remove(e.pointer);
    if (t != null && !t.fired && widget.onTapSide == null) {
      widget.onGesture(RawGesture.tap(t.startMs));
    }
  }

  void _cancel(PointerCancelEvent e) => _touches.remove(e.pointer);

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _cancel,
      child: widget.child,
    );
  }
}
