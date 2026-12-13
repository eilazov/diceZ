# Dice Zee

Personal-use Yatzy-style dice game. Flutter, targeting iOS + Android by sideload
only — no App Store / Play Store release.

Design specs (newest last):
- [docs/superpowers/specs/2026-09-07-dice-zee-design.md](docs/superpowers/specs/2026-09-07-dice-zee-design.md) — core single-player game
- [docs/superpowers/specs/2026-09-07-multiplayer-and-menu-design.md](docs/superpowers/specs/2026-09-07-multiplayer-and-menu-design.md) — 2–4 players, menu, statistics
- [docs/superpowers/specs/2026-11-15-online-hub-and-menu-rework-design.md](docs/superpowers/specs/2026-11-15-online-hub-and-menu-rework-design.md) — Online hub on the main menu; local player profiles removed

## Gameplay

2–4 players, hot-seat on one device. A match is 15 rounds. On a player's turn they
roll up to 3 times (holding any dice between rolls), then commit the dice to one
of their 15 still-open categories; the device then passes to the next player. The
match ends when every player has filled all 15 categories. Highest total wins
(a shared top total is a tie). Each finished match is saved to local history.

15 categories: ones–sixes, one pair, two pairs, three of a kind, four of a kind,
full house (30), small straight (40), large straight (50), Dice Zee / yahtzee
(100), chance. No upper-section bonus, no bonus-yahtzee, no joker rules. Full
scoring table is in the core design spec.

There is no single-player or bot mode.

## Project structure

```
lib/
  models/            (plain Dart, no package:flutter import, unit-tested directly)
    score_card.dart    ScoreCategory enum + ScoreCard: pure static score(), plus
                       committed-score state (commit / isFilled / total / isComplete).
    dice_game.dart      DiceGame: a 2–4 player match. currentPlayer, round, per-turn
                       dice/held/rolls, one ScoreCard per seat, standings, winner.
                       Injectable RNG.
    game_result.dart    GameResult (playedAt, playerCount, List<PlayerScore>) +
                       PlayerScore (per-category map, total) + JSON.
    statistics.dart     Statistics.from(history): gamesPlayed, averageScore,
                       bestByCategory.
  services/
    game_storage.dart   shared_preferences wrapper: saveResult / loadHistory
                       (skips unparseable legacy entries).
  widgets/
    main_menu.dart       MainMenuScreen: Play (online), Offline Game, Statistics, Account.
    game_screen.dart     StatefulWidget; owns DiceGame; turn banner, dice, Roll,
                       shared ScoreTable, end-of-match summary + save.
    dice_row.dart        the 5 dice; tap to hold; roll animation.
    score_table.dart     one shared table: 15 category rows + totals row,
                       one column per player; active column previews + commits.
                       Owns categoryLabel() (full) + categoryShortLabel().
    statistics_screen.dart  FutureBuilder over history -> Statistics table.
  demo/                  dev-only two-phone online demo + InMemoryOnlineMatchStore.
  main.dart              DiceZeeApp: light/dark seeded themes -> MainMenuScreen.
test/
  score_card_test.dart      every scoring function + ScoreCard instance behavior.
  dice_game_test.dart       construction, roll / hold, turn + round advancement,
                            standings, winner.
  game_result_test.dart     PlayerScore / GameResult JSON round-trips.
  statistics_test.dart      aggregates, including the empty-history case.
  game_storage_test.dart    save / load / ordering / legacy-skip (prefs mock).
  widget_test.dart          app boots to the menu.
  widgets/                   one test file per widget.
```

## Friends

Signed-in accounts get a 6-char friend code (`FriendCode`, shown on the Account
page). `FriendsScreen` searches by code, sends/accepts/declines requests, lists
friends. Logic lives in `FriendService` over the `FriendStore` interface
(`FirestoreFriendStore` in prod, `test/support/in_memory_friend_store.dart` in
tests). Firestore layout and security rules: `firestore.rules` (must be
deployed/merged by hand).

## Online games

Two friends play one match from two phones, asynchronously. `liveMatches/{id}`
holds a `DiceGame` JSON snapshot (`DiceGame.toJson/fromJson`); `OnlineMatchService`
(over `OnlineMatchStore`) enforces who may accept / save a turn. Entry is the
main menu's Online button -> `OnlineHubScreen` (sign-in prompt or
`OnlineMatchesScreen`: invites, active matches, New game -> pick friend + mode,
Friends action); play in `OnlineGameScreen` (shares `TurnHeader`/`ControlDeck` with `GameScreen`). The
active player's device rolls — no anti-cheat, no push. Rematch: on the results
screen each player votes (`rematch` uid list, `arrayUnion`); the old seat 1's device
creates the new active match (seats swapped) and links it via `rematchMatchId`, and
both screens move into it (`OnlineResultsScreen`). Design:
`docs/superpowers/specs/2026-10-28-online-friend-games-design.md`. Rules in
`firestore.rules` must be republished by hand.

