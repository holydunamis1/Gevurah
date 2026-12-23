import 'dart:async';
import 'dart:math' as math;

import 'package:flame/components.dart' show Vector2;
import 'package:flutter/widgets.dart' hide Animation;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../theme/tokens.dart';
import 'boxing_game.dart';
import 'components/boxer_art.dart' show BoxerArt, BoxerLook;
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

/// In the 'dying' clip he is standing until about 1.2 s and flat on the floor from 2.8 s.
const double _fallFrom = 1.2;
const double _floorAt = 2.8;

class _Actor {
  _Actor(this.node);

  final Node node;
  final Map<String, AnimationClip> clips = <String, AnimationClip>{};
  String? current;
  int count = -1;
  double _speed = 1;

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
    _speed = speed;
    current = name;
  }

  /// Runs the playing clip at [k] times its own speed (the knockout's slow motion).
  void applyScale(double k) {
    final String? name = current;
    final AnimationClip? c = name == null ? null : clips[name];
    if (c != null) {
      c.playbackTimeScale = _speed * k;
    }
  }

  /// Plays [name] backwards from its last frame so that it takes [seconds]
  /// (the fall run in reverse is the get-up).
  void playReversed(String name, double seconds) {
    // The fall is on the floor from [_floorAt]; the get-up runs back to [_fallFrom].
    final double end = math.min(_floorAt, node.findAnimationByName(name)!.endTime);
    play(name, speed: -(end - _fallFrom) / seconds, from: end);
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
  DateTime? _playerPunchAt;
  DateTime? _playerSlipAt;
  DateTime? _foeLungeAt;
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
      _tint(f, _spec.body, _spec.belly, _spec.accent);
      _dress(f, _spec);
      _dressPlayer(p, widget.game.look);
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
      debugPrint('STAGE3D_ERROR $e\n$st');
      setState(() => _error = '$e\n$st');
    }
  }

  Node? _ringModel;
  Node? _backdropModel;

  static double _lin(double v) => math.pow(v, 2.2).toDouble();

  static vm.Vector4 _v4(Color c) => vm.Vector4(_lin(c.r), _lin(c.g), _lin(c.b), 1);

  /// The model's skin, trunks and gloves are plain colours (no texture); a
  /// foe gets its own colours by matching each part's base colour: body colour
  /// for the skin, belly colour for the trunks, accent colour for the gloves and
  /// everything that is the accent (hair, spikes, plates).
  static void _tint(Node root, Color? skin, Color? trunks, Color? gloves) {
    final List<(vm.Vector4, Color)> map = <(vm.Vector4, Color)>[
      if (skin != null) (vm.Vector4(0xb8 / 255, 0x76 / 255, 0x4a / 255, 1), skin),
      if (trunks != null) (vm.Vector4(0xe0 / 255, 0xb0 / 255, 0x20 / 255, 1), trunks),
      if (gloves != null) (vm.Vector4(0xc0 / 255, 0x18 / 255, 0x18 / 255, 1), gloves),
    ];
    for (final Node n in root.meshNodes) {
      final Mesh? mesh = n.mesh;
      if (mesh == null) {
        continue;
      }
      for (final MeshPrimitive prim in mesh.primitives) {
        final Material m = prim.material;
        if (m is! PhysicallyBasedMaterial) {
          continue;
        }
        for (final (vm.Vector4 key, Color colour) in map) {
          final vm.Vector4 d = m.baseColorFactor - key;
          if (d.x.abs() + d.y.abs() + d.z.abs() < 0.03) {
            // A fresh material per boxer, so tinting one never recolours the other.
            prim.material = PhysicallyBasedMaterial()
              ..baseColorFactor = _v4(colour)
              ..metallicFactor = 0.02
              ..roughnessFactor = 0.7;
            break;
          }
        }
      }
    }
  }

  /// The model carries every face, hair style, body part and extra as separate parts named
  /// `v_<kind>_<name>`; a boxer keeps only the parts that its design entry asks for.
  static void _keepOnly(Node root, Set<String> keep) {
    for (final Node n in root.meshNodes) {
      if (n.name.startsWith('v_') && !keep.contains(n.name)) {
        n.mesh = null;
      }
    }
  }

  static void _dress(Node root, CharacterSpec s) {
    _keepOnly(root, <String>{
      'v_eyes_${s.eyes.name}',
      'v_mouth_${s.mouth.name}',
      'v_hair_${s.kind.name}',
      'v_body_${s.kind.name}',
      'v_belly',
      for (final Extra e in s.extras) 'v_extra_${e.name}',
    });
  }

  /// The player keeps his own skin; the gloves and trunks are the ones he wears, and the
  /// headband and emblem he has chosen are built from plain blocks and fixed to his head and hips.
  static void _dressPlayer(Node root, BoxerLook look) {
    _tint(root, null, look.trunks, look.glove);
    _keepOnly(root, const <String>{'v_eyes_player', 'v_mouth_smirk', 'v_hair_player'});
    final Color? band = look.headband;
    if (band != null) {
      root.getChildByName('mixamorig:Head')?.add(_headband(band));
    }
    if (look.emblem.isNotEmpty) {
      final Node? hips = root.getChildByName('mixamorig:Hips');
      if (hips != null) {
        // The camera sees one side of him or the other, so the badge sits on both hips.
        hips.add(_badge(look.emblem, look.emblemColor, -1));
        hips.add(_badge(look.emblem, look.emblemColor, 1));
      }
    }
  }

  /// One flat block of [c]: [w] x [h] x [d] metres at ([x], [y]), turned [rot] about its own depth axis.
  static Node _part(Color c, double w, double h, double d, double x, double y, [double rot = 0]) {
    final UnlitMaterial m = UnlitMaterial()..baseColorFactor = _v4(c);
    return Node(
      mesh: Mesh(CuboidGeometry(vm.Vector3(w, h, d)), m),
      localTransform: vm.Matrix4.translation(vm.Vector3(x, y, 0))..rotateZ(rot),
    );
  }

  /// Model parts sit in a rig that is in centimetres: this carries a child from model
  /// metres into the bone's own space (the same shift the model's own hair carries).
  static vm.Matrix4 _asBone(double x, double y, double z) => vm.Matrix4.translation(vm.Vector3(x, y, z))..scaleByDouble(100.0, 100.0, 100.0, 1.0);

  /// A band round the forehead, just above the eyes, with a knot and two tails at the back.
  static Node _headband(Color c) {
    final Node holder = Node(localTransform: _asBone(-0.0096, -160.075, 0.3408));
    const int segs = 16;
    const double rx = 0.126;
    const double rz = 0.172;
    const double cy = 1.80;
    for (int i = 0; i < segs; i++) {
      final double a0 = 2 * math.pi * i / segs;
      final double a1 = 2 * math.pi * (i + 1) / segs;
      final double x0 = rx * math.sin(a0);
      final double z0 = rz * math.cos(a0);
      final double x1 = rx * math.sin(a1);
      final double z1 = rz * math.cos(a1);
      final double len = math.sqrt((x1 - x0) * (x1 - x0) + (z1 - z0) * (z1 - z0)) * 1.08;
      final double yaw = math.atan2(x1 - x0, z1 - z0);
      final UnlitMaterial m = UnlitMaterial()..baseColorFactor = _v4(c);
      holder.add(Node(
        mesh: Mesh(CuboidGeometry(vm.Vector3(0.014, 0.034, len)), m),
        localTransform: vm.Matrix4.translation(vm.Vector3((x0 + x1) / 2, cy, (z0 + z1) / 2))..rotateY(yaw),
      ));
    }
    final UnlitMaterial tm = UnlitMaterial()..baseColorFactor = _v4(BoxerArt.shade(c, 0.12));
    for (final double dx in <double>[-0.018, 0.018]) {
      holder.add(Node(
        mesh: Mesh(CuboidGeometry(vm.Vector3(0.022, 0.1, 0.012)), tm),
        localTransform: vm.Matrix4.translation(vm.Vector3(dx, cy - 0.05, -rz - 0.012))..rotateZ(dx < 0 ? 0.18 : -0.18),
      ));
    }
    return holder;
  }

  /// A small badge on the outer side of the hip ([side] -1 or 1), drawn from blocks in the
  /// same five shapes as the 2D emblems.
  static Node _badge(String kind, Color c, int side) {
    // Hips bone: its own frame is world-aligned at one hundredth scale, origin 0.998 m up.
    final Node holder = Node(
      localTransform: vm.Matrix4.translation(vm.Vector3(side * 20.8, 4.4, -1.0))
        ..rotateY(side * math.pi / 2)
        ..scaleByDouble(100.0, 100.0, 100.0, 1.0),
    );
    const double d = 0.012;
    switch (kind) {
      case 'cross':
        holder
          ..add(_part(c, 0.02, 0.09, d, 0, 0))
          ..add(_part(c, 0.07, 0.02, d, 0, 0.012));
      case 'star':
        holder
          ..add(_part(c, 0.06, 0.06, d, 0, 0))
          ..add(_part(c, 0.06, 0.06, d, 0, 0, math.pi / 4));
      case 'crown':
        holder
          ..add(_part(c, 0.085, 0.022, d, 0, -0.03))
          ..add(_part(c, 0.018, 0.05, d, -0.032, -0.005))
          ..add(_part(c, 0.018, 0.07, d, 0, 0.005))
          ..add(_part(c, 0.018, 0.05, d, 0.032, -0.005));
      case 'flame':
        holder
          ..add(_part(c, 0.05, 0.05, d, 0, 0, math.pi / 4))
          ..add(_part(c, 0.03, 0.03, d, 0, 0.035, math.pi / 4));
      case 'laurel':
        for (int i = 0; i < 9; i++) {
          final double a = math.pi * 0.7 + i * math.pi * 1.6 / 8;
          holder.add(_part(c, 0.022, 0.022, d, 0.042 * math.cos(a), 0.042 * math.sin(a), a));
        }
    }
    return holder;
  }

  static const double _modelHeight = 2.2;

  /// The boxer model is 1.73 tall; this makes it as tall as the 2D figure.
  static const double _charScale = 0.72;

  /// Units per metre for the ring model, matched to the boxers.
  static const double _ringScale = 1.1;

  /// Seconds into each Mixamo clip at which the glove is fully out (measured
  /// from the hand's reach), and how long before that a punch starts playing.
  static const double _crossPeak = 0.51;
  static const double _hookPeak = 1.13;
  static const double _uppercutPeak = 1.2;
  static const double _punchLead = 0.20;
  static const double _punchSpeed = 1.8;


  /// Boxers fight at glove range: each steps in from the base spacing, and a
  /// punch carries its owner forward so the glove lands on the other's face.
  static const double _closeIn = 0.36;
  static const double _lungeReach = 0.24;

  /// The slip: how far he steps back and how much lower he gets (share of his height).
  static const double _slipBack = 0.30;
  static const double _slipDip = 0.12;

  /// 0 to 1: a punch thrown [since] ago, peaking at [peak] seconds.
  static double _bump(DateTime? since, double peak) {
    if (since == null) {
      return 0;
    }
    final double t = DateTime.now().difference(since).inMicroseconds / 1e6;
    if (t < 0) {
      return 0;
    }
    if (t < peak) {
      final double u = t / peak;
      return u * u * (3 - 2 * u);
    }
    return math.max(0.0, 1 - (t - peak) / 0.28);
  }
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

  static (double, double) _kindScale(BodyKind k) => switch (k) {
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
    final double timeScale = widget.game.fightWorld.timeScale;
    pa.applyScale(timeScale);
    fa.applyScale(timeScale);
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
        pa.play('uppercut_jab', from: 0.3);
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
          _playerSlipAt = DateTime.now();
          pa.play('block', speed: 1.6);
        case FighterPose.jab:
          _playerPunchAt = DateTime.now();
          pa.play('cross', speed: _punchSpeed, from: _crossPeak - _punchLead);
        case FighterPose.combo:
          _playerPunchAt = DateTime.now();
          pa.play('hook', speed: _punchSpeed, from: _hookPeak - _punchLead);
        case FighterPose.uppercut:
          _playerPunchAt = DateTime.now();
          pa.play('uppercut_jab', speed: _punchSpeed, from: _uppercutPeak - _punchLead);
        case FighterPose.stagger:
          pa.play('stunned', speed: 1.3);
        case FighterPose.hit:
          pa.play('face_hit', speed: 1.5);
        case FighterPose.down:
          pa.play('dying', speed: 1.6, from: _fallFrom);
      }
    }
    // A slip has no clip of its own (it plays the guard clip): he also steps back and ducks.
    final double slip = _bump(_playerSlipAt, 0.12);
    pa.node.localTransform = vm.Matrix4.identity()
      ..translateByVector3(vm.Vector3((fighter.position.x - cx) * s + _closeIn + _lungeReach * _bump(_playerPunchAt, _punchLead / _punchSpeed) - _slipBack * slip, (cy - fighter.position.y) * s, 0))
      ..rotateY(_faceRight)
      ..scaleByVector3(vm.Vector3(_charScale, _charScale * (1 - _slipDip * slip), _charScale));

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
          _foeLungeAt = DateTime.now();
          fa.play('cross', speed: 0.12 / (GameTuning.lungeMs / 2000), from: _crossPeak - 0.12);
        case ShadowState.flinch:
          fa.play('face_hit', speed: 1.4);
        case ShadowState.down:
          fa.play('dying', speed: 1.6, from: _fallFrom);
        case ShadowState.dissolve:
          break;
        case ShadowState.rise:
          fa.playReversed('dying', GameTuning.riseMs / 1000);
      }
    }
    final (double sx, double sy) = _kindScale(_spec.kind);
    final double k = _spec.size * _charScale;
    // A beaten foe stays on the canvas for the count rather than fading out.
    const double fade = 1.0;
    fa.node.localTransform = vm.Matrix4.identity()
      ..translateByVector3(vm.Vector3((shadow.position.x - cx) * s - _closeIn - _lungeReach * _bump(_foeLungeAt, 0.09), (cy - shadow.position.y) * s, 0))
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

