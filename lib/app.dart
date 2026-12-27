import 'package:material_ui/material_ui.dart';

import 'core/state/app_store.dart';
import 'core/state/store_scope.dart';
import 'core/theme/novium_theme.dart';
import 'ui/features/shell/home_shell.dart';
import 'ui/widgets/gradient_button.dart';
import 'ui/widgets/page_heading.dart';

class NoviumApp extends StatelessWidget {
  const NoviumApp({super.key, required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: store,
      child: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final settings = store.settings;
          return MaterialApp(
            title: 'Novium',
            debugShowCheckedModeBanner: false,
            themeMode: ThemeMode.dark,
            theme: buildNoviumTheme(
              accentId: settings.accentId,
              oledBlack: settings.oledBlack,
            ),
            builder: (context, child) {
              final media = MediaQuery.of(context);
              final scale = media.textScaler.scale(1).clamp(0.85, 1.22);
              return MediaQuery(
                data: media.copyWith(textScaler: TextScaler.linear(scale)),
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: const _RootGate(),
          );
        },
      ),
    );
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 380),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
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
    return Scaffold(
      backgroundColor: palette.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(size: 58),
            const SizedBox(height: 18),
            GradientText(
              'NOVIUM',
              style: context.texts.headlineMedium?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: 3.5,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Loading your library...',
              style: context.texts.bodySmall?.copyWith(
                color: palette.textMuted,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: 120,
              child: LinearProgressIndicator(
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
