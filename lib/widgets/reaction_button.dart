import 'dart:async';

import 'package:flutter/material.dart';

import '../haptics.dart';
import '../models/online_match.dart';
import '../models/reaction.dart';
import '../services/online_match_service.dart';

/// App-bar button that opens a row of [Reaction.emojis]; one tap sends that
/// emoji to the opponent. After a send the button rests for [cooldown] so
/// nobody can flood the other screen.
class ReactionButton extends StatefulWidget {
  const ReactionButton({
    super.key,
    required this.match,
    required this.uid,
    required this.service,
  });

  static const Duration cooldown = Duration(seconds: 2);

  final OnlineMatch match;
  final String uid;
  final OnlineMatchService service;

  @override
  State<ReactionButton> createState() => _ReactionButtonState();
}

class _ReactionButtonState extends State<ReactionButton> {
  final _menu = MenuController();
  Timer? _cooldown;

  @override
  void dispose() {
    _cooldown?.cancel();
    super.dispose();
  }

  Future<void> _send(String emoji) async {
    _menu.close();
    AppHaptics.hold();
    setState(() {
      _cooldown = Timer(ReactionButton.cooldown, () {
        if (mounted) setState(() => _cooldown = null);
      });
    });
    try {
      await widget.service.sendReaction(widget.match, widget.uid, emoji);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't send that. Try again.")),
        );
      }
    }
  }

  /// Width of one emoji button, and the room the menu needs around a row.
  static const double _slot = 48;
  static const double _margin = 40;

  Widget _emoji(String emoji) => IconButton(
    key: ValueKey('reaction_$emoji'),
    tooltip: 'Send $emoji',
    onPressed: () => _send(emoji),
    // Emoji glyph widths vary by font and text scale; fitting them into a
    // fixed box keeps every button at the 48 px slot the layout counts on.
    icon: SizedBox.square(
      dimension: 28,
      child: FittedBox(
        child: Text(emoji, style: const TextStyle(fontSize: 26)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // One row of 8 where it fits; two rows of 4 on a narrow phone.
    final emojis = Reaction.emojis;
    final perRow =
        MediaQuery.sizeOf(context).width >= emojis.length * _slot + _margin
        ? emojis.length
        : (emojis.length / 2).ceil();
    return MenuAnchor(
      controller: _menu,
      menuChildren: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < emojis.length; i += perRow)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final e in emojis.skip(i).take(perRow)) _emoji(e),
                ],
              ),
          ],
        ),
      ],
      builder: (context, controller, _) => IconButton(
        key: const ValueKey('reaction_button'),
        tooltip: 'Send a reaction',
        icon: const Icon(Icons.emoji_emotions_outlined),
        onPressed: _cooldown != null
            ? null
            : () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}