/// Test screen for the emulator (--dart-define=FACE_GALLERY=true): one boxer big in frame, the player
/// first and then every opponent; a tap shows the next. Lets a screenshot judge faces, hair, bodies and extras.
class FaceGalleryApp extends StatelessWidget {
  const FaceGalleryApp({super.key});

  @override
  Widget build(BuildContext context) => const Directionality(textDirection: TextDirection.ltr, child: _FaceGallery());
}

class _FaceGallery extends StatefulWidget {
  const _FaceGallery();

  @override
  State<_FaceGallery> createState() => _FaceGalleryState();
}

class _FaceGalleryState extends State<_FaceGallery> {
  final List<String> _ids = <String>['player', ...CharacterSpec.ids];
  int _i = -1;
  Scene? _scene;
  _Actor? _actor;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_next());
  }

  Future<void> _next() async {
    if (_busy) {
      return;
    }
    _busy = true;
    try {
      final int i = (_i + 1) % _ids.length;
      final Node n = await loadScene('assets/3d/boxer.glb');
      double sx = 1, sy = 1, k = 1;
      if (_ids[i] == 'player') {
        _Stage3dState._dressPlayer(n, Fighter.standardLook);
      } else {
        final CharacterSpec s = CharacterSpec.forId(_ids[i]);
        _Stage3dState._tint(n, s.body, s.belly, s.accent);
        _Stage3dState._dress(n, s);
        (sx, sy) = _Stage3dState._kindScale(s.kind);
        k = s.size;
      }
      final Scene scene = Scene();
      n.localTransform = vm.Matrix4.identity()
        ..rotateY(-0.45)
        ..scaleByVector3(vm.Vector3(sx * k, sy * k, sx * k));
      scene.add(_Stage3dState._box(const Color(0xFF2A3350), 40, 40, 0.1, 0, 0, 8));
      scene.add(n);
      final _Actor a = _Actor(n)..play('idle', loop: true);
      setState(() {
        _i = i;
        _scene = scene;
        _actor = a;
      });
    } catch (e, st) {
      setState(() => _error = '$e\n$st');
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final Scene? scene = _scene;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (TapUpDetails d) {
        final double f = d.localPosition.dy / MediaQuery.sizeOf(context).height;
        if (f < 0.5) {
          unawaited(_next());
        } else if (f < 0.6) {
          _actor?.play('dying');
        } else if (f < 0.7) {
          _actor?.play('dying', speed: 1.6, from: _fallFrom);
        } else if (f < 0.8) {
          _actor?.play('stunned', speed: 1.3);
        } else if (f < 0.9) {
          _actor?.play('hit');
        } else {
          _actor?.playReversed('dying', 0.9);
        }
      },
      child: Stack(
        children: <Widget>[
          const Positioned.fill(child: ColoredBox(color: Color(0xFF2A3350))),
          if (scene != null && _actor != null)
            Positioned.fill(
              child: SceneView(scene, onTick: (Duration e, double dt) {}, camera: PerspectiveCamera(fovRadiansY: 20 * math.pi / 180, position: vm.Vector3(0, 1.4, -4.6), target: vm.Vector3(0, 1.25, 0))),
            ),
          Positioned(
            left: 12,
            bottom: 24,
            child: Text(_error ?? (_i < 0 ? 'loading' : '${_i + 1}/${_ids.length}  ${_ids[_i]}'), style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 22, decoration: TextDecoration.none)),
          ),
        ],
      ),
    );
  }
}

