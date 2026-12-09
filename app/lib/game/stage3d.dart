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

  /// Plays [name] backwards from its last frame so that it takes [seconds]
  /// (the fall run in reverse is the get-up).
  void playReversed(String name, double seconds) {
    final double end = node.findAnimationByName(name)!.endTime;
    play(name, speed: -end / seconds, from: end);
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
  bool _rootAdded = false;
  _Actor? _player;
  _Actor? _foe;
  DateTime? _playerSettleAt;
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
      final Node ring = await loadScene('assets/3d/ring.glb');
      _ringModel = ring;
      _backdropModel = await loadScene('assets/3d/backdrop.glb');
      _scene.environmentIntensity = 1.6;
      _scene.exposure = 1.15;
      _paintOriginal(p);
      _tint(f, _spec.body, _spec.accent, _spec.belly);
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

  Node? _ringModel;
  Node? _backdropModel;

  static double _lin(double v) => math.pow(v, 2.2).toDouble();

  static vm.Vector4 _v4(Color c) => vm.Vector4(_lin(c.r), _lin(c.g), _lin(c.b), 1);

  /// The player keeps the model's own hand-painted colours: every part uses
  /// the original texture (the fourth part already does), untinted.
  static void _paintOriginal(Node root) {
    for (final Node n in root.meshNodes) {
      final Mesh? mesh = n.mesh;
      if (mesh == null || mesh.primitives.length < 4) {
        continue;
      }
      final Material original = mesh.primitives[3].material;
      if (original is! PhysicallyBasedMaterial) {
        continue;
      }
      for (int i = 0; i < 3; i++) {
        mesh.primitives[i].material = PhysicallyBasedMaterial(baseColorTexture: original.baseColorTexture)
          ..metallicFactor = 0.02
          ..roughnessFactor = 0.8;
      }
    }
  }

  /// The boxer's mesh has four parts, in this order: skin, trunks, gloves and
  /// details (hair, eyes, boots) which keep their painted colours. The first
  /// three share a neutral grey texture that is tinted here.
  static void _tint(Node root, Color skin, Color trunks, Color gloves) {
    final List<Color> colours = <Color>[skin, trunks, gloves];
    for (final Node n in root.meshNodes) {
      final Mesh? mesh = n.mesh;
      if (mesh == null) {
        continue;
      }
      for (int i = 0; i < mesh.primitives.length && i < colours.length; i++) {
        final Material m = mesh.primitives[i].material;
        if (m is PhysicallyBasedMaterial) {
          // A fresh material per boxer, so tinting one never recolours the other.
          mesh.primitives[i].material = PhysicallyBasedMaterial(baseColorTexture: m.baseColorTexture)
            ..baseColorFactor = _v4(colours[i])
            ..metallicFactor = 0.02
            ..roughnessFactor = 0.8;
        }
      }
    }
  }

  static const double _modelHeight = 2.2;

  /// The boxer model is 1.73 tall; this makes it as tall as the 2D figure.
  static const double _charScale = 0.72;

  /// Units per metre for the ring model, matched to the boxers.
  static const double _ringScale = 1.1;

  /// Seconds into each Mixamo clip at which the glove is fully out (measured
  /// from the hand's reach), and how long before that a punch starts playing.
  static const double _crossPeak = 0.93;
  static const double _hookPeak = 1.17;
  static const double _punchLead = 0.20;
  static const double _punchSpeed = 1.8;
  final Node _ringRoot = Node();
  Size _ringFor = Size.zero;

  static Node _box(Color c, double w, double h, double d, double x, double y, double z) {
    final UnlitMaterial m = UnlitMaterial()..baseColorFactor = _v4(c);
    return Node(mesh: Mesh(CuboidGeometry(vm.Vector3(w, h, d)), m), localTransform: vm.Matrix4.translation(vm.Vector3(x, y, z)));
  }

  /// The ring in 3D: backdrop, floor, three ropes and two posts. It also fills
  /// every pixel each frame, so nothing from an earlier frame shows through.
  void _buildRing(double w, double h, double s) {
    _ringFor = Size(w, h);
    _ringRoot.removeAll();
    final double yf = (0.5 - GameTuning.floorY) * h * s;
    _ringRoot
      ..add(_box(const Color(0xFF14172B), w * s * 3, h * s * 3, 0.1, 0, 0, 14))
      ..add(_box(const Color(0xFF6A4B32), w * s * 3, 8, 0.1, 0, yf - 4.2, 0.6));
    final Node? bd = _backdropModel;
    if (bd != null) {
      bd.localTransform = vm.Matrix4.translation(vm.Vector3(0, 0.6, 7));
      _ringRoot.add(bd);
    }
    final Node? r = _ringModel;
    if (r != null) {
      r.localTransform = vm.Matrix4.identity()
        ..translateByVector3(vm.Vector3(0, yf, 0))
        ..scaleByVector3(vm.Vector3.all(_ringScale));
      _ringRoot.add(r);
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
    if (!_rootAdded) {
      _rootAdded = true;
      _scene.add(_ringRoot);
    }
    if (_ringFor != Size(size.x, size.y)) {
      _buildRing(size.x, size.y, s);
    }
    final double cx = size.x / 2;
    final double cy = size.y / 2;

    // Player.
    final DateTime? settle = _playerSettleAt;
    if (settle != null && fighter.pose == FighterPose.idle && DateTime.now().isAfter(settle)) {
      _playerSettleAt = null;
      pa.play('idle', loop: true);
    }
    if (widget.game.fightWorld.victory) {
      if (pa.current != 'cheer') {
        pa.current = 'cheer';
        pa.play('uppercut_jab', from: 1.0);
        pa.current = 'cheer';
      }
    } else if (pa.count != fighter.showCount) {
      pa.count = fighter.showCount;
      final bool wasDown = pa.current == 'dying';
      switch (fighter.pose) {
        case FighterPose.idle:
          if (wasDown) {
            // The get-up is the fall run backwards, then he settles into his stance.
            pa.playReversed('dying', GameTuning.riseMs / 1000);
            _playerSettleAt = DateTime.now().add(Duration(milliseconds: GameTuning.riseMs.round()));
          } else {
            pa.play('idle', loop: true);
          }
        case FighterPose.guard:
          pa.play('block', loop: true, speed: 1.5);
        case FighterPose.slip:
          pa.play('block', speed: 1.6);
        case FighterPose.jab:
          pa.play('cross', speed: _punchSpeed, from: _crossPeak - _punchLead);
        case FighterPose.combo:
          pa.play('hook', speed: _punchSpeed, from: _hookPeak - _punchLead);
        case FighterPose.stagger:
          pa.play('stunned', speed: 1.3);
        case FighterPose.hit:
          pa.play('face_hit', speed: 1.5);
        case FighterPose.down:
          pa.play('dying', speed: 1.6);
      }
    }
    pa.node.localTransform = vm.Matrix4.identity()
      ..translateByVector3(vm.Vector3((fighter.position.x - cx) * s, (cy - fighter.position.y) * s, 0))
      ..rotateY(_faceRight)
      ..scaleByVector3(vm.Vector3.all(_charScale));

    // Opponent.
    if (shadow.state == ShadowState.tell) {
      final double t = shadow.tellProgress;
      fa.scrub('cross', _crossPeak - 0.55 + 0.43 * t);
      fa.count = shadow.enterCount;
    } else if (fa.count != shadow.enterCount) {
      fa.count = shadow.enterCount;
      switch (shadow.state) {
        case ShadowState.idle:
          fa.play(shadow.isGuarding ? 'block' : 'idle', loop: true);
        case ShadowState.tell:
          break;
        case ShadowState.lunge:
          fa.play('cross', speed: 0.12 / (GameTuning.lungeMs / 2000), from: _crossPeak - 0.12);
        case ShadowState.flinch:
          fa.play('face_hit', speed: 1.4);
        case ShadowState.down:
          fa.play('dying', speed: 1.6);
        case ShadowState.dissolve:
          break;
        case ShadowState.rise:
          fa.playReversed('dying', GameTuning.riseMs / 1000);
      }
    }
    final (double sx, double sy) = _kindScale(_spec.kind);
    final double k = _spec.size * _charScale;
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
