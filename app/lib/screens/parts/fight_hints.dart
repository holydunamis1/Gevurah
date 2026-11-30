import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/app_icon.dart';
import '../../theme/app_theme.dart';
import '../../theme/icon_aliases.dart';
import '../../theme/tokens.dart';

/// Which hint the first fight shows.
enum FightHintKind { none, tap, block }

/// The first fight's two hints, drawn over the arena without taking touches:
/// arrows pointing at where to tap, then an arrow at the BLOCK button when the
/// opponent first winds up.
class FightHint extends StatefulWidget {
  const FightHint({super.key, required this.kind, required this.tapLabel, required this.blockLabel});

  final FightHintKind kind;
  final String tapLabel;
  final String blockLabel;

  @override
  State<FightHint> createState() => _FightHintState();
}

class _FightHintState extends State<FightHint> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 600))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.kind == FightHintKind.none) {
      return const SizedBox.shrink();
    }
    final AppTheme theme = AppTheme.of(context);
    final TextStyle label = theme.text.headline.copyWith(color: const Color(0xFFFFFFFF), fontWeight: FontWeight.w900, shadows: const <Shadow>[Shadow(color: Color(0xFF000000), blurRadius: 6)]);
    const Color arrow = Color(0xFFFFC107);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (BuildContext context, Widget? _) {
          final double nudge = 10 * _c.value;
          if (widget.kind == FightHintKind.tap) {
            return Align(
              alignment: const Alignment(0, 0.55),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Transform.translate(offset: Offset(nudge, 0), child: const AppIcon(AppIcons.forward, size: 44, color: arrow)),
                  const SizedBox(width: Sp.sm),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const AppIcon(AppIcons.tap, size: 40, color: Color(0xFFFFFFFF)),
                      Text(widget.tapLabel, style: label),
                    ],
                  ),
                  const SizedBox(width: Sp.sm),
                  Transform.translate(offset: Offset(-nudge, 0), child: const AppIcon(AppIcons.back, size: 44, color: arrow)),
                ],
              ),
            );
          }
          return Align(
            alignment: const Alignment(-0.78, 0.55),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Transform.translate(
                  offset: Offset(-nudge, nudge),
                  child: Transform.rotate(angle: -math.pi / 4, child: const AppIcon(AppIcons.back, size: 56, color: arrow)),
                ),
                const SizedBox(width: Sp.sm),
                Text(widget.blockLabel, style: label),
              ],
            ),
          );
        },
      ),
    );
  }
}