/// The boxer of the profile screen: the fight's own 3D model, standing in his
/// guard, wearing the gloves and trunks he has chosen.
class BoxerPreview3d extends StatefulWidget {
  const BoxerPreview3d({super.key, required this.look, required this.background});

  final BoxerLook look;
  final Color background;

  @override
  State<BoxerPreview3d> createState() => _BoxerPreview3dState();
}

class _BoxerPreview3dState extends State<BoxerPreview3d> {
  Scene? _scene;
  _Actor? _actor;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(BoxerPreview3d old) {
    super.didUpdateWidget(old);
    if (old.look != widget.look || old.background != widget.background) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final int token = ++_token;
    try {
      final Node n = await loadScene('assets/3d/boxer.glb');
      _Stage3dState._dressPlayer(n, widget.look);
      n.localTransform = vm.Matrix4.identity()..rotateY(-0.45);
      final Scene scene = Scene()
        ..add(_Stage3dState._box(widget.background, 40, 40, 0.1, 0, 0, 8))
        ..add(n);
      final _Actor actor = _Actor(n)..play('idle', loop: true);
      if (mounted && token == _token) {
        setState(() {
          _scene = scene;
          _actor = actor;
        });
      }
    } catch (e, st) {
      debugPrint('BoxerPreview3d $e\n$st');
    }
  }

  @override
  Widget build(BuildContext context) {
    final Scene? scene = _scene;
    if (scene == null || _actor == null) {
      return ColoredBox(color: widget.background);
    }
    return SceneView(
      scene,
      onTick: (Duration e, double dt) {},
      camera: PerspectiveCamera(fovRadiansY: 23 * math.pi / 180, position: vm.Vector3(0, 0.92, -4.6), target: vm.Vector3(0, 0.9, 0)),
    );
  }
}
