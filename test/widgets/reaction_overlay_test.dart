import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dice_zee/models/dice_game.dart';
import 'package:dice_zee/models/game_mode.dart';
import 'package:dice_zee/models/online_match.dart';
import 'package:dice_zee/models/reaction.dart';
import 'package:dice_zee/widgets/reaction_overlay.dart';

void main() {
  OnlineMatch match({Reaction? reaction}) => OnlineMatch(
    id: 'm',
    players: const ['a', 'b'],
    names: const ['Ada', 'Bob'],
    mode: GameMode.standard,
    status: OnlineMatchStatus.active,
    state: DiceGame(playerCount: 2, mode: GameMode.standard).toJson(),
    createdAt: DateTime.fromMillisecondsSinceEpoch(1000),
    reaction: reaction,
  );

  const r1 = Reaction(emoji: '😂', from: 'a', id: 'r1');
  const r2 = Reaction(emoji: '🔥', from: 'a', id: 'r2');
  final theirs = find.byKey(const ValueKey('reaction_popup_theirs'));
  final mine = find.byKey(const ValueKey('reaction_popup_mine'));

  Future<void> show(WidgetTester tester, OnlineMatch m) => tester.pumpWidget(
    MaterialApp(
      home: ReactionOverlay(match: m, uid: 'b', child: const SizedBox()),
    ),
  );

  testWidgets("an opponent's new reaction pops up with their name", (
    tester,
  ) async {
    await show(tester, match());
    await show(tester, match(reaction: r1));
    await tester.pump(const Duration(milliseconds: 100));

    expect(theirs, findsOneWidget);
    expect(find.text('😂'), findsOneWidget);
    expect(find.text('Ada'), findsOneWidget);
    expect(mine, findsNothing);
    await tester.pump(ReactionOverlay.showFor);
  });

  testWidgets('my own reaction shows the small confirmation', (tester) async {
    await show(tester, match());
    await show(
      tester,
      match(
        reaction: const Reaction(emoji: '👍', from: 'b', id: 'x'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(mine, findsOneWidget);
    expect(theirs, findsNothing);
    await tester.pump(ReactionOverlay.showFor);
  });

  testWidgets("the opponent's emoji is the same size as the sender's", (
    tester,
  ) async {
    double sizeOf(String emoji) =>
        tester.widget<Text>(find.text(emoji)).style!.fontSize!;

    await show(tester, match());
    await show(tester, match(reaction: r1));
    await tester.pump(const Duration(milliseconds: 100));
    final theirSize = sizeOf('😂');
    await tester.pump(ReactionOverlay.showFor);

    await show(
      tester,
      match(
        reaction: const Reaction(emoji: '👍', from: 'b', id: 'x'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(theirSize, sizeOf('👍'));
    await tester.pump(ReactionOverlay.showFor);
  });

  testWidgets('it is gone after 2 s', (tester) async {
    await show(tester, match());
    await show(tester, match(reaction: r1));
    await tester.pump(const Duration(milliseconds: 1900));
    expect(find.text('😂'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('😂'), findsNothing);
  });

  testWidgets('a reaction already there at open is not shown', (tester) async {
    await show(tester, match(reaction: r1));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('😂'), findsNothing);
  });

  testWidgets('the same id delivered again does not replay', (tester) async {
    await show(tester, match());
    await show(tester, match(reaction: r1));
    await tester.pump(const Duration(milliseconds: 2100));
    expect(find.text('😂'), findsNothing);

    await show(tester, match(reaction: r1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('😂'), findsNothing);
  });

  testWidgets('a second reaction replaces the first and restarts the timer', (
    tester,
  ) async {
    await show(tester, match());
    await show(tester, match(reaction: r1));
    await tester.pump(const Duration(milliseconds: 1500));

    await show(tester, match(reaction: r2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('😂'), findsNothing);
    expect(find.text('🔥'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.text('🔥'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('🔥'), findsNothing);
  });

  testWidgets('an older reaction written back by a stale save does not '
      'replay', (tester) async {
    await show(tester, match());
    await show(tester, match(reaction: r1));
    await tester.pump(const Duration(milliseconds: 2100));
    await show(tester, match(reaction: r2));
    await tester.pump(const Duration(milliseconds: 2100));
    expect(find.text('🔥'), findsNothing);

    // The opponent saved a turn from a match that still carried r1.
    await show(tester, match(reaction: r1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('😂'), findsNothing);
  });

  testWidgets('disposing mid-pop-up is clean', (tester) async {
    await show(tester, match());
    await show(tester, match(reaction: r1));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(ReactionOverlay.showFor);
  });
}
