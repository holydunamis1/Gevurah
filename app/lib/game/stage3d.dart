import 'dart:async';
import 'dart:math' as math;

import 'package:flame/components.dart' show Vector2;
import 'package:flutter/widgets.dart' hide Animation;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../theme/tokens.dart';
import 'boxing_game.dart';
import 'components/character.dart';
import 'components/fighter.dart';
import 'components/shadow.dart';
import 'tuning.dart';

/// Build switch for the 3D fight (branch 3d-prototype): pass
/// --dart-define=PROTO_3D=true. Off, the game is the 2D game.
const bool kRender3d = bool.fromEnvironment('PROTO_3D');
const bool _kCalibrate = bool.fromEnvironment('CAL_3D');

/// Which way the model's front points once placed in the scene, and which sign
/// puts the player on the left. Tuned on the emulator.
const double _faceRight = -math.pi / 2;

/// The 3D boxers. The 2D [BoxingGame] world still decides everything and keeps
/// drawing the effects; this view only reads its fighter and shadow every frame
/// and shows the matching animation of a rigged model.
class Stage3d extends StatefulWidget {
  const Stage3d({super.key, required this.game, required this.palette});

  final BoxingGame game;
  final AppPalette palette;

  @override
  State<Stage3d> createState() => _Stage3dState();
}

class _Actor {
  _Actor(this.node);

  final Node node;
  final Map<String, AnimationClip> clips = <String, AnimationClip>{};
  String? current;
  int count = -1;

  AnimationClip _clip(String name) => clips.putIfAbsent(name, () => node.createAnimationClip(node.findAnimationByName(name)!)..loop = false);

  /// Plays [name]; speed 0 holds it on the frame [from].
  void play(String name, {bool loop = false, double speed = 1, double from = 0}) {
    for (final MapEntry<String, AnimationClip> e in clips.entries) {
      if (e.key != name) {
        e.value
          ..weight = 0
          ..pause();
      }
    }
    final AnimationClip c = _clip(name);
    c
      ..weight = 1
      ..loop = loop
      ..playbackTimeScale = speed
      ..seek(from)
      ..play();
    current = name;
  }

  void scrub(String name, double time) {
    if (current != name) {
      play(name, speed: 0, from: time);
    } else {
      _clip(name).seek(time);
    }
  }
}

