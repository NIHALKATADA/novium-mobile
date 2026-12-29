import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novium_mobile/app.dart';
import 'package:novium_mobile/core/models/game.dart';
import 'package:novium_mobile/core/services/google_drive_service.dart';
import 'package:novium_mobile/core/services/key_value_store.dart';
import 'package:novium_mobile/core/services/steam_service.dart';
import 'package:novium_mobile/core/state/app_store.dart';
import 'package:novium_mobile/ui/features/game/game_detail_page.dart';
import 'package:novium_mobile/ui/features/library/library_page.dart';
import 'package:novium_mobile/ui/widgets/game_card.dart';

Future<AppStore> _buildStore({
  bool seedDemo = false,
  GoogleDriveService? drive,
}) async {
  final store = AppStore(
    storage: MemoryKeyValueStore(),
    steam: SteamService(),
    drive: drive,
  );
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

    expect(find.text('Novium'), findsOneWidget);
    expect(find.text('Your collection starts here'), findsOneWidget);
    expect(find.text('Load demo library'), findsOneWidget);
    expect(find.text('Google Drive sync'), findsOneWidget);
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

    expect(find.text('Novium'), findsOneWidget);
    expect(find.text('Played completion'), findsOneWidget);
    expect(find.text('Continue playing'), findsOneWidget);

    // Tapping Playtime stat opens per-game Library breakdown sheet.
    await tester.tap(find.text('Playtime'));
    await tester.pumpAndSettle();
    expect(find.text('Library breakdown'), findsOneWidget);
    expect(find.textContaining('of total'), findsWidgets);
    await tester.tap(find.byTooltip('Close').first);
    await tester.pumpAndSettle();

    // Go to Library via bottom navigation.
    await tester.tap(find.byKey(const ValueKey('nav-library')));
    await tester.pumpAndSettle();
    expect(find.text('Library'), findsWidgets);

    // Search narrows results (after debounce).
    await tester.enterText(find.byType(TextField).first, 'Hades');
    await tester.pump(const Duration(milliseconds: 200));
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
    await tester.scrollUntilVisible(
      find.text('Escaped the Underworld'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Escaped the Underworld'), findsOneWidget);

    // Achievement search inside detail filters cleanly.
    final achSearch = find.descendant(
      of: find.byType(GameDetailPage),
      matching: find.byType(TextField),
    );
    expect(achSearch, findsOneWidget);
    await tester.enterText(achSearch, 'Reunion');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('The Family Reunion'), findsOneWidget);
    expect(find.text('Escaped the Underworld'), findsNothing);
    await tester.tap(find.byTooltip('Clear achievement search'));
    await tester.pumpAndSettle();

    final before = store.gameById('demo_hades')!.unlockedAchievements;
    await tester.scrollUntilVisible(
      find.text('The Family Reunion'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('The Family Reunion'));
    await tester.pumpAndSettle();
    expect(store.gameById('demo_hades')!.unlockedAchievements, before + 1);

    // Go back to library and the Account tab (Google sign-in only).
    await tester.tap(find.byTooltip('Back').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-account')));
    await tester.pumpAndSettle();
    expect(find.text('One login, every platform'), findsOneWidget);
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(find.text('Set up Google Drive'), findsNothing);
    expect(find.text('Edit OAuth client IDs'), findsNothing);
    expect(find.text('Sync all live accounts'), findsNothing);
    expect(find.text('Link Steam'), findsNothing);
    expect(find.text('Steam'), findsWidgets);

    // Settings tab shows appearance options and cloud sync.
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

        await tester.tap(find.byKey(const ValueKey('nav-account')));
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

  testWidgets(
    'account tab offers single-tap Google Sign-In with no manual OAuth form',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final store = await _buildStore();
      await tester.pumpWidget(NoviumApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('nav-account')));
      await tester.pumpAndSettle();

      expect(find.text('Sign in with Google'), findsOneWidget);
      expect(find.text('Set up Google Drive'), findsNothing);
      expect(find.text('Edit OAuth client IDs'), findsNothing);
      expect(find.text('OAuth setup'), findsNothing);

      await tester.tap(find.text('Sign in with Google'));
      await tester.pumpAndSettle();
      expect(find.text('Google Drive OAuth setup'), findsNothing);
      expect(
        find.textContaining('not configured in this build'),
        findsOneWidget,
      );

      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('Sign in with Google connects the single Google account', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final drive = GoogleDriveService(
      client: MockClient((request) async {
        if (request.url.path == '/drive/v3/files') {
          return http.Response('{"files":[]}', 200);
        }
        return http.Response('not found', 404);
      }),
      authHeadersProvider: ({required bool interactive}) async => {
        'Authorization': 'Bearer test',
      },
      accountProvider: ({required bool interactive}) async =>
          const DriveAccountInfo(
            email: 'player@gmail.com',
            displayName: 'Player',
          ),
    );
    final store = await _buildStore(drive: drive);
    await store.updateSettings(
      store.settings.copyWith(
        driveServerClientId: '123-web.apps.googleusercontent.com',
      ),
    );
    await tester.pumpWidget(NoviumApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-account')));
    await tester.pumpAndSettle();

    expect(find.text('Sign in with Google'), findsOneWidget);
    await tester.tap(find.text('Sign in with Google'));
    await tester.pumpAndSettle();

    expect(store.driveConnected, isTrue);
    expect(store.settings.driveEmail, 'player@gmail.com');
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Sync now'), findsOneWidget);
    expect(find.text('Restore'), findsOneWidget);

    // Let the confirmation toast expire before the test ends.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'account tab renders connected Google Drive controls at phone and tablet sizes',
    (tester) async {
      addTearDown(tester.view.reset);
      for (final size in const [
        Size(360, 640),
        Size(430, 932),
        Size(1280, 900),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        final store = await _buildStore(seedDemo: true);
        await store.updateSettings(
          store.settings.copyWith(
            driveEmail: 'player@gmail.com',
            lastDriveSyncMessage: 'Backed up 6 games to Google Drive',
            lastDriveSyncAt: DateTime.utc(2026, 12, 27, 12, 30),
          ),
        );
        await tester.pumpWidget(NoviumApp(store: store));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('nav-account')));
        await tester.pumpAndSettle();

        expect(find.text('Connected'), findsOneWidget);
        expect(find.text('player@gmail.com'), findsOneWidget);
        expect(find.text('Sync now'), findsOneWidget);
        expect(find.text('Restore'), findsOneWidget);
        expect(find.text('Disconnect'), findsOneWidget);
        expect(find.text('OAuth setup'), findsNothing);
        expect(find.text('Sign in with Google'), findsNothing);
        expect(find.text('Link account'), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'opening and closing games across Home and Library isolates Hero tags with zero stuck shuttles',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final store = await _buildStore(seedDemo: true);
      await tester.pumpWidget(NoviumApp(store: store));
      await tester.pumpAndSettle();

      // Visit Library so both Home and Library are mounted inside IndexedStack.
      await tester.tap(find.byKey(const ValueKey('nav-library')));
      await tester.pumpAndSettle();

      // Switch back to Home while Library remains mounted offstage.
      await tester.tap(find.byKey(const ValueKey('nav-home')));
      await tester.pumpAndSettle();

      // Inactive IndexedStack tabs must disable HeroMode so offstage covers
      // cannot collide with or stall active tab transitions.
      final heroModes = tester
          .widgetList<HeroMode>(find.byType(HeroMode, skipOffstage: false))
          .toList();
      expect(heroModes.where((m) => m.enabled).length, 1);

      // Open and close a game from Home's Continue playing shelf.
      await tester.tap(find.text('Hades').first);
      await tester.pumpAndSettle();
      expect(find.byType(GameDetailPage), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(GameDetailPage), findsNothing);
      expect(tester.takeException(), isNull);

      // Switch to Library grid and open/close the same game.
      await tester.tap(find.byKey(const ValueKey('nav-library')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hades').first);
      await tester.pumpAndSettle();
      expect(find.byType(GameDetailPage), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(GameDetailPage), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'settings offers Remove demo library after loading demo games without erasing user games',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final store = await _buildStore();
      await store.addGame(
        Game(
          id: 'user_real_1',
          title: 'My Real Game',
          platform: GamePlatform.steam,
          status: GameStatus.playing,
          addedAt: DateTime.utc(2026, 12, 29),
          updatedAt: DateTime.utc(2026, 12, 29),
        ),
      );
      expect(store.hasDemoGames, isFalse);

      await tester.pumpWidget(NoviumApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('nav-settings')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Load demo library'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Load demo library'));
      await tester.pumpAndSettle();

      expect(store.hasDemoGames, isTrue);
      expect(find.text('Remove demo library'), findsOneWidget);
      expect(find.text('Load demo library'), findsNothing);

      await tester.tap(find.text('Remove demo library'));
      await tester.pumpAndSettle();

      expect(store.hasDemoGames, isFalse);
      expect(store.totalGames, 1);
      expect(store.games.single.title, 'My Real Game');
      expect(find.text('Load demo library'), findsOneWidget);

      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    },
  );
}
