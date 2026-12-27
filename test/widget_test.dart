import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novium_mobile/app.dart';
import 'package:novium_mobile/core/models/game.dart';
import 'package:novium_mobile/core/services/key_value_store.dart';
import 'package:novium_mobile/core/services/steam_service.dart';
import 'package:novium_mobile/core/state/app_store.dart';
import 'package:novium_mobile/ui/features/game/game_detail_page.dart';
import 'package:novium_mobile/ui/features/library/library_page.dart';
import 'package:novium_mobile/ui/widgets/game_card.dart';
import 'package:novium_mobile/ui/widgets/sheet_scaffold.dart';

Future<AppStore> _buildStore({bool seedDemo = false}) async {
  final store = AppStore(storage: MemoryKeyValueStore(), steam: SteamService());
  await store.init();
  if (seedDemo) {
    await store.loadDemoData();
  }
  return store;
}

void main() {
  testWidgets('empty dashboard renders onboarding actions', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final store = await _buildStore();
    await tester.pumpWidget(NoviumApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('NOVIUM'), findsOneWidget);
    expect(find.text('Your collection starts here'), findsOneWidget);
    expect(find.text('Load demo library'), findsOneWidget);
    expect(find.text('Connect accounts'), findsOneWidget);
  });

  testWidgets('demo library navigates to detail and toggles achievements', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final store = await _buildStore(seedDemo: true);
    await tester.pumpWidget(NoviumApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('NOVIUM'), findsOneWidget);
    expect(find.textContaining('Achievement tracker'), findsOneWidget);
    expect(find.text('Continue playing'), findsOneWidget);

    // Go to Library via bottom navigation.
    await tester.tap(find.byKey(const ValueKey('nav-library')));
    await tester.pumpAndSettle();
    expect(find.text('Library'), findsWidgets);

    // Search narrows results.
    await tester.enterText(find.byType(TextField).first, 'Hades');
    await tester.pumpAndSettle();
    final libraryHades = find.descendant(
      of: find.byType(LibraryPage),
      matching: find.text('Hades'),
    );
    expect(libraryHades, findsWidgets);

    // Open game detail.
    final gridCard = find.descendant(
      of: find.byType(LibraryPage),
      matching: find.byType(GameGridCard),
    );
    expect(gridCard, findsOneWidget);
    await tester.tap(gridCard);
    await tester.pumpAndSettle();
    expect(find.byType(GameDetailPage), findsOneWidget);
    expect(find.text('Achievement progress'), findsOneWidget);
    expect(find.text('Escaped the Underworld'), findsOneWidget);

    final before = store.gameById('demo_hades')!.unlockedAchievements;
    await tester.ensureVisible(find.text('The Family Reunion'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('The Family Reunion'));
    await tester.pumpAndSettle();
    expect(store.gameById('demo_hades')!.unlockedAchievements, before + 1);

    // Go back to library and accounts tab.
    await tester.tap(find.byTooltip('Back').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-accounts')));
    await tester.pumpAndSettle();
    expect(find.text('Sync all live accounts'), findsOneWidget);
    expect(find.text('Link Steam'), findsNothing);
    expect(find.text('Steam'), findsWidgets);

    // Settings tab shows appearance options.
    await tester.tap(find.byKey(const ValueKey('nav-settings')));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Google Drive'), findsOneWidget);
  });

  testWidgets('adding a game manually works from the dashboard sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final store = await _buildStore();
    await tester.pumpWidget(NoviumApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add a game'));
    await tester.pumpAndSettle();
    expect(find.text('Add a game'), findsWidgets);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Title'),
      'Test Game',
    );
    await tester.tap(find.text('Add to library'));
    await tester.pumpAndSettle();

    expect(store.games.length, 1);
    expect(store.games.single.title, 'Test Game');
    expect(store.games.single.platform, GamePlatform.steam);
    // Dashboard should now show the new game shelf instead of onboarding.
    expect(find.text('Your collection starts here'), findsNothing);
  });

  testWidgets(
    'demo library renders all pages without overflow at phone and tablet sizes',
    (tester) async {
      for (final size in const [
        Size(360, 640),
        Size(430, 932),
        Size(1280, 900),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        final store = await _buildStore(seedDemo: true);
        await tester.pumpWidget(NoviumApp(store: store));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('nav-library')));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(GameGridCard).first);
        await tester.pumpAndSettle();
        expect(find.byType(GameDetailPage), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('nav-accounts')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('nav-settings')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('nav-add')));
        await tester.pumpAndSettle();
        expect(find.text('Add a game'), findsWidgets);
        await tester.tap(find.byTooltip('Close').first);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('nav-home')));
        await tester.pumpAndSettle();
        // Tear down between viewport sizes.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
      addTearDown(tester.view.reset);
    },
  );

  testWidgets('account linking sheet works on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final store = await _buildStore();
    await tester.pumpWidget(NoviumApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-accounts')));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Link account'));
    await tester.pumpAndSettle();
    expect(find.text('Link an account'), findsOneWidget);

    final steamTile = find.descendant(
      of: find.byType(NoviumSheet),
      matching: find.text('Steam'),
    );
    await tester.tap(steamTile.first);
    await tester.pumpAndSettle();
    expect(find.text('Link Steam'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('account-identifier')),
      '76561198000000000',
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('account-api-key')),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('STEAM WEB API KEY'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('account-api-key')),
      'TEST-KEY',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Link an account'), findsOneWidget);
    await tester.tap(find.byTooltip('Close').first);
    await tester.pumpAndSettle();
    expect(find.text('Accounts'), findsWidgets);
  });
}
