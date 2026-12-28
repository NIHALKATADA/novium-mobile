import 'package:material_ui/material_ui.dart';

import '../models/account.dart';
import '../models/game.dart';

extension GamePlatformStyle on GamePlatform {
  IconData get icon {
    switch (this) {
      case GamePlatform.steam:
        return Icons.sports_esports_rounded;
      case GamePlatform.epic:
        return Icons.storefront_rounded;
      case GamePlatform.playStation:
        return Icons.videogame_asset_rounded;
      case GamePlatform.xbox:
        return Icons.extension_rounded;
      case GamePlatform.nintendo:
        return Icons.toys_rounded;
      case GamePlatform.retroAchievements:
        return Icons.emoji_events_rounded;
      case GamePlatform.android:
        return Icons.android_rounded;
      case GamePlatform.emulator:
        return Icons.memory_rounded;
      case GamePlatform.pc:
        return Icons.desktop_windows_rounded;
      case GamePlatform.other:
        return Icons.category_rounded;
    }
  }

  Color get color {
    switch (this) {
      case GamePlatform.steam:
        return const Color(0xFF66C0F4);
      case GamePlatform.epic:
        return const Color(0xFFCBD5E1);
      case GamePlatform.playStation:
        return const Color(0xFF60A5FA);
      case GamePlatform.xbox:
        return const Color(0xFF4ADE80);
      case GamePlatform.nintendo:
        return const Color(0xFFF87171);
      case GamePlatform.retroAchievements:
        return const Color(0xFFFBBF24);
      case GamePlatform.android:
        return const Color(0xFF3DDC84);
      case GamePlatform.emulator:
        return const Color(0xFF2DD4BF);
      case GamePlatform.pc:
        return const Color(0xFF38BDF8);
      case GamePlatform.other:
        return const Color(0xFF94A3B8);
    }
  }

  String get shortLabel {
    switch (this) {
      case GamePlatform.playStation:
        return 'PlayStation';
      case GamePlatform.retroAchievements:
        return 'Retro';
      case GamePlatform.other:
        return 'Other';
      default:
        return label;
    }
  }
}

extension AccountProviderStyle on AccountProvider {
  IconData get icon {
    switch (this) {
      case AccountProvider.steam:
        return Icons.sports_esports_rounded;
      case AccountProvider.retroAchievements:
        return Icons.emoji_events_rounded;
      case AccountProvider.epic:
        return Icons.storefront_rounded;
      case AccountProvider.playStation:
        return Icons.videogame_asset_rounded;
      case AccountProvider.xbox:
        return Icons.extension_rounded;
      case AccountProvider.unknown:
        return Icons.link_rounded;
    }
  }

  Color get color {
    switch (this) {
      case AccountProvider.steam:
        return const Color(0xFF66C0F4);
      case AccountProvider.retroAchievements:
        return const Color(0xFFFBBF24);
      case AccountProvider.epic:
        return const Color(0xFFCBD5E1);
      case AccountProvider.playStation:
        return const Color(0xFF60A5FA);
      case AccountProvider.xbox:
        return const Color(0xFF4ADE80);
      case AccountProvider.unknown:
        return const Color(0xFFA1A1B5);
    }
  }

  String get description {
    switch (this) {
      case AccountProvider.steam:
        return 'Import your Steam library, playtime and achievements with a Web API key.';
      case AccountProvider.retroAchievements:
        return 'Import your RetroAchievements completion progress and game checklists.';
      case AccountProvider.epic:
        return 'Link your Epic Games profile for reference and manual game tracking.';
      case AccountProvider.playStation:
        return 'Link your PSN profile; PSN has no public trophies API for third-party apps.';
      case AccountProvider.xbox:
        return 'Link your Xbox profile; Xbox achievements require Microsoft OAuth.';
      case AccountProvider.unknown:
        return 'Unrecognized account provider.';
    }
  }

  String get handleLabel {
    switch (this) {
      case AccountProvider.steam:
        return 'SteamID64';
      case AccountProvider.retroAchievements:
        return 'Username';
      case AccountProvider.epic:
        return 'Epic display name';
      case AccountProvider.playStation:
        return 'PSN ID';
      case AccountProvider.xbox:
        return 'Xbox gamertag';
      case AccountProvider.unknown:
        return 'Account ID';
    }
  }
}
