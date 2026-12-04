import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// Throwaway 3D test screen (branch 3d-prototype only): one rigged boxer from
/// free CC0 KayKit art, driven by buttons. Reports what it does on screen so an
/// emulator or a phone run shows whether Flutter GPU works there.
class Prototype3dApp extends StatelessWidget {
  const Prototype3dApp({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(debugShowCheckedModeBanner: false, home: Prototype3dScreen());
}

class Prototype3dScreen extends StatefulWidget {
  const Prototype3dScreen({super.key});

  @override
  State<Prototype3dScreen> createState() => _Prototype3dScreenState();
}

class _Prototype3dScreenState extends State<Prototype3dScreen> {
  Scene? _scene;
  Node? _boxer;
  AnimationClip? _current;
  Timer? _back;
  String _status = 'loading';
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final Scene scene = Scene();
      final Node boxer = await loadScene('assets/3d/boxer.glb');
      scene.add(boxer);
      final List<String> names = <String>['idle', 'punch', 'block', 'block_hit', 'hit_a', 'ko_a', 'rise', 'cheer'];
      final String found = names.where((String n) => boxer.findAnimationByName(n) != null).join(',');
      setState(() {
        _scene = scene;
        _boxer = boxer;
        _status = 'loaded; clips: $found';
      });
      _play('idle', loop: true);
    } catch (e, st) {
      setState(() => _error = '$e\n$st');
    }
  }

  void _play(String name, {bool loop = false}) {
    final Node? boxer = _boxer;
    if (boxer == null) {
      return;
    }
    final Animation? a = boxer.findAnimationByName(name);
    if (a == null) {
      setState(() => _status = 'no clip $name');
      return;
    }
    _back?.cancel();
    _current?.stop();
    final AnimationClip clip = boxer.createAnimationClip(a)
      ..loop = loop
      ..play();
    _current = clip;
    setState(() => _status = 'playing $name');
    if (!loop) {
      _back = Timer(Duration(milliseconds: (a.endTime * 1000).round() + 50), () => _play('idle', loop: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final Scene? scene = _scene;
    return Scaffold(
      backgroundColor: const Color(0xFF0B1B3A),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: _error != null
                  ? SingleChildScrollView(child: Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 11)))
                  : scene == null
                      ? const Center(child: CircularProgressIndicator())
                      : SceneView(scene, camera: PerspectiveCamera(position: vm.Vector3(0, 1.1, -4.5), target: vm.Vector3(0, 0.9, 0))),
            ),
            Text(_status, style: const TextStyle(color: Colors.white70)),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              children: <Widget>[
                for (final String n in <String>['punch', 'block', 'block_hit', 'hit_a', 'ko_a', 'rise', 'cheer'])
                  OutlinedButton(onPressed: () => _play(n), child: Text(n)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
