import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'firebase_options.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // `firebase_options.dart`-ийг `flutterfire configure` команд үүсгэнэ.
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final state = await AppState.load();
  runApp(MindfulApp(state: state));
}
