import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novium_mobile/app.dart';
import 'package:novium_mobile/core/services/key_value_store.dart';
import 'package:novium_mobile/core/services/steam_service.dart';
import 'package:novium_mobile/core/state/app_store.dart';
import 'package:novium_mobile/ui/features/library/library_page.dart';
import 'package:novium_mobile/ui/widgets/game_card.dart';

Future<AppStore> _seededStore() async {
  final store = AppStore(
    storage: MemoryKeyValueStore(),
    steam: SteamService(),
  );
  await store.init();
  await store.loadDemoData();
  return store;
}

Future<void> _expectWcagGuidelines(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

void main() {
  testWidgets('Home, Library, Detail, Account, and Settings meet WCAG guidelines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final store = await _seededStore();
      await tester.pumpWidget(NoviumApp(store: store));
      await tester.pumpAndSettle();

      // 1. Home / Dashboard
      await _expectWcagGuidelines(tester);

      // 2. Library
      await tester.tap(find.byKey(const ValueKey('nav-library')));
      await tester.pumpAndSettle();
      await _expectWcagGuidelines(tester);

      // 3. Game Detail
      final card = find.descendant(
        of: find.byType(LibraryPage),
        matching: find.byType(GameGridCard),
      ).first;
      await tester.tap(card);
      await tester.pumpAndSettle();
      await _expectWcagGuidelines(tester);

      await tester.tap(find.byTooltip('Back').first);
      await tester.pumpAndSettle();

      // 4. Account
      await tester.tap(find.byKey(const ValueKey('nav-account')));
      await tester.pumpAndSettle();
      await _expectWcagGuidelines(tester);

      // 5. Settings
      await tester.tap(find.byKey(const ValueKey('nav-settings')));
      await tester.pumpAndSettle();
      await _expectWcagGuidelines(tester);
    } finally {
      handle.dispose();
    }
  });

  testWidgets('Home and Library remain overflow-free at 1.6x text scale on 360px phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(() {
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.view.reset();
    });

    final store = await _seededStore();
    await tester.pumpWidget(NoviumApp(store: store));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('nav-library')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('nav-account')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('nav-settings')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