### Emoji reactions

In an online match (and on its results screen until the rematch starts) the
app-bar 😊 button sends one of 8 fixed emojis (`Reaction.emojis`) to the
opponent. Only the latest one is kept, as `liveMatches/{id}.reaction`
(`{emoji, from, id}`, written with a field-level update by
`OnlineMatchService.sendReaction`); `ReactionOverlay` shows each new `id` once
for 2 s and ignores the one already there when the screen opens. No history,
no push, no rules change. `ReactionButton` rests 2 s after each send. Design:
`docs/superpowers/specs/2026-12-13-online-emoji-reactions-design.md`.

### Two-phone demo (no Firebase)

`lib/demo/` holds a dev-only page that shows Ada's and Bob's phones side by
side playing one online match over `InMemoryOnlineMatchStore` (the same store
the tests use). Nothing in the app links to it:

```bash
flutter run -d web-server --web-port 8091 -t lib/demo/online_demo_main.dart
```

### Testing online games locally (Firebase emulators)

Two players are needed, and Google sign-in can't be scripted, so dev builds can run
against the Auth + Firestore emulators with two fixed test users (Ada, Bob). Nothing
touches the real project; emulator data is lost when the emulators stop.

```bash
firebase emulators:start --only auth,firestore --project demo-dicez
flutter build web --profile --dart-define=USE_EMULATOR=true   # serve build/web
```

Use `--profile` (or `flutter run`): `AppConfig.useEmulator` is forced off in release
builds, so the test-user buttons can never ship. On Android emulators add
`--dart-define=EMULATOR_HOST=10.0.2.2`. Open the app on `http://localhost:8087` (sign
in as Ada) and `http://127.0.0.1:8087` (Bob) — different origins keep separate
sign-ins. Account -> "Test user Ada/Bob", then friend code -> Friends -> challenge.
`lib/app_config.dart` holds the flags and test users.

## Account deletion

Account -> Delete account (confirm dialog). `AuthService.deleteAccount(cleanup)`
re-authenticates with the provider (Google/Apple; skipped for emulator test users),
runs `AccountCleanup` (friends + requests on both sides, friend code + profile, the
account's `liveMatches`, `users/{uid}/matches`), then deletes the Firebase user. Local
match history stays on the device. `firestore.rules` gained `allow delete` on
`friendCodes` for the owner and must be republished by hand.

## State management & navigation

Plain `StatefulWidget` + `setState`. `GameScreen` holds one `DiceGame` and rebuilds
on roll, hold-toggle, and commit; `StatisticsScreen` holds a `Future`. `DiceRow`,
`ScoreTable`, `MainMenuScreen` are stateless, taking data + callbacks. No
Provider / Riverpod / Bloc / InheritedWidget.

Navigation is plain `Navigator.push(MaterialPageRoute(...))` from the menu — no
routing package.

## Persistence

`shared_preferences` only — a single JSON key (`dice_zee.history`) holding a list
of `GameResult`. `loadHistory` silently drops entries it can't parse, so a schema
change doesn't need a migration for this personal app. Statistics are derived from
that list, not stored separately. A second key (`dice_zee.players`) is used only for the
signed-in account's profile (offline seat 1 + its statistics row); leftover manual
profiles from older versions are ignored. There are no manual local players, and
nothing but match history syncs to the cloud.

## Dependencies

`shared_preferences` is the only non-SDK dependency. **Do not add another package
without asking the author first.**

## Commands

```bash
flutter pub get          # after changing pubspec.yaml
flutter test             # run all tests
flutter analyze          # static analysis (lints from flutter_lints)
flutter run              # run on the connected device / emulator
flutter build apk        # Android sideload build (needs Android SDK)
flutter build ios        # iOS build (needs macOS + Xcode)
```

Run a single test file: `flutter test test/score_card_test.dart`

## Coding conventions

- **Small, single-responsibility files.** One model / widget / service per file.
  If a file starts doing two things, split it.
- **Pure logic separated from widgets.** Everything in `models/` and `services/`
  is plain Dart with no `package:flutter` import and is unit-tested directly.
  Widgets hold no game rules — they render state and forward callbacks.
- **Test-first.** Write the failing test before the implementation, for both new
  behavior and bug fixes. Model logic must have direct unit tests.
- **Deterministic tests.** Inject `Random` (or other nondeterminism) through
  constructors so tests can seed it.
- Keep `flutter analyze` clean — no new warnings.
- Prefer `const` constructors and immutable data where practical.
