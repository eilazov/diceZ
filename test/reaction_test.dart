import 'package:flutter_test/flutter_test.dart';

import 'package:dice_zee/models/dice_game.dart';
import 'package:dice_zee/models/game_mode.dart';
import 'package:dice_zee/models/online_match.dart';
import 'package:dice_zee/models/reaction.dart';

void main() {
  const fire = Reaction(emoji: '🔥', from: 'b', id: 'q');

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

  test('emojis is the fixed set of 8', () {
    expect(Reaction.emojis, ['👍', '😂', '😮', '😢', '😡', '🎉', '🔥', '😏']);
  });

  test('round-trips through JSON', () {
    const r = Reaction(emoji: '🎉', from: 'a', id: 'x1');
    expect(Reaction.tryParse(r.toJson()), r);
  });

  test('tryParse rejects bad input', () {
    expect(Reaction.tryParse(null), isNull);
    expect(Reaction.tryParse('🎉'), isNull);
    expect(Reaction.tryParse({'emoji': '🎉', 'from': 'a'}), isNull);
    expect(Reaction.tryParse({'emoji': 3, 'from': 'a', 'id': 'x'}), isNull);
  });

  test('OnlineMatch keeps its reaction through JSON', () {
    final m = match(reaction: fire);
    expect(OnlineMatch.fromJson('m', m.toJson()).reaction, fire);
  });

  test('OnlineMatch without a reaction field loads with null', () {
    final json = match().toJson();
    expect(json.containsKey('reaction'), isFalse);
    expect(OnlineMatch.fromJson('m', json).reaction, isNull);
  });

  test('a malformed reaction field does not break the match', () {
    final loaded = OnlineMatch.fromJson('m', {
      ...match().toJson(),
      'reaction': 'oops',
    });
    expect(loaded.reaction, isNull);
    expect(loaded.names, ['Ada', 'Bob']);
    expect(loaded.status, OnlineMatchStatus.active);
  });

  test('copyWith keeps the reaction unless replaced', () {
    final m = match(reaction: fire);
    expect(m.copyWith(status: OnlineMatchStatus.finished).reaction, fire);
    const party = Reaction(emoji: '🎉', from: 'a', id: 'z');
    expect(m.copyWith(reaction: party).reaction, party);
  });
}
