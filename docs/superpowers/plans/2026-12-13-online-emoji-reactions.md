# Online Emoji Reactions Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Players in an online match can tap one of 8 emojis. It pops up on the opponent's screen, and the sender sees a small confirmation. There is no history. A demo page shows two phones side by side without Firebase.

**Architecture:** The match document gets a single `reaction` field `{emoji, from, id}`, written with a field-level update. Both devices already watch the match document. Each screen shows a reaction whose `id` it hasn't seen before, and ignores the reaction already present when it opens. A `ReactionButton` handles sending (picker and 2 s cooldown). A `ReactionOverlay` handles receiving (dedupe and pop-up). Both are used by `OnlineGameScreen` and `OnlineResultsScreen`.

**Tech Stack:** Flutter / Dart, cloud_firestore (already a dependency), flutter_test. No new packages.

**Spec:** `docs/superpowers/specs/2026-12-13-online-emoji-reactions-design.md`

**Flutter on this machine:** `C:\devtools\flutter\bin\flutter.bat` (it may not be on the agent shell's PATH).

## Global Constraints

- No new packages (CLAUDE.md: ask the author first).
- The emoji set is exactly, in order: `👍 😂 😮 😢 😡 🎉 🔥 😏`.
- The pop-up lasts about 2 s (`Duration(milliseconds: 2000)`). The send cooldown is 2 s (`Duration(seconds: 2)`).
- `firestore.rules` is unchanged.
- `models/` and `services/` stay plain Dart with no `package:flutter` import. `lib/demo/in_memory_online_match_store.dart` is plain Dart too.
- Work test-first. `flutter analyze` must show no new issues. The 39 existing `material.dart` deprecation infos are baseline.
- The demo never ships: it is only reachable through its own `-t` entry point. Nothing in `lib/main.dart` or the menu links to it.

## Review Focus

1. **Two reactions in quick succession** (different ids). The second replaces the first pop-up at once and restarts its 2 s. Test in Task 4.
2. **A turn save re-writes the whole match** with the reaction it last saw. That same id must not pop up again on either device. Test in Task 5.
3. **Sending fails** (store throws). Show the SnackBar "Couldn't send that. Try again.", with no crash. The cooldown still applies. Test in Task 3.
4. **A legacy or malformed `reaction` field** (missing, not a map, or a non-string emoji) parses as `null`, and the match still loads. Test in Task 1.
5. **The screen closes while a pop-up or cooldown timer is pending.** There must be no setState after dispose and no pending-timer failure. Test in Task 4 (dispose mid-pop-up).

---

### Task 1: `Reaction` model and `OnlineMatch.reaction`

**Files:**
- Create: `lib/models/reaction.dart`
- Modify: `lib/models/online_match.dart`
- Test: `test/reaction_test.dart` (new)

**Interfaces:**
- Produces:
  - `class Reaction { const Reaction({required String emoji, required String from, required String id}); static const List<String> emojis; Map<String, dynamic> toJson(); static Reaction? tryParse(Object? json); }`. The class has value equality and `hashCode` over all three fields.
  - `OnlineMatch.reaction` (`Reaction?`, a constructor param defaulting to null). `copyWith({..., Reaction? reaction})` keeps the current one when the argument is omitted. `toJson()` writes `'reaction': reaction.toJson()` only when it is non-null. `fromJson` uses `Reaction.tryParse(json['reaction'])`.

- [ ] **Step 1: Write the failing tests** in `test/reaction_test.dart`:
  - `emojis is the fixed set of 8`: `expect(Reaction.emojis, ['👍','😂','😮','😢','😡','🎉','🔥','😏'])`.
  - `round-trips through JSON`: `Reaction.tryParse(r.toJson()) == r` for `Reaction(emoji: '🎉', from: 'a', id: 'x1')`.
  - `tryParse rejects bad input`: returns null for `null`, `'🎉'`, `{'emoji': '🎉', 'from': 'a'}` (no id) and `{'emoji': 3, 'from': 'a', 'id': 'x'}`.
  - `OnlineMatch keeps its reaction through JSON`: build an `OnlineMatch` with `reaction: Reaction(emoji: '🔥', from: 'b', id: 'q')`. Check that `OnlineMatch.fromJson('m', m.toJson()).reaction` equals it.
  - `OnlineMatch without a reaction field loads with null`: `toJson()` has no `'reaction'` key, and `fromJson` gives `reaction == null`.
  - `a malformed reaction field does not break the match`: `fromJson('m', {...m.toJson(), 'reaction': 'oops'})` gives `reaction == null`, and the other fields are intact.
  - `copyWith keeps the reaction unless replaced`.

- [ ] **Step 2: Run it and confirm it fails.** Run `flutter test test/reaction_test.dart`. Expect it to fail with a compile error (`Reaction` isn't defined).
- [ ] **Step 3: Implement `Reaction`** in `lib/models/reaction.dart`, and add the `reaction` field to `OnlineMatch` (constructor, `copyWith`, `toJson`, `fromJson`).
- [ ] **Step 4: Run the new tests and the existing ones.** Run `flutter test test/reaction_test.dart test/online_match_service_test.dart`. Expect PASS.
- [ ] **Step 5: Commit.**
  ```
  git add lib/models/reaction.dart lib/models/online_match.dart test/reaction_test.dart
  git commit -m "Add Reaction model and OnlineMatch.reaction"
  ```

### Task 2: Store `setReaction`, service `sendReaction`, move the in-memory store

**Files:**
- Move: `test/support/in_memory_online_match_store.dart` → `lib/demo/in_memory_online_match_store.dart` (`git mv`). Change its imports to relative/`package:dice_zee/...`.
- Modify: the 6 test imports of it, so they use `package:dice_zee/demo/in_memory_online_match_store.dart`:
  - `test/account_cleanup_test.dart`
  - `test/online_match_service_test.dart`
  - `test/widgets/friends_screen_test.dart`
  - `test/widgets/online_game_screen_test.dart`
  - `test/widgets/online_hub_screen_test.dart`
  - `test/widgets/online_matches_screen_test.dart`
- Modify: `lib/services/online_match_store.dart`, `lib/services/firestore_online_match_store.dart`, `lib/services/online_match_service.dart`
- Test: `test/online_match_service_test.dart`

**Interfaces:**
- Consumes: `Reaction`, `OnlineMatch.reaction` (Task 1).
- Produces:
  - `OnlineMatchStore.setReaction(String id, Reaction reaction) → Future<void>`. Firestore implements it as `_matches.doc(id).update({'reaction': reaction.toJson()})`. The in-memory store implements it as `copyWith(reaction:)` and then emits a change.
  - `OnlineMatchService(this._store, {Random? random})`.
  - `OnlineMatchService.sendReaction(OnlineMatch match, String uid, String emoji) → Future<Reaction>`. It throws `ArgumentError` if `emoji` isn't in `Reaction.emojis`. It throws `StateError` if `match.seatOf(uid) == null` or `match.status == OnlineMatchStatus.pending`. Otherwise it writes `Reaction(emoji, from: uid, id: <12 random chars from [a-z0-9]>)` through `setReaction` and returns it.

- [ ] **Step 1: Move the store** with `git mv`, then fix the 6 imports. Run `flutter test`. Expect PASS: it's a pure move.
- [ ] **Step 2: Write the failing tests** in the `sendReaction` group of `test/online_match_service_test.dart`. Use an active Ada–Bob match, as in that file's existing setup.
  - `stores the reaction on the match`: after `sendReaction(m, 'a', '🎉')`, `(await store.get(id))!.reaction` has `emoji '🎉'` and `from 'a'`, and its `id` equals the returned id.
  - `does not touch the game state`: `state` before equals `state` after.
  - `each send gets a fresh id`: two sends give different ids.
  - `rejects an emoji outside the set`: `sendReaction(m, 'a', '💩')` throws `ArgumentError`.
  - `rejects a non-player`: uid `'z'` throws `StateError`.
  - `rejects a pending match`: throws `StateError`.
  - `works on a finished match` (the results screen uses it).
- [ ] **Step 3: Run it and confirm it fails.** Run `flutter test test/online_match_service_test.dart`. Expect a failure (`sendReaction` isn't defined).
- [ ] **Step 4: Implement** `setReaction` (interface, Firestore and in-memory) and `sendReaction`.
- [ ] **Step 5: Run the full suite.** Run `flutter test`. Expect PASS.
- [ ] **Step 6: Commit** all files touched in this task, with the message "Send reactions through the match store; share the in-memory store with lib/demo".

### Task 3: `ReactionButton` (sending side)

**Files:**
- Create: `lib/widgets/reaction_button.dart`
- Test: `test/widgets/reaction_button_test.dart`

**Interfaces:**
- Consumes: `OnlineMatchService.sendReaction`, `Reaction.emojis`.
- Produces: `ReactionButton({Key? key, required OnlineMatch match, required String uid, required OnlineMatchService service})`. It is a StatefulWidget containing:
  - An `IconButton` with key `ValueKey('reaction_button')`, icon `Icons.emoji_emotions_outlined` and tooltip `'Send a reaction'`. Tapping it opens a picker (`showMenu` / `PopupMenuButton` or similar, the builder's choice) holding the 8 emojis, each with key `ValueKey('reaction_$emoji')`.
  - One tap on an emoji calls `sendReaction` and closes the picker.
  - After a send, whether it succeeds or not, the button is disabled (`onPressed == null`) for `ReactionButton.cooldown` (`Duration(seconds: 2)`), using a `Timer` that is cancelled in `dispose`.
  - On failure it shows the SnackBar `"Couldn't send that. Try again."`.
  - A light haptic on send: reuse `AppHaptics.hold()` (selection click).

- [ ] **Step 1: Write the failing tests.** Use the in-memory store and an active match inside `MaterialApp(home: Scaffold(appBar: AppBar(actions: [ReactionButton(...)])))`.
  - `tapping an emoji sends it`: tap `reaction_button`, then `reaction_🔥`, then `pumpAndSettle`. The store's reaction has `emoji == '🔥'` and `from == 'a'`.
  - `the picker offers exactly the 8 emojis`: `find.byKey(ValueKey('reaction_$e'))` finds one widget for each e in `Reaction.emojis`.
  - `the button cools down for 2 s after a send`: after sending, the `IconButton`'s `onPressed` is null. Pump `Duration(milliseconds: 1900)` and it's still null. Pump to 2100 ms and it's non-null.
  - `a failed send shows a message and still cools down`: use a store subclass whose `setReaction` throws. Expect `find.text("Couldn't send that. Try again.")` and `onPressed == null`.
- [ ] **Step 2: Run it and confirm it fails.** Run `flutter test test/widgets/reaction_button_test.dart`. Expect a compile failure.
- [ ] **Step 3: Implement `ReactionButton`.**
- [ ] **Step 4: Run the tests.** Same command as step 2. Expect PASS.
- [ ] **Step 5: Commit** with the message "Add ReactionButton: emoji picker with a 2 s cooldown".

### Task 4: `ReactionOverlay` (receiving side)

**Files:**
- Create: `lib/widgets/reaction_overlay.dart`
- Test: `test/widgets/reaction_overlay_test.dart`

**Interfaces:**
- Consumes: `OnlineMatch.reaction`, `OnlineMatch.names`, `OnlineMatch.seatOf`.
- Produces: `ReactionOverlay({Key? key, required OnlineMatch match, required String uid, required Widget child})`. It is a StatefulWidget that renders `Stack(fit: StackFit.expand, children: [child, if showing <pop-up>])`. `static const Duration showFor = Duration(milliseconds: 2000)`. The rules:
  - It remembers the last seen reaction id. The reaction present in the first `match` it receives (in `initState`) is marked seen and not shown.
  - When `didUpdateWidget` brings a reaction with an unseen id, the overlay shows it and starts or restarts a `Timer(showFor)` that hides it. The timer is cancelled in `dispose`.
  - **Opponent's reaction** (`from != uid`): show it large (font size about 96) and centred, with the sender's name (`match.names[match.seatOf(from)!]`) under it. It bounces or scales in and fades out over `showFor`, and is wrapped in `IgnorePointer`. Key: `ValueKey('reaction_popup_theirs')`.
  - **My own reaction**: show it small (font size about 40), near the top, with no name. Key: `ValueKey('reaction_popup_mine')`. Also `IgnorePointer`.
  - Give the pop-up subtree a `Semantics` label: `'<name> reacted <emoji>'` for theirs, `'You reacted <emoji>'` for mine.

- [ ] **Step 1: Write the failing tests.** Pump `ReactionOverlay(match: m, uid: 'b', child: SizedBox())`, then re-pump with a changed `match` to simulate snapshots.
  - `an opponent's new reaction pops up with their name`: re-pump with `reaction: Reaction(emoji: '😂', from: 'a', id: 'r1')`. Expect `find.text('😂')`, `find.text('Ada')` and `reaction_popup_theirs`.
  - `my own reaction shows the small confirmation`: `from: 'b'`. Expect `reaction_popup_mine`, and no `reaction_popup_theirs`.
  - `it is gone after 2 s`: pump `Duration(milliseconds: 2100)`, and `find.text('😂')` finds nothing.
  - `a reaction already there at open is not shown`: the first pump already carries `r1`, and nothing is shown.
  - `the same id delivered again does not replay`: show `r1`, let it expire, re-pump a new `OnlineMatch` object with the same `r1`, and nothing is shown.
  - `a second reaction replaces the first and restarts the timer`: `r1` 😂, pump 1500 ms, then `r2` 🔥. `😂` is gone and `🔥` is shown. Pump 1500 ms and `🔥` is still shown. Pump to 2100 ms after `r2` and it's gone.
  - `disposing mid-pop-up is clean`: show `r1`, then `pumpWidget(SizedBox())` immediately. The test ends with no pending-timer or setState error.
- [ ] **Step 2: Run it and confirm it fails.** Run `flutter test test/widgets/reaction_overlay_test.dart`. Expect a compile failure.
- [ ] **Step 3: Implement `ReactionOverlay`.**
- [ ] **Step 4: Run the tests.** Same command as step 2. Expect PASS.
- [ ] **Step 5: Commit** with the message "Add ReactionOverlay: show each new reaction once, for 2 s".

### Task 5: Wire both into the online screens

**Files:**
- Modify: `lib/widgets/online_game_screen.dart`, `lib/widgets/online_results_screen.dart`
- Test: `test/widgets/online_game_screen_test.dart`, plus the results-screen test file (`test/widgets/online_results_screen_test.dart` if it exists; otherwise the `rematch` group of the game-screen test).

**Interfaces:**
- Consumes: `ReactionButton` (Task 3), `ReactionOverlay` (Task 4).
- Change in `OnlineGameScreen._board`:
  - Put `ReactionButton(match:, uid: widget.user.uid, service: _service)` in the `AppBar` `actions`, before the round label. Show it only while `match.status == OnlineMatchStatus.active`.
  - Wrap the board's existing `Stack` in `ReactionOverlay(match:, uid:, child: ...)`, so the Dice Zee celebration and the reaction pop-up can both appear.
- Change in `OnlineResultsScreen`: add the same `ReactionButton` and `ReactionOverlay`, using the live `match` from its stream, while `match.rematchMatchId == null`.

- [ ] **Step 1: Write the failing tests** in `online_game_screen_test.dart`:
  - `Bob sees Ada's reaction live`: pump as `bobUser`. Call `service.sendReaction((await store.get(id))!, 'a', '🎉')`, pump, then pump 100 ms. Expect `find.text('🎉')` and `reaction_popup_theirs`.
  - `Ada's own send shows her the confirmation`: pump as `adaUser`. Tap `reaction_button`, then `reaction_🎉`, then pump. Expect `reaction_popup_mine`.
  - `a reaction already on the match at open is not shown`: send first, pump the screen after that, and expect no `🎉`.
  - `saving a turn does not replay the reaction`: pump as `bobUser`. Ada sends 🎉, pump past 2 s, and it's gone. Then Ada rolls via `adaRolls(Random(2))`, whose `saveTurn` re-writes the whole match with the same reaction. Pump, then pump 100 ms, and expect no `reaction_popup_theirs`.
  - `no reaction button on a pending match`: create a fresh `challenge` without accepting it, pump it, and expect no `reaction_button`.
  - Results screen: after `finishMatch()`, `reaction_button` is present, and a reaction sent by the opponent pops up there.
- [ ] **Step 2: Run them and confirm they fail.** Run `flutter test test/widgets/online_game_screen_test.dart`. Expect the new tests to FAIL.
- [ ] **Step 3: Wire up both screens.**
- [ ] **Step 4: Run the full suite and analyze.** Run `flutter test`, then `flutter analyze`. Expect all tests to pass, with no issues beyond the baseline deprecation infos.
- [ ] **Step 5: Commit** with the message "Online games: send and receive emoji reactions".

### Task 6: Two-phone demo page and docs

**Files:**
- Create: `lib/app_theme.dart`. Move the two `ThemeData`s out of `DiceZeeApp` into `ThemeData appTheme(Brightness brightness)`, and make `main.dart` use it.
- Create: `lib/demo/online_demo_app.dart`, `lib/demo/online_demo_main.dart`
- Test: `test/demo/online_demo_app_test.dart`
- Modify: `CLAUDE.md` (an "Emoji reactions" paragraph under Online games, plus the demo command and `lib/demo/` in the project structure). Also `.claude/launch.json`, which is local only and **not committed** because it contains a machine-specific path.

**Interfaces:**
- Consumes: `InMemoryOnlineMatchStore` (Task 2), `OnlineMatchService`, `OnlineGameScreen`, `appTheme`.
- Produces:
  - `OnlineDemoApp({Key? key, required OnlineMatchService service, required String matchId})`. It is a `MaterialApp` using `appTheme`, with `debugShowCheckedModeBanner: false`. Its home shows two panes:
    - Left pane: key `ValueKey('pane_a')`, header "Ada's phone", `OnlineGameScreen(user: AccountUser(uid: 'a', displayName: 'Ada'), ...)`.
    - Right pane: key `ValueKey('pane_b')`, header "Bob's phone", `OnlineGameScreen(user: AccountUser(uid: 'b', displayName: 'Bob'), ...)`.
    - Use a `Row` when the width is at least 700, and a `Column` otherwise.
    - Each pane is its own `Navigator` plus `ScaffoldMessenger`, so a pushed results screen or a SnackBar stays inside its own half.
  - `online_demo_main.dart`'s `main()` creates `InMemoryOnlineMatchStore` and `OnlineMatchService`, then runs `challenge(ada, bob, GameMode.standard)` and `accept(m, 'b')`, then `runApp(OnlineDemoApp(...))`. It does not initialise Firebase.

- [ ] **Step 1: Write the failing test** `a reaction sent on Ada's phone pops up on Bob's`. Use a 1600×1000 surface and pump `OnlineDemoApp`.
  - Tap `find.descendant(of: pane_a, matching: reaction_button)`, then `reaction_😂`, and pump 100 ms.
  - Expect `find.descendant(of: pane_b, matching: find.byKey(ValueKey('reaction_popup_theirs')))` to find one widget.
  - Expect `find.descendant(of: pane_a, matching: find.byKey(ValueKey('reaction_popup_mine')))` to find one widget.
  - Also test `both phones are shown`: the texts "Ada's phone" and "Bob's phone", "Your turn" in pane_a, and "Ada's turn" in pane_b.
- [ ] **Step 2: Run it and confirm it fails.** Run `flutter test test/demo/online_demo_app_test.dart`. Expect a compile failure.
- [ ] **Step 3: Implement** `appTheme`, `OnlineDemoApp` and `online_demo_main.dart`.
- [ ] **Step 4: Run the full suite and analyze.** Run `flutter test`, then `flutter analyze`. Expect PASS, with no new issues.
- [ ] **Step 5: Launch it.** Add this to the local `.claude/launch.json`: `{"name": "dice-zee-online-demo", "runtimeExecutable": "C:/devtools/flutter/bin/flutter.bat", "runtimeArgs": ["run", "-d", "web-server", "--web-port", "8091", "--web-hostname", "localhost", "-t", "lib/demo/online_demo_main.dart"], "port": 8091}`. Start it, open it, send an emoji from each side, and take a screenshot.
- [ ] **Step 6: Update CLAUDE.md.** Add the reactions paragraph, the demo run command and `lib/demo/` to the project structure.
- [ ] **Step 7: Commit** `lib/app_theme.dart`, `lib/main.dart`, `lib/demo/*`, `test/demo/*` and `CLAUDE.md` (not `.claude/launch.json`), with the message "Add a two-phone online demo page".
