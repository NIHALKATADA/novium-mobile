# Novium Mobile

A standalone **Flutter** game & achievement tracker for Android and iOS, with a
web preview build for quickly testing on Windows. It is the mobile companion to
desktop Novium: track PC/console accounts **and** manual/Android/emulator games,
then back up to your own Google Drive or move data with JSON snapshots.

Design language: obsidian OLED surfaces, violet/cyan accents, five accent
palettes, spring-free ease-out motion, animated completion rings and coverage
for 60/120 Hz displays.

## Features

- **Dashboard** — overall completion ring, games/finished/hours stats, Continue
  Playing shelf, Almost Complete shelf, recent unlocks and platform breakdown.
- **Library** — search, status filters (Playing, Backlog, Completed, 100%),
  platform filters, five sort modes, grid/list toggle and animated covers.
- **Game detail** — status, playtime logging, interactive rating, notes, tags,
  live achievement checklist with filters, rarity/points/unlock dates, manual
  achievement editor and optional cover URLs.
- **Accounts**
  - **Steam (live sync)** — imports owned games, playtime and achievements from
    the official Steam Web API. Needs a SteamID64 and Web API key.
  - **RetroAchievements (live sync)** — imports completion progress, console
    names, box art, playtime and achievement checklists from the official API.
  - **Epic Games / PlayStation / Xbox (manual profile links)** — those
    platforms do not offer public third-party achievement APIs, so profiles are
    linked for reference and games are tracked manually.
- **Google Drive sync** — stores one `novium-sync.json` snapshot in the private
  Google Drive `appDataFolder` (`drive.appdata` scope only; not the rest of
  Drive). Back up, restore-merge or restore-replace from any signed-in device.
- **Snapshots** — pretty-printed `novium.sync.v1` JSON with a
  `desktop` compatibility block (configs, achievement caches, playtime totals
  and dashboard summary). The importer also reads desktop
  `dashboard-summary.json`, config lists and combined desktop export bundles.
- **Demo library** — one tap to load a sample collection for exploring the UI.
- **Privacy** — API keys are stored only in on-device preferences and are
  stripped from snapshots and Drive uploads.

## Project layout

```
lib/
  main.dart                 # bootstrap (SharedPreferences, demo flag)
  app.dart                  # MaterialApp, theme + StoreScope
  core/
    models/                 # Game, Achievement, Account, AppSettings
    services/               # Steam, RetroAchievements, Google Drive, snapshots
    state/                  # AppStore (ChangeNotifier) + StoreScope
    theme/                  # Novium palette, theme, platform styles
  ui/
    features/               # dashboard, library, game, accounts, settings, shell
    widgets/                # cards, covers, progress ring, sheets, toasts
test/                       # model, snapshot, service, store and widget tests
```

## Running locally

Requires Flutter 3.50+ / Dart 3.14+.

```powershell
flutter pub get
flutter analyze
flutter test
flutter run            # Android device/emulator, iOS device (on macOS) or Chrome
flutter build web      # instant Windows preview in build/web
```

Web preview with sample data:

```powershell
flutter build web --dart-define=NOVIUM_DEMO=true
```

## Steam setup

1. Open <https://steamcommunity.com/dev/apikey> and create a Web API key.
2. Find your 17-digit SteamID64 (for example via Steam profile → copy profile
   URL and a SteamID lookup).
3. Make sure **Profile → Privacy Settings → Game details** is Public, otherwise
   Steam returns no library or achievement data.
4. In Novium Mobile: **Accounts → Steam → enter SteamID64 + API key → Save &
   sync**.

Library sync imports every owned game and refreshes achievements for up to the
8 most-played games per sync. Use **Refresh from Steam** on a game page for any
other title. Playtime and current unlocks are merged without overwriting local
notes, rating or tags.

## RetroAchievements setup

1. Copy your Web API key from <https://retroachievements.org/settings>.
2. In Novium Mobile: **Accounts → RetroAchievements → enter username + Web API
   key → Save & sync**.

