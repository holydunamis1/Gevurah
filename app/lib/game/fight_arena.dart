import 'package:flame/game.dart';
import 'package:flutter/widgets.dart';

import 'boxing_game.dart';
import 'fight_controller.dart';
import 'hud/fight_hud.dart';
import 'input/touch_layer.dart';
import 'stage3d.dart';

/// The whole fight view: the Flame scene, the touch layer and the HUD stacked.
/// The touch layer sits beneath the HUD so the HUD's buttons never count as
/// guard taps.
class FightArena extends StatelessWidget {
  const FightArena({super.key, required this.game, required this.controller, required this.labels, required this.locale, required this.onPause, this.simple = false});

  final BoxingGame game;
  final FightController controller;
  final FightHudLabels labels;
  final String locale;
  final VoidCallback onPause;

  /// The tap game: taps punch, with a BLOCK and a SUPER button.
  final bool simple;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ValueListenableBuilder<bool>(
          valueListenable: game.use3d,
          builder: (BuildContext context, bool on, Widget? child) => on ? Stage3d(game: game, palette: game.palette) : const SizedBox.shrink(),
        ),
        GameWidget<BoxingGame>(game: game),
        FightTouchLayer(onGesture: controller.gesture, nowMs: controller.nowMs, onTapSide: simple ? (bool left) => controller.tapPunch(left: left) : null, onSwipeUp: simple ? controller.uppercut : null, child: const SizedBox.expand()),
        FightHud(controller: controller, labels: labels, locale: locale, onPause: onPause, simple: simple),
      ],
    );
  }
}
