import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app/bootstrap.dart';
import 'game/stage3d.dart';
import 'proto/prototype3d.dart';
import 'screens/fight_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(FightScreen.menuOrientations);
  if (const bool.fromEnvironment('FACE_GALLERY')) {
    runApp(const FaceGalleryApp());
    return;
  }
  if (const bool.fromEnvironment('PROTO_3D_VIEWER')) {
    runApp(const Prototype3dApp());
    return;
  }
  runApp(const BootstrapApp());
}
