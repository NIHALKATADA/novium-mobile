import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'core/state/app_store.dart';
import 'core/state/store_scope.dart';
import 'core/theme/novium_theme.dart';
import 'ui/features/game/game_detail_page.dart';
import 'ui/features/shell/home_shell.dart';
import 'ui/widgets/page_heading.dart';

class NoviumApp extends StatefulWidget {
  const NoviumApp({super.key, required this.store});

  final AppStore store;

  @override
  State<NoviumApp> createState() => _NoviumAppState();
}

class _NoviumAppState extends State<NoviumApp> {
  late String _accentId;
  late bool _oledBlack;

  @override
  void initState() {
    super.initState();
    _accentId = widget.store.settings.accentId;
    _oledBlack = widget.store.settings.oledBlack;
    widget.store.addListener(_onStoreChanged);
    _applySystemBars();
  }

  @override
  void didUpdateWidget(covariant NoviumApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStoreChanged);
      widget.store.addListener(_onStoreChanged);
      _onStoreChanged();
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    final settings = widget.store.settings;
    if (settings.accentId == _accentId && settings.oledBlack == _oledBlack) {
      return;
    }
    _accentId = settings.accentId;
    _oledBlack = settings.oledBlack;
    _applySystemBars();
    if (mounted) setState(() {});
  }

  void _applySystemBars() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: widget.store,
      child: MaterialApp(
        title: 'Novium',
        debugShowCheckedModeBanner: false,
        themeMode: ThemeMode.dark,
        theme: buildNoviumTheme(
          accentId: _accentId,
          oledBlack: _oledBlack,
        ),
        builder: (context, child) {
          final media = MediaQuery.of(context);
          final rawScale = media.textScaler.scale(1);
          final clamped = rawScale > 2.0 ? 2.0 : rawScale;
          return MediaQuery(
            data: media.copyWith(textScaler: TextScaler.linear(clamped)),
            child: child ?? const SizedBox.shrink(),
          );
        },
        onGenerateRoute: (settings) {
          final name = settings.name ?? '';
          if (name.startsWith('/game/')) {
            final gameId = Uri.decodeComponent(name.substring('/game/'.length));
            if (gameId.isNotEmpty) {
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => GameDetailPage(gameId: gameId),
              );
            }
          }
          return null;
        },
        home: const _RootGate(),
      ),
    );
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 200),
      switchInCurve: const Cubic(0.22, 1, 0.36, 1),
      switchOutCurve: Curves.easeIn,
      child: store.hydrated
          ? const HomeShell(key: ValueKey('shell'))
          : const _SplashScreen(key: ValueKey('splash')),
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      backgroundColor: palette.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(size: 56),
            const SizedBox(height: 16),
            Text(
              'Novium',
              style: context.texts.headlineLarge?.copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: -0.4,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Loading your library...',
              style: context.texts.bodySmall?.copyWith(
                color: palette.textMuted,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: 120,
              child: reduceMotion
                  ? const SizedBox(height: 3)
                  : LinearProgressIndicator(
                      minHeight: 3,
                      borderRadius: BorderRadius.circular(999),
                      color: palette.accent,
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
