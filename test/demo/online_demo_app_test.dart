import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dice_zee/demo/in_memory_online_match_store.dart';
import 'package:dice_zee/demo/online_demo_app.dart';
import 'package:dice_zee/models/friend_profile.dart';
import 'package:dice_zee/models/game_mode.dart';
import 'package:dice_zee/services/online_match_service.dart';

void main() {
  late OnlineMatchService service;
  late String matchId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    service = OnlineMatchService(InMemoryOnlineMatchStore());
    final m = await service.challenge(
      const FriendProfile(uid: 'a', name: 'Ada', code: 'AAAAAA'),
      const FriendProfile(uid: 'b', name: 'Bob', code: 'BBBBBB'),
      GameMode.standard,
    );
    matchId = (await service.accept(m, 'b')).id;
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(OnlineDemoApp(service: service, matchId: matchId));
    await tester.pumpAndSettle();
  }

  final paneA = find.byKey(const ValueKey('pane_a'));
  final paneB = find.byKey(const ValueKey('pane_b'));
  Finder inPane(Finder pane, Finder f) =>
      find.descendant(of: pane, matching: f);

  testWidgets('both phones are shown', (tester) async {
    await pump(tester);

    expect(find.text("Ada's phone"), findsOneWidget);
    expect(find.text("Bob's phone"), findsOneWidget);
    expect(inPane(paneA, find.text('Your turn')), findsOneWidget);
    expect(inPane(paneB, find.text("Ada's turn")), findsOneWidget);
  });

  testWidgets("a reaction sent on Ada's phone pops up on Bob's", (
    tester,
  ) async {
    await pump(tester);

    await tester.tap(
      inPane(paneA, find.byKey(const ValueKey('reaction_button'))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reaction_😂')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      inPane(paneB, find.byKey(const ValueKey('reaction_popup_theirs'))),
      findsOneWidget,
    );
    expect(
      inPane(paneA, find.byKey(const ValueKey('reaction_popup_mine'))),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 3));
  });
}
