import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dice_zee/demo/in_memory_online_match_store.dart';
import 'package:dice_zee/models/friend_profile.dart';
import 'package:dice_zee/models/game_mode.dart';
import 'package:dice_zee/models/online_match.dart';
import 'package:dice_zee/models/reaction.dart';
import 'package:dice_zee/services/online_match_service.dart';
import 'package:dice_zee/widgets/reaction_button.dart';

const ada = FriendProfile(uid: 'a', name: 'Ada', code: 'AAAAAA');
const bob = FriendProfile(uid: 'b', name: 'Bob', code: 'BBBBBB');

class _FailingStore extends InMemoryOnlineMatchStore {
  @override
  Future<void> setReaction(String id, Reaction reaction) async =>
      throw StateError('offline');
}

void main() {
  late InMemoryOnlineMatchStore store;
  late OnlineMatch match;

  Future<void> pump(WidgetTester tester, InMemoryOnlineMatchStore s) async {
    store = s;
    final service = OnlineMatchService(store);
    final m = await service.challenge(ada, bob, GameMode.standard);
    match = await service.accept(m, 'b');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            actions: [ReactionButton(match: match, uid: 'a', service: service)],
          ),
        ),
      ),
    );
  }

  final button = find.byKey(const ValueKey('reaction_button'));
  IconButton iconButton(WidgetTester tester) =>
      tester.widget<IconButton>(button);

  Future<void> send(WidgetTester tester, String emoji) async {
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('reaction_$emoji')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('tapping an emoji sends it', (tester) async {
    await pump(tester, InMemoryOnlineMatchStore());
    await send(tester, '🔥');

    final sent = (await store.get(match.id))!.reaction!;
    expect(sent.emoji, '🔥');
    expect(sent.from, 'a');
    await tester.pump(ReactionButton.cooldown);
  });

  testWidgets('the picker offers exactly the 8 emojis', (tester) async {
    await pump(tester, InMemoryOnlineMatchStore());
    await tester.tap(button);
    await tester.pumpAndSettle();

    for (final e in Reaction.emojis) {
      expect(find.byKey(ValueKey('reaction_$e')), findsOneWidget);
    }
  });

  testWidgets('the picker fits on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(tester, InMemoryOnlineMatchStore());
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    for (final e in Reaction.emojis) {
      expect(find.byKey(ValueKey('reaction_$e')).hitTestable(), findsOneWidget);
    }
  });

  testWidgets('each emoji keeps a 48 px slot, even with large text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, InMemoryOnlineMatchStore());
    await tester.tap(button);
    await tester.pumpAndSettle();

    for (final e in Reaction.emojis) {
      expect(tester.getSize(find.byKey(ValueKey('reaction_$e'))).width, 48);
    }
  });

  testWidgets('the button cools down for 2 s after a send', (tester) async {
    await pump(tester, InMemoryOnlineMatchStore());
    expect(iconButton(tester).onPressed, isNotNull);

    await send(tester, '👍');
    expect(iconButton(tester).onPressed, isNull);

    await tester.pump(const Duration(milliseconds: 1500));
    expect(iconButton(tester).onPressed, isNull);

    await tester.pump(const Duration(milliseconds: 300));
    expect(iconButton(tester).onPressed, isNotNull);
  });

  testWidgets('a failed send shows a message and still cools down', (
    tester,
  ) async {
    await pump(tester, _FailingStore());
    await send(tester, '😂');

    expect(find.text("Couldn't send that. Try again."), findsOneWidget);
    expect(iconButton(tester).onPressed, isNull);
    await tester.pump(ReactionButton.cooldown);
  });
}