Progress imports every game in your completion list and loads full achievement
checklists for up to the 8 most recently played / awarded games per sync. Use
**Refresh from RetroAchievements** on a game page for others.

## Google Drive sync setup

Google Sign-In needs a Google Cloud OAuth client for this app. This is a one-time
setup and does not require a backend server.

1. Create a project at <https://console.cloud.google.com>.
2. Enable **Google Drive API** and configure the **OAuth consent screen**
   (External / Testing is fine; add your own Google account as a test user).
3. Create OAuth clients:
   - **Android**: package `com.novium.novium_mobile` with your release signing
     SHA-1 (for debug builds use the debug keystore SHA-1, e.g.
     `keytool -list -v -keystore ~/.android/debug.keystore`).
   - **Web application**: this client ID is used as the **server client ID** on
     Android (`google_sign_in` requirement).
   - **iOS** (optional): bundle `com.novium.noviumMobile`. Add its reversed
     client ID URL scheme to `ios/Runner/Info.plist` and `GIDClientID`.
4. Paste the **Web client ID** as *Web / Server OAuth Client ID* in **Settings →
   Cloud sync → Set up Google Drive** (and optionally the iOS client ID). You
   can also bake them at build time:

```powershell
flutter build apk --release `
  --dart-define=GOOGLE_SERVER_CLIENT_ID=1234567890-xxxx.apps.googleusercontent.com `
  --dart-define=GOOGLE_CLIENT_ID=1234567890-yyyy.apps.googleusercontent.com
```

5. Connect Google Drive in **Settings → Cloud sync**. **Sync now** uploads a
   snapshot; **Restore** merges or replaces from Drive. The web preview cannot
   open interactive Google Sign-In popups, so use export/import JSON there.

The app only requests `https://www.googleapis.com/auth/drive.appdata`, so it can
see only its own hidden `appDataFolder` file (`novium-sync.json`).

## Snapshot format

Snapshots are plain JSON (`schema: "novium.sync.v1"`) and can be copied via
**Settings → Data & snapshots → Export JSON snapshot**. Passwords/API keys are
never included.

```json
{
  "app": "Novium",
  "schema": "novium.sync.v1",
  "version": 1,
  "exportedAt": "2026-12-27T00:00:00.000Z",
  "games": [
    {
      "id": "demo_hades",
      "title": "Hades",
      "platform": "steam",
      "status": "playing",
      "playtimeMinutes": 1420,
      "achievements": [
        { "id": "hades_escape", "name": "Escaped the Underworld", "unlocked": true }
      ]
    }
  ],
  "accounts": [
    { "id": "acc_1", "provider": "steam", "externalId": "7656119..." }
  ],
  "desktop": {
    "configFormat": "novium-desktop-configs-v1",
    "configs": [],
    "achievementCaches": {},
    "playtimeTotals": {},
    "dashboardSummary": { "entries": {} }
  }
}
```

The desktop compatibility block mirrors desktop Novium concepts so a converter
or future desktop importer can consume configs, `<achievement id>:
{ earned, earned_time }` caches, playtime totals and dashboard summary entries.
The importer accepts either this snapshot or a single desktop
`dashboard-summary.json`, a config list, or a bundle containing
`configs` + `dashboardSummary` + `achievementCaches`.

## Android release signing

The generated template signs release builds with the debug key so
`flutter build apk --release` works out of the box. For distribution, configure
a release keystore in `android/app/build.gradle.kts` and use its SHA-1 for the
Android OAuth client.

## CI

`.github/workflows/mobile-build.yml` runs:

- `flutter analyze` + `flutter test` on Ubuntu
- **Android APK** (`flutter build apk --release`) uploaded as an artifact
- **iOS** (`flutter build ios --release --no-codesign`) packaged from macOS
- **Web preview bundle** (`flutter build web --release`) uploaded as an artifact

Push this folder to GitHub and enable Actions to get APK/iOS artifacts on every
push (iOS `.ipa` publishing still requires an Apple Developer account and
signing on macOS).
