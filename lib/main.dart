import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/state/app_store.dart';
import 'core/theme/novium_theme.dart';
import 'ui/widgets/gradient_button.dart';
import 'ui/widgets/page_heading.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _installErrorBoundaries();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  _applySystemBars(const Color(0xFF08080C));
  await _bootstrapApp();
}

void _installErrorBoundaries() {
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('Novium FlutterError: ${details.exceptionAsString()}');
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    debugPrint('Novium uncaught async error: $error\n$stack');
    return true;
  };
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      color: const Color(0xFF08080C),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: Color(0xFFF59E0B),
                size: 32,
              ),
              const SizedBox(height: 10),
              const Text(
                'Something went wrong rendering this view.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFFF4F4F7),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (kDebugMode) ...[
                const SizedBox(height: 6),
                Text(
                  details.exceptionAsString(),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF9494A8),
                    fontSize: 11,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  };
}

void _applySystemBars(Color navigationBarColor) {
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
}

Future<void> _bootstrapApp() async {
  try {
    final store = await AppStore.create();
    const seedDemo = bool.fromEnvironment('NOVIUM_DEMO');
    if (seedDemo && store.games.isEmpty) {
      await store.loadDemoData();
    }
    runApp(NoviumApp(store: store));
  } catch (error) {
    runApp(_StartupErrorApp(message: error.toString()));
  }
}

/// Shown instead of silently falling back to an in-memory store (which would
/// make every change look saved and then vanish on the next launch).
class _StartupErrorApp extends StatefulWidget {
  const _StartupErrorApp({required this.message});

  final String message;

  @override
  State<_StartupErrorApp> createState() => _StartupErrorAppState();
}

class _StartupErrorAppState extends State<_StartupErrorApp> {
  bool _retrying = false;

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    await _bootstrapApp();
    if (mounted) setState(() => _retrying = false);
  }

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF08080C);
    const surface = Color(0xFF101017);
    const border = Color(0x22FFFFFF);
    const textPrimary = Color(0xFFF4F4F7);
    const textMuted = Color(0xFF9494A8);
    const danger = Color(0xFFEF4444);

    return MaterialApp(
      title: 'Novium',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: buildNoviumTheme(accentId: 'mono', oledBlack: false),
      home: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandMark(size: 58),
                    const SizedBox(height: 20),
                    const Text(
                      'Could not load your library',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Novium could not open its local storage, so saving is '
                      'disabled to avoid losing your data. Free up some '
                      'storage space or restart the app, then try again.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: textMuted, height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: danger.withValues(alpha: 0.35),
                        ),
                      ),
                      child: SelectableText(
                        widget.message,
                        style: const TextStyle(
                          color: textMuted,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    NoviumButton(
                      label: _retrying ? 'Retrying...' : 'Try again',
                      icon: Icons.refresh_rounded,
                      expand: true,
                      onPressed: _retrying ? null : _retry,
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: _retrying
                          ? null
                          : () => SystemChannels.platform.invokeMethod<void>(
                              'SystemNavigator.pop',
                            ),
                      child: const Text('Close'),
                    ),
                    const SizedBox(height: 8),
                    const SizedBox(height: 1, child: ColoredBox(color: border)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