class _Stage3dState extends State<Stage3d> {
  final Scene _scene = Scene();
  _Actor? _player;
  _Actor? _foe;
  String? _error;
  late final CharacterSpec _spec = CharacterSpec.forId(widget.game.struggleId);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final Node p = await loadScene('assets/3d/boxer.glb');
      final Node f = await loadScene('assets/3d/boxer.glb');
      _paintFoe(f);
      _scene
        ..add(p)
        ..add(f);
      final _Actor pa = _Actor(p)..play('idle', loop: true);
      final _Actor fa = _Actor(f)..play('idle', loop: true);
      setState(() {
        _player = pa;
        _foe = fa;
      });
    } catch (e, st) {
      setState(() => _error = '$e\n$st');
    }
  }

  static vm.Vector4 _v4(Color c) => vm.Vector4(c.r, c.g, c.b, 1);

  /// The struggle's own colours on a plain mannequin: head and arms in the body
  /// colour, torso in the belly colour, legs in the accent colour.
  void _paintFoe(Node root) {
    for (final Node n in root.meshNodes) {
      final Mesh? mesh = n.mesh;
      if (mesh == null) {
        continue;
      }
      final String name = n.name;
      final Color c = name.contains('Body') ? _spec.belly : (name.contains('Leg') ? _spec.accent : _spec.body);
      for (final MeshPrimitive prim in mesh.primitives) {
        prim.material = PhysicallyBasedMaterial()
          ..baseColorFactor = _v4(c)
          ..metallicFactor = 0
          ..roughnessFactor = 0.8;
      }
    }
  }

  static const double _modelHeight = 2.2;
  static const double _shrink = 0.85;
  bool _ringBuilt = false;

  static Node _box(Color c, double w, double h, double d, double x, double y, double z) {
    final UnlitMaterial m = UnlitMaterial()..baseColorFactor = _v4(c);
    return Node(mesh: Mesh(CuboidGeometry(vm.Vector3(w, h, d)), m), localTransform: vm.Matrix4.translation(vm.Vector3(x, y, z)));
  }

  /// The ring in 3D: backdrop, floor, three ropes and two posts. It also fills
  /// every pixel each frame, so nothing from an earlier frame shows through.
  void _buildRing(double w, double h, double s) {
    _ringBuilt = true;
    if (_kCalibrate) {
      _scene.add(_box(const Color(0xFFFFFFFF), 40, 40, 0.1, 0, 0, 8));
      for (int i = -3; i <= 3; i++) {
        _scene.add(_box(const Color(0xFFFF0000), 0.2, 0.2, 0.2, i.toDouble(), 0, 0));
      }
      for (int j = -3; j <= 3; j++) {
        if (j != 0) {
          _scene.add(_box(const Color(0xFF00AA00), 0.2, 0.2, 0.2, 0, j * 0.5, 0));
        }
      }
      for (final double x in <double>[-2, 0, 2]) {
        _scene.add(_box(const Color(0xFF0000FF), 0.2, 0.2, 0.2, x, 1, 1.5));
        _scene.add(_box(const Color(0xFFFFFF00), 0.2, 0.2, 0.2, x, -1, -1.5));
      }
      _scene.add(_box(const Color(0xFFFF00FF), 1, 1, 0.2, 3, 0, 5));
      return;
    }
    final double yf = (0.5 - GameTuning.floorY) * h * s;
    final double ropeSpan = 0.34 * h * s;
    _scene
      ..add(_box(const Color(0xFF7EC8FF), w * s * 2.4, h * s * 2.4, 0.1, 0, 0, 5))
      ..add(_box(const Color(0xFFFFB74D), w * s * 2.4, 4, 8, 0, yf - 2, 0))
      ..add(_box(const Color(0xFFE65100), w * s * 2.4, 0.04, 0.05, 0, yf, -4));
    const List<Color> ropes = <Color>[Color(0xFFE53935), Color(0xFFFFFFFF), Color(0xFF1E88E5)];
    for (int i = 0; i < 3; i++) {
      _scene.add(_box(ropes[i], w * s * 0.92, 0.07, 0.07, 0, yf + ropeSpan * (1 - i / 3), 1.5));
    }
    for (final double sx in <double>[-1, 1]) {
      _scene.add(_box(const Color(0xFF455A64), 0.14, ropeSpan + 0.3, 0.14, sx * w * s * 0.46, yf + ropeSpan / 2 - 0.05, 1.5));
    }
  }

  (double, double) _kindScale(BodyKind k) => switch (k) {
        BodyKind.round => (1.2, 0.9),
        BodyKind.tall => (0.9, 1.15),
        BodyKind.wide => (1.35, 1.0),
        BodyKind.blob => (1.25, 0.85),
        BodyKind.spiky => (1.0, 1.0),
        BodyKind.cloud => (1.4, 1.0),
        BodyKind.square => (1.2, 1.0),
      };

  void _sync(Duration elapsed, double dt) {
    final _Actor? pa = _player;
    final _Actor? fa = _foe;
    final Fighter fighter = widget.game.fightWorld.fighter;
    final Shadow shadow = widget.game.fightWorld.shadow;
    final Vector2 size = widget.game.fightWorld.size;
    final double figH = fighter.size.y;
    if (pa == null || fa == null || figH <= 0 || size.x <= 0) {
      return;
    }
    final double s = _modelHeight / figH;
    if (!_ringBuilt) {
      _buildRing(size.x, size.y, s);
    }
    final double cx = size.x / 2;
    final double cy = size.y / 2;

    // Player.
    if (pa.count != fighter.showCount) {
      pa.count = fighter.showCount;
      switch (fighter.pose) {
        case FighterPose.idle:
          pa.play('idle', loop: true);
        case FighterPose.guard:
          pa.play('block', loop: true);
        case FighterPose.slip:
          pa.play('block_up', speed: 1.6);
        case FighterPose.jab:
        case FighterPose.combo:
          pa.play('punch', speed: 2.6);
        case FighterPose.stagger:
          pa.play('ko_a', speed: 1.2);
        case FighterPose.hit:
          pa.play('hit_a', speed: 1.4);
      }
    }
    pa.node.localTransform = vm.Matrix4.identity()
      ..translateByVector3(vm.Vector3((fighter.position.x - cx) * s, (cy - fighter.position.y) * s, 0))
      ..rotateY(_faceRight)
      ..scaleByVector3(vm.Vector3.all(_shrink));

    // Opponent.
    if (shadow.state == ShadowState.tell) {
      fa.scrub('punch', shadow.tellProgress * 0.45 * 1.17);
      fa.count = shadow.enterCount;
    } else if (fa.count != shadow.enterCount) {
      fa.count = shadow.enterCount;
      switch (shadow.state) {
        case ShadowState.idle:
          fa.play(shadow.isGuarding ? 'block' : 'idle', loop: true);
        case ShadowState.tell:
          break;
        case ShadowState.lunge:
          fa.play('punch', speed: 1.17 * 0.55 / (GameTuning.lungeMs / 1000), from: 0.45 * 1.17);
        case ShadowState.flinch:
          fa.play('hit_a', speed: 0.67 / (GameTuning.flinchMs / 1000));
        case ShadowState.down:
          fa.play('ko_a', speed: 1.3);
        case ShadowState.dissolve:
          break;
        case ShadowState.rise:
          fa.play('rise', speed: 2.33 / (GameTuning.riseMs / 1000));
      }
    }
    final (double sx, double sy) = _kindScale(_spec.kind);
    final double k = _spec.size * _shrink;
    final double fade = shadow.opacity;
    fa.node.localTransform = vm.Matrix4.identity()
      ..translateByVector3(vm.Vector3((shadow.position.x - cx) * s, (cy - shadow.position.y) * s - (1 - fade) * 0.6, 0))
      ..rotateY(-_faceRight)
      ..scaleByVector3(vm.Vector3(sx * k * fade, sy * k * fade, sx * k * fade));
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return SingleChildScrollView(child: Text(_error!, style: const TextStyle(color: Color(0xFFFF5252), fontSize: 10)));
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final double h = c.maxHeight;
        final double figH = math.min(h * GameTuning.figureHeight, c.maxWidth * GameTuning.figureMaxWidth);
        final double visible = h * (_modelHeight / figH);
        final double fov = 20 * math.pi / 180;
        final double d = (visible / 2) / math.tan(fov / 2);
        return SceneView(_scene, onTick: _sync, camera: PerspectiveCamera(fovRadiansY: fov, position: vm.Vector3(0, 0, -d), target: vm.Vector3(0, 0, 0)));
      },
    );
  }
}
