import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dice_zee/models/game_mode.dart';
import 'package:dice_zee/models/player_profile.dart';
import 'package:dice_zee/models/score_card.dart';
import 'package:dice_zee/services/game_storage.dart';
import 'package:dice_zee/widgets/dice_zee_celebration.dart';
import 'package:dice_zee/widgets/game_screen.dart';
import 'package:dice_zee/widgets/results_screen.dart';

import '../support/constant_random.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget subject({
    int playerCount = 2,
    List<PlayerProfile?>? lineup,
    GameMode mode = GameMode.extended,
  }) => MaterialApp(
    home: GameScreen(
      mode: mode,
      lineup: lineup ?? List<PlayerProfile?>.filled(playerCount, null),
      storage: const GameStorage(),
      random: Random(1),
    ),
  );

  /// A tall viewport so the whole screen fits without scrolling.
  Future<void> pumpTall(
    WidgetTester tester, {
    int playerCount = 2,
    List<PlayerProfile?>? lineup,
    GameMode mode = GameMode.extended,
  }) async {
    await tester.binding.setSurfaceSize(const Size(900, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      subject(playerCount: playerCount, lineup: lineup, mode: mode),
    );
  }

  final rollButton = find.byKey(const ValueKey('roll_button'));
  final handoffReady = find.byKey(const ValueKey('handoff_ready'));

  Future<void> rollAndCommit(
    WidgetTester tester,
    ScoreCategory category,
  ) async {
    await tester.tap(rollButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('commit_${category.name}')));
    await tester.pumpAndSettle();
    if (handoffReady.evaluate().isNotEmpty) {
      await tester.tap(handoffReady);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('opens on player 1, round 1, with 3 rolls', (tester) async {
    await tester.pumpWidget(subject());

    expect(find.text('Player 1'), findsOneWidget);
    expect(find.text('Round 1 / 15'), findsOneWidget);
    expect(find.bySemanticsLabel('3 rolls left'), findsOneWidget);
  });

  testWidgets('no category is committable until the first roll', (
    tester,
  ) async {
    await tester.pumpWidget(subject());

    expect(find.byKey(const ValueKey('commit_chance')), findsNothing);
    expect(find.text('Player 1'), findsOneWidget);
  });

  testWidgets('rolling spends a roll', (tester) async {
    await tester.pumpWidget(subject());

    await tester.tap(rollButton);
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('2 rolls left'), findsOneWidget);
  });

  testWidgets('committing shows a handoff cover, then the next turn', (
    tester,
  ) async {
    await pumpTall(tester);

    await tester.tap(rollButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('commit_chance')));
    await tester.pumpAndSettle();

    // The next player is behind a handoff cover until they tap "Start turn".
    expect(find.byKey(const ValueKey('handoff_seat')), findsOneWidget);
    await tester.tap(handoffReady);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('handoff_seat')), findsNothing);
    expect(find.text('Player 2'), findsOneWidget);
    expect(find.text('Round 1 / 15'), findsOneWidget);
    expect(find.bySemanticsLabel('3 rolls left'), findsOneWidget);
  });

  testWidgets('lays out on a phone-sized screen with 4 players, no overflow', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(subject(playerCount: 4));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('roll_button')), findsOneWidget);
    expect(find.byKey(const ValueKey('total_3')), findsOneWidget);
  });

  testWidgets('every player total is visible in the shared table', (
    tester,
  ) async {
    await pumpTall(tester, playerCount: 3);

    expect(find.byKey(const ValueKey('total_0')), findsOneWidget);
    expect(find.byKey(const ValueKey('total_1')), findsOneWidget);
    expect(find.byKey(const ValueKey('total_2')), findsOneWidget);
  });

  testWidgets("a seated profile's name replaces the seat's default label", (
    tester,
  ) async {
    const levon = PlayerProfile(id: '1', name: 'Levon');
    await tester.pumpWidget(subject(lineup: const [levon, null]));

    expect(find.text('Levon'), findsOneWidget);
    expect(find.text('Player 1'), findsNothing);
  });

  testWidgets(
    'finishing the match saves a result and shows the results screen',
    (tester) async {
      await pumpTall(tester);

      for (final category in ScoreCategory.values) {
        for (var player = 0; player < 2; player++) {
          await rollAndCommit(tester, category);
        }
      }

      expect(find.byType(ResultsScreen), findsOneWidget);
      expect(find.text('Rematch'), findsOneWidget);

      final history = await const GameStorage().loadHistory();
      expect(history, hasLength(1));
      expect(history.single.playerCount, 2);
    },
  );

  testWidgets("finishing the match records each seat's profile id and name", (
    tester,
  ) async {
    const levon = PlayerProfile(id: 'p1', name: 'Levon');
    await pumpTall(tester, lineup: const [levon, null]);

    for (final category in ScoreCategory.values) {
      for (var player = 0; player < 2; player++) {
        await rollAndCommit(tester, category);
      }
    }

    final history = await const GameStorage().loadHistory();
    expect(history.single.players[0].profileId, 'p1');
    expect(history.single.players[0].name, 'Levon');
    expect(history.single.players[1].profileId, isNull);
    expect(history.single.players[1].name, isNull);
  });

  testWidgets('Rematch from the results screen starts a fresh match', (
    tester,
  ) async {
    await pumpTall(tester);

    for (final category in ScoreCategory.values) {
      for (var player = 0; player < 2; player++) {
        await rollAndCommit(tester, category);
      }
    }

    await tester.tap(find.byKey(const ValueKey('rematch_button')));
    await tester.pumpAndSettle();

    expect(find.byType(ResultsScreen), findsNothing);
    expect(find.text('Player 1'), findsOneWidget);
    expect(find.text('Round 1 / 15'), findsOneWidget);
  });

  testWidgets('a standard match has 13 rounds and no pair rows', (
    tester,
  ) async {
    await pumpTall(tester, mode: GameMode.standard);

    expect(find.text('Round 1 / 13'), findsOneWidget);
    expect(find.byKey(const ValueKey('row_onePair')), findsNothing);
    expect(find.byKey(const ValueKey('row_twoPairs')), findsNothing);
    expect(find.byKey(const ValueKey('row_bonus')), findsOneWidget);
  });

  testWidgets('finishing a standard match saves its mode and card', (
    tester,
  ) async {
    await pumpTall(tester, mode: GameMode.standard);

    for (final category in GameMode.standard.categories) {
      for (var player = 0; player < 2; player++) {
        await rollAndCommit(tester, category);
      }
    }

    expect(find.byType(ResultsScreen), findsOneWidget);
    final history = await const GameStorage().loadHistory();
    expect(history, hasLength(1));
    expect(history.single.mode, GameMode.standard);
    final scores = history.single.players.first.categoryScores;
    // Pairs are not on the standard sheet; stored cards read them back as 0.
    expect(scores[ScoreCategory.onePair], 0);
    expect(scores[ScoreCategory.twoPairs], 0);
    expect(
      history.single.players.first.total,
      scores.values.fold(0, (a, b) => a + b) +
          history.single.players.first.upperBonus,
    );
  });

  testWidgets('an extended match still saves as extended', (tester) async {
    await pumpTall(tester);

    for (final category in ScoreCategory.values) {
      for (var player = 0; player < 2; player++) {
        await rollAndCommit(tester, category);
      }
    }

    final history = await const GameStorage().loadHistory();
    expect(history.single.mode, GameMode.extended);
  });

  testWidgets('Roll is locked while the dice are still tumbling', (
    tester,
  ) async {
    await tester.pumpWidget(subject());
    FilledButton roll() => tester.widget<FilledButton>(rollButton);

    await tester.tap(rollButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(roll().onPressed, isNull);
    await tester.tap(rollButton, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('2 rolls left'), findsOneWidget);
    expect(roll().onPressed, isNotNull);
  });

  group('Dice Zee celebration', () {
    Widget rigged(Random random) => MaterialApp(
      home: GameScreen(
        lineup: List<PlayerProfile?>.filled(2, null),
        storage: const GameStorage(),
        random: random,
      ),
    );

    testWidgets('plays when a roll lands five of a kind', (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 2600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(rigged(ConstantRandom(6)));

      await tester.tap(rollButton);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(DiceZeeCelebration), findsOneWidget);

      await tester.pump(
        DiceZeeCelebration.duration + const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DiceZeeCelebration), findsNothing);
    });

    testWidgets('plays again on every further Dice Zee roll', (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 2600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(rigged(ConstantRandom(6)));

      // Roll 2 lands (once roll 1's dice have settled) while roll 1's show
      // is still playing; roll 3 lands after everything has finished.
      await tester.tap(rollButton);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 800));
      await tester.tap(rollButton);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(DiceZeeCelebration), findsOneWidget);

      await tester.pump(
        DiceZeeCelebration.duration + const Duration(seconds: 1),
      );
      expect(find.byType(DiceZeeCelebration), findsNothing);

      await tester.tap(rollButton);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(DiceZeeCelebration), findsOneWidget);
    });

    testWidgets('stays away on an ordinary roll', (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 2600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(rigged(Random(1)));

      await tester.tap(rollButton);
      await tester.pumpAndSettle();
      expect(find.byType(DiceZeeCelebration), findsNothing);
    });
  });
}
