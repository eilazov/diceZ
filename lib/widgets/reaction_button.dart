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

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      controller: _menu,
      menuChildren: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final emoji in Reaction.emojis)
                IconButton(
                  key: ValueKey('reaction_$emoji'),
                  tooltip: 'Send $emoji',
                  onPressed: () => _send(emoji),
                  icon: Text(emoji, style: const TextStyle(fontSize: 26)),
                ),
            ],
          ),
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
