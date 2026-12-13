import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../services/auth_service.dart';
import '../services/online_match_service.dart';
import '../widgets/online_game_screen.dart';

/// Dev-only page: Ada's and Bob's phones side by side, both playing the same
/// online match through [service] (an in-memory store, no Firebase). Run it
/// with `flutter run -t lib/demo/online_demo_main.dart`.
class OnlineDemoApp extends StatelessWidget {
  const OnlineDemoApp({
    super.key,
    required this.service,
    required this.matchId,
  });

  final OnlineMatchService service;
  final String matchId;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dice Zee · online demo',
      debugShowCheckedModeBanner: false,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      home: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final panes = [
                _Phone(
                  key: const ValueKey('pane_a'),
                  label: "Ada's phone",
                  user: const AccountUser(uid: 'a', displayName: 'Ada'),
                  service: service,
                  matchId: matchId,
                ),
                _Phone(
                  key: const ValueKey('pane_b'),
                  label: "Bob's phone",
                  user: const AccountUser(uid: 'b', displayName: 'Bob'),
                  service: service,
                  matchId: matchId,
                ),
              ];
              // Side by side only when each phone gets a phone's width.
              final wide = constraints.maxWidth >= 900;
              return Flex(
                direction: wide ? Axis.horizontal : Axis.vertical,
                children: [
                  Expanded(child: panes[0]),
                  wide
                      ? const VerticalDivider(width: 1)
                      : const Divider(height: 1),
                  Expanded(child: panes[1]),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// One player's screen. Its own [Navigator] and [ScaffoldMessenger] keep the
/// results page and snack bars inside this half.
class _Phone extends StatelessWidget {
  const _Phone({
    super.key,
    required this.label,
    required this.user,
    required this.service,
    required this.matchId,
  });

  final String label;
  final AccountUser user;
  final OnlineMatchService service;
  final String matchId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(label, style: theme.textTheme.titleSmall),
        ),
        Expanded(
          child: ClipRect(
            child: ScaffoldMessenger(
              child: HeroControllerScope.none(
                child: Navigator(
                  onGenerateInitialRoutes: (navigator, _) => [
                    MaterialPageRoute(builder: (_) => _Closed(open: _open)),
                    _open(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Route<void> _open() => MaterialPageRoute(
    builder: (_) =>
        OnlineGameScreen(user: user, matchId: matchId, service: service),
  );
}

/// Shown when the game screen closes (e.g. after the results), so the pane's
/// navigator is never empty.
class _Closed extends StatelessWidget {
  const _Closed({required this.open});

  final Route<void> Function() open;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () => Navigator.of(context).push(open()),
          child: const Text('Open the match again'),
        ),
      ),
    );
  }
}
