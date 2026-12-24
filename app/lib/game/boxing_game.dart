import 'dart:ui';

import 'package:flutter/foundation.dart' show ValueNotifier;

import 'package:flame/game.dart';

import '../theme/tokens.dart';
import 'components/boxer_art.dart';
import 'components/fighter.dart';
import 'fight_controller.dart';
import 'fight_world.dart';

/// The Flame game for one bout. It drives the controller every frame and shows
/// the world. The HUD, the touch layer and every pause screen are ordinary
/// Flutter widgets above it.
class BoxingGame extends FlameGame {
  BoxingGame({required this.controller, required this.palette, required this.struggleId, this.reduceMotion = false, bool render3d = false, this.look = Fighter.standardLook}) : use3d = ValueNotifier<bool>(render3d);

  final FightController controller;
  final AppPalette palette;
  final String struggleId;
  final bool reduceMotion;
  /// True while the 3D scene is drawing the fight; turns false if it cannot be shown.
  final ValueNotifier<bool> use3d;
  bool get render3d => use3d.value;
  final BoxerLook look;

  late final FightWorld fightWorld = FightWorld(controller: controller, palette: palette, struggleId: struggleId, reduceMotion: reduceMotion, render3d: render3d, look: look);

  /// The 3D scene failed to load or draw: carry on with the 2D fight.
  void fallBackTo2d() {
    if (!use3d.value) {
      return;
    }
    use3d.value = false;
    fightWorld.showTwoD();
  }

  @override
  Color backgroundColor() => render3d ? const Color(0x00000000) : palette.bgPrimary;

  @override
  Future<void> onLoad() async {
    await add(fightWorld);
  }

  /// A phone that draws the 3D fight too slowly (frames over a tenth of a second, many in a
  /// row) switches to the light 2D fight instead of freezing the app. Normal hitches
  /// (a shader compiling, the first frames) are shorter runs and are ignored.
  static const double slowFrameSeconds = 0.1;
  static const int slowFramesToFallBack = 12;
  int _slowFrames = 0;

  @override
  void update(double dt) {
    if (render3d) {
      _slowFrames = dt > slowFrameSeconds ? _slowFrames + 1 : 0;
      if (_slowFrames >= slowFramesToFallBack) {
        fallBackTo2d();
      }
    }
    controller.tick();
    super.update(dt);
  }
}
