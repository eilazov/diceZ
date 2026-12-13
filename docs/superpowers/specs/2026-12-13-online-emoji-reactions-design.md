# Online emoji reactions — design

Date: 2026-12-13. Status: approved by the author in conversation.

## Intent

Let two friends in an online match send each other quick emoji reactions
("nice roll 🎉", a teasing 😏), so a match feels more like playing together.
A reaction is a fire-and-forget event: it pops up on the other phone and is
gone. There is no chat and no history.

## Goals

- From an online match, one tap sends one emoji from a fixed set to the
  opponent.
- The opponent, if they have that match open, sees it pop up over the board.
- The sender gets a small confirmation on their own screen.
- A demo page shows both sides (sender and receiver) on one screen, with no
  Firebase, sign-in, friends or emulator setup.

## Non-goals

- No chat, no free text, no full emoji keyboard (it would need a new
  package; CLAUDE.md requires asking first).
- No history: nothing is listed or replayed later.
- No push notifications: a player who doesn't have the match open misses the
  reaction, and won't see it later.
- No reactions in offline (hot-seat) games.

## Anti-goals

- A reaction must never change, delay or overwrite game state.
- An old reaction must never replay when someone opens a match.
- No spam: no rapid-fire stream of emojis covering the board.

## What the player sees

- An emoji button (😊 icon) in the online game's app bar, beside
  "vs <opponent>".
- Tapping it opens a single row of 8 emojis: 👍 😂 😮 😢 😡 🎉 🔥 😏. One tap
  sends it and closes the row.
- On the opponent's screen the emoji appears large in the middle of the board
  with the sender's name ("Bob"). It bounces in and fades out after about 2 s.
  It doesn't block play.
- The sender sees a smaller version of their own emoji for the same time, as
  confirmation it was sent.
- After one send, the button is disabled for 2 s.
- Reactions work on either player's turn while the match is active. When the
  match has finished, they are available only on the results screen while the
  rematch is being decided.

## Approaches

1. **"Last reaction" field on the match document (chosen).** `liveMatches/{id}`
   gets a `reaction` map `{emoji, from, id}`, written with a field-level
   update. Both devices already watch this document, so it needs no new
   listener and no rules change. Each send replaces the previous one, so there
   is no history.
2. **Reactions subcollection** (`liveMatches/{id}/reactions/*`). It would need
   new Firestore rules (republished by hand), cleanup of old documents, and
   changes to account-deletion cleanup. That's more moving parts for no gain
   at this scale.
3. **Realtime Database / push messaging.** This needs new packages and
   backend setup, and CLAUDE.md asks that no new package be added without the
   author's approval. Rejected.

## Decided how

- **Model:** a plain-Dart `Reaction` value (`emoji`, `from` uid, `id`, a
  unique string per send). `OnlineMatch` gains `reaction` (nullable), parsed
  from and written to JSON. A missing or malformed field reads as null.
- **Allowed emojis:** a const list of the 8 above, in the model layer. The
  service rejects anything else and any sender who isn't a player.
- **Store:** `OnlineMatchStore.setReaction(matchId, reaction)`. The Firestore
  store does `doc.update({'reaction': ...})`, so it can't overwrite turn
  state. The in-memory store mirrors this.
- **Service:** `OnlineMatchService.sendReaction(match, uid, emoji)` validates
  and generates the id. The random source is injected, so tests are
  deterministic.
- **Showing it:** the game screen remembers the last reaction id it has seen,
  in the same way `_seenRoll` works today:
  - The reaction already present in the first snapshot is ignored.
  - A new id from the opponent shows the big pop-up.
  - A new id from me shows the small confirmation.
- **Cooldown:** 2 s, enforced in the screen. It is UI-only, which is fine
  because there's no anti-cheat by design.
- **Rules:** none needed. Players can already update their own match.
  `firestore.rules` stays as is.

## Demo page

- A separate entry point, `lib/demo/online_demo_main.dart`, run with
  `flutter run -d web-server -t lib/demo/online_demo_main.dart` (plus a
  `.claude/launch.json` entry). It isn't reachable from the real app, so it
  never ships.
- It shows two real `OnlineGameScreen`s side by side, "Ada" on the left and
  "Bob" on the right. Each is a real `OnlineGameScreen` driven by one shared
  in-memory match store, with a match already accepted and active. Sending an
  emoji on one side pops it up on the other. You can also play turns.
- The in-memory store moves from `test/support/` to `lib/demo/`, and tests
  import it from there, so the demo and the tests share one implementation.
- On a narrow window the two screens stack vertically.

## Testing (test-first, per CLAUDE.md)

- `Reaction` / `OnlineMatch` JSON round-trip, including a missing or bad
  `reaction` field.
- Service tests:
  - It rejects an unknown emoji and a non-player sender.
  - It writes via `setReaction`.
  - It never touches `state`.
- `OnlineGameScreen` widget tests:
  - The opponent's reaction pops up.
  - My own reaction shows the small confirmation.
  - A reaction present at open is not shown.
  - The button is disabled for 2 s after sending.
  - Saving a turn doesn't clear or replay a reaction.

## Left to the builder

- The exact animation curve, sizes and placement, within "big, centred,
  ~2 s, non-blocking".
- How the picker row is presented (popup menu, bottom sheet or inline strip),
  as long as sending takes one tap.
- Whether `update()` keeps writing the whole match with `set`. If it does,
  `toJson` must include `reaction` so a turn save re-writes the same id. A
  re-written id is already seen, so it doesn't replay.
