import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/services/key_value_store.dart';
import 'core/state/app_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF03050A),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  AppStore store;
  try {
    store = await AppStore.create();
  } catch (_) {
    store = AppStore(storage: MemoryKeyValueStore());
    await store.init();
  }

  const seedDemo = bool.fromEnvironment('NOVIUM_DEMO');
  if (seedDemo && store.games.isEmpty) {
    await store.loadDemoData();
  }

  runApp(NoviumApp(store: store));
}
