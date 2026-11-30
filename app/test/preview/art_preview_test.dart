// Draws the fight scene to PNG files so the art can be looked at. It runs only
// when ART_PREVIEW is set (the art_preview workflow does that); the normal
// test run skips it.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/game/components/character.dart';
import 'package:gevurah/game/components/fighter.dart';
import 'package:gevurah/game/components/ring.dart';
import 'package:gevurah/game/components/shadow.dart';
import 'package:gevurah/game/tuning.dart';
import 'package:gevurah/theme/tokens.dart';

const AppPalette pal = AppPalette.light;

Future<void> save(String name, double w, double h, void Function(ui.Canvas) draw) async {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  draw(ui.Canvas(rec));
  final ui.Image img = await rec.endRecording().toImage(w.round(), h.round());
  final ByteData? data = await img.toByteData(format: ui.ImageByteFormat.png);
  final Directory dir = Directory('build/art_preview')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

/// One fight frame, laid out the way the real scene lays it out.
void scene(ui.Canvas canvas, double w, double h, String id, FighterPose pose, void Function(Shadow) foe) {
  final Ring ring = Ring(palette: pal)..size = Vector2(w, h);
  ring.render(canvas);
  final double figH = (h * GameTuning.figureHeight) < (w * GameTuning.figureMaxWidth) ? h * GameTuning.figureHeight : w * GameTuning.figureMaxWidth;
  final double floor = h * GameTuning.floorY;
  final double sep = figH * GameTuning.separation;
  final Fighter f = Fighter(palette: pal)..size = Vector2(figH * 0.9, figH);
  f.show(pose, holdMs: 100000);
  f.update(1);
  final Shadow s = Shadow(shape: ShadowShape.forId(id), palette: pal, character: CharacterSpec.forId(id))..size = Vector2(figH * 1.2, figH);
  foe(s);
  s.update(0.01);
  canvas.save();
  canvas.translate(w / 2 - sep / 2 - figH * 0.45, floor - figH);
  f.render(canvas);
  canvas.restore();
  canvas.save();
  canvas.translate(w / 2 + sep / 2 - figH * 0.6, floor - figH);
  s.render(canvas);
  canvas.restore();
}

void main() {
  final bool on = Platform.environment.containsKey('ART_PREVIEW');
  testWidgets('art preview', (WidgetTester t) async {
    await t.runAsync(() async {
      // The player in every pose, on the first opponent.
      for (final FighterPose p in FighterPose.values) {
        await save('player_${p.name}', 800, 360, (ui.Canvas c) => scene(c, 800, 360, 'fear', p, (Shadow s) {}));
      }
      // Every opponent, idle, and a phone-shaped frame.
      for (final String id in CharacterSpec.ids) {
        await save('foe_$id', 800, 360, (ui.Canvas c) => scene(c, 800, 360, id, FighterPose.idle, (Shadow s) {}));
      }
      await save('portrait_anger', 360, 640, (ui.Canvas c) => scene(c, 360, 640, 'anger', FighterPose.jab, (Shadow s) => s.lunge()));
      await save('tell_pride', 800, 360, (ui.Canvas c) => scene(c, 800, 360, 'pride', FighterPose.guard, (Shadow s) => s.tell(0.9)));
      await save('guard_doubt', 800, 360, (ui.Canvas c) => scene(c, 800, 360, 'doubt', FighterPose.combo, (Shadow s) => s.guard(true)));
      await save('hit_player', 800, 360, (ui.Canvas c) => scene(c, 800, 360, 'fear', FighterPose.hit, (Shadow s) => s.lunge()));
      await save('down_giving_up', 800, 360, (ui.Canvas c) => scene(c, 800, 360, 'giving_up', FighterPose.idle, (Shadow s) => s.knockDown()));
    });
  }, skip: !on);
}
