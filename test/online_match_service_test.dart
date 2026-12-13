import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:dice_zee/models/friend_profile.dart';
import 'package:dice_zee/models/game_mode.dart';
import 'package:dice_zee/models/online_match.dart';
import 'package:dice_zee/models/score_card.dart';
import 'package:dice_zee/services/online_match_service.dart';

import 'package:dice_zee/demo/in_memory_online_match_store.dart';

const ada = FriendProfile(uid: 'a', name: 'Ada', code: 'AAAAAA');
const bob = FriendProfile(uid: 'b', name: 'Bob', code: 'BBBBBB');

void main() {
  late InMemoryOnlineMatchStore store;
  late OnlineMatchService service;

  setUp(() {
    store = InMemoryOnlineMatchStore();
    service = OnlineMatchService(store);
  });

  Future<OnlineMatch> active() async {
    final pending = await service.challenge(ada, bob, GameMode.standard);
    return service.accept(pending, 'b');
  }

  test('challenge creates a pending match with a fresh game', () async {
    final m = await service.challenge(ada, bob, GameMode.standard);
    expect(m.status, OnlineMatchStatus.pending);
    expect(m.players, ['a', 'b']);
    expect(m.names, ['Ada', 'Bob']);
    expect(m.mode, GameMode.standard);
    expect(m.game().round, 1);
    expect((await store.get(m.id))?.status, OnlineMatchStatus.pending);
  });

  test('only the invitee can accept', () async {
    final m = await service.challenge(ada, bob, GameMode.extended);
    expect(() => service.accept(m, 'a'), throwsStateError);
    final accepted = await service.accept(m, 'b');
    expect(accepted.status, OnlineMatchStatus.active);
  });

  test('decline or withdraw deletes a pending match', () async {
    final m = await service.challenge(ada, bob, GameMode.extended);
    await service.decline(m, 'b');
    expect(await store.get(m.id), isNull);
  });

  test('strangers cannot decline', () async {
    final m = await service.challenge(ada, bob, GameMode.extended);
    expect(() => service.decline(m, 'z'), throwsStateError);
  });

  test('seat and turn lookups', () async {
    final m = await active();
    expect(m.seatOf('a'), 0);
    expect(m.seatOf('b'), 1);
    expect(m.seatOf('z'), isNull);
    expect(m.isMyTurn('a'), isTrue);
    expect(m.isMyTurn('b'), isFalse);
  });

  test('the active player saves their turn', () async {
    final m = await active();
    final game = m.game(random: Random(1))..roll();
    await service.saveTurn(m, 'a', game);
    final stored = (await store.get(m.id))!;
    expect(stored.game().rollsRemaining, 2);
    expect(stored.game().hasRolledThisRound, isTrue);
  });

  test('the other player cannot save on your turn', () async {
    final m = await active();
    final game = m.game(random: Random(1))..roll();
    expect(() => service.saveTurn(m, 'b', game), throwsStateError);
  });

  test('finishing the last turn marks the match finished', () async {
    var m = await active();
    final game = m.game(random: Random(1));
    final cats = GameMode.standard.categories;
    for (var i = 0; i < cats.length * 2; i++) {
      game.roll();
      final mover = game.currentPlayer == 0 ? 'a' : 'b';
      game.commitScore(cats[i ~/ 2]);
      m = await service.saveTurn(m, mover, game);
    }
    expect(m.status, OnlineMatchStatus.finished);
    expect(m.finishedAt, isNotNull);

    final result = service.resultOf(m, myUid: 'a', myProfileId: 'pa');
    expect(result.playerCount, 2);
    expect(result.mode, GameMode.standard);
    expect(result.players[0].name, 'Ada');
    expect(result.players[0].profileId, 'pa');
    expect(result.players[1].profileId, isNull);
    expect(result.playedAt, m.finishedAt);
    expect(result.players[0].categoryScores[ScoreCategory.chance], isNotNull);
  });

  test('JSON round-trips', () async {
    final m = await active();
    final copy = OnlineMatch.fromJson(m.id, m.toJson());
    expect(copy.players, m.players);
    expect(copy.status, m.status);
    expect(copy.mode, m.mode);
    expect(copy.state, m.state);
  });

  group('rematch', () {
    Future<OnlineMatch> finished() async {
      final m = await active();
      final done = m.copyWith(
        status: OnlineMatchStatus.finished,
        finishedAt: DateTime.now(),
      );
      await store.update(done);
      return done;
    }

    test('a vote is recorded once per player', () async {
      final m = await finished();

      await service.voteRematch(m, 'a');
      await service.voteRematch(m, 'a');

      expect((await store.get(m.id))!.rematch, ['a']);
    });

    test('only players of a finished match can vote', () async {
      final live = await active();
      expect(() => service.voteRematch(live, 'a'), throwsStateError);
      final m = await finished();
      expect(() => service.voteRematch(m, 'z'), throwsStateError);
    });

    test('nothing starts until both have voted', () async {
      final m = await finished();
      await service.voteRematch(m, 'a');

      final id = await service.startRematchIfReady(
        (await store.get(m.id))!,
        'b',
      );

      expect(id, isNull);
    });

    test('once both voted, the new seat 0 starts an active match with the '
        'seats swapped', () async {
      final m = await finished();
      await service.voteRematch(m, 'a');
      await service.voteRematch(m, 'b');
      final ready = (await store.get(m.id))!;

      expect(await service.startRematchIfReady(ready, 'a'), isNull);
      final newId = await service.startRematchIfReady(ready, 'b');

      final next = (await store.get(newId!))!;
      expect(next.status, OnlineMatchStatus.active);
      expect(next.players, ['b', 'a']);
      expect(next.names, ['Bob', 'Ada']);
      expect(next.mode, m.mode);
      expect(next.game().round, 1);
      expect((await store.get(m.id))!.rematchMatchId, newId);
    });

    test('a started rematch is not started twice', () async {
      final m = await finished();
      await service.voteRematch(m, 'a');
      await service.voteRematch(m, 'b');
      final ready = (await store.get(m.id))!;
      await service.startRematchIfReady(ready, 'b');

      final again = await service.startRematchIfReady(
        (await store.get(m.id))!,
        'b',
      );

      expect(again, isNull);
      expect(store.matches.length, 2);
    });
  });

  group('sendReaction', () {
    test('stores the reaction on the match', () async {
      final m = await active();
      final sent = await service.sendReaction(m, 'a', '🎉');
      final stored = (await store.get(m.id))!.reaction!;
      expect(stored.emoji, '🎉');
      expect(stored.from, 'a');
      expect(stored.id, sent.id);
    });

    test('does not touch the game state', () async {
      final m = await active();
      final before = (await store.get(m.id))!.state;
      await service.sendReaction(m, 'b', '😂');
      expect((await store.get(m.id))!.state, before);
    });

    test('each send gets a fresh id', () async {
      final m = await active();
      final first = await service.sendReaction(m, 'a', '🎉');
      final second = await service.sendReaction(m, 'a', '🎉');
      expect(second.id, isNot(first.id));
    });

    test('rejects an emoji outside the set', () async {
      final m = await active();
      expect(() => service.sendReaction(m, 'a', '💩'), throwsArgumentError);
    });

    test('rejects a non-player', () async {
      final m = await active();
      expect(() => service.sendReaction(m, 'z', '🎉'), throwsStateError);
    });

    test('rejects a pending match', () async {
      final m = await service.challenge(ada, bob, GameMode.standard);
      expect(() => service.sendReaction(m, 'a', '🎉'), throwsStateError);
    });

    test(
      'saving a turn from a stale match keeps the newest reaction',
      () async {
        final m = await active();
        await service.sendReaction(m, 'b', '👍');
        final stale = (await store.get(m.id))!; // still carries 👍
        final newest = await service.sendReaction(stale, 'b', '🔥');

        await service.saveTurn(stale, 'a', stale.game()..roll());

        final saved = (await store.get(m.id))!;
        expect(saved.reaction, newest);
        expect(saved.game().rollsRemaining, 2);
      },
    );

    test('works on a finished match', () async {
      final finished = (await active()).copyWith(
        status: OnlineMatchStatus.finished,
      );
      await store.update(finished);
      await service.sendReaction(finished, 'b', '👍');
      expect((await store.get(finished.id))!.reaction?.emoji, '👍');
    });
  });
}
