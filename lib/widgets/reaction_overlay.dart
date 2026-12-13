import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/online_match.dart';
import '../models/reaction.dart';

/// Shows each new [OnlineMatch.reaction] over [child] once, for [showFor]:
/// centred with the sender's name when it came from the opponent, at the top
/// when it is [uid]'s own; both at the same size. The reaction already on the
/// match when this widget first builds is treated as seen, so nothing old
/// replays.
class ReactionOverlay extends StatefulWidget {
  const ReactionOverlay({
    super.key,
    required this.match,
    required this.uid,
    required this.child,
  });

  static const Duration showFor = Duration(milliseconds: 2000);

  final OnlineMatch match;
  final String uid;
  final Widget child;

  @override
  State<ReactionOverlay> createState() => _ReactionOverlayState();
}

class _ReactionOverlayState extends State<ReactionOverlay> {
  /// Every id shown (or present at open). A turn saved from a stale copy of
  /// the match can write an older reaction back; it must not show again.
  final Set<String> _seen = {};
  Reaction? _showing;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    if (widget.match.reaction case final r?) _seen.add(r.id);
  }

  // State changes here need no setState: a build always follows.
  @override
  void didUpdateWidget(covariant ReactionOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reaction = widget.match.reaction;
    if (reaction == null || !_seen.add(reaction.id)) return;
    _showing = reaction;
    _hide?.cancel();
    _hide = Timer(ReactionOverlay.showFor, () {
      if (mounted) setState(() => _showing = null);
    });
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_showing case final reaction?)
          IgnorePointer(
            child: _Popup(
              key: ValueKey(reaction.id),
              reaction: reaction,
              mine: reaction.from == widget.uid,
              name: _nameOf(reaction.from),
            ),
          ),
      ],
    );
  }

  String _nameOf(String uid) {
    final seat = widget.match.seatOf(uid);
    return seat == null ? '' : widget.match.names[seat];
  }
}

/// One size for every reaction, sent or received.
const double _emojiSize = 40;

class _Popup extends StatelessWidget {
  const _Popup({
    super.key,
    required this.reaction,
    required this.mine,
    required this.name,
  });

  final Reaction reaction;
  final bool mine;
  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: ReactionOverlay.showFor,
      builder: (context, t, child) {
        // Pop in over the first quarter, hold, fade over the last 30%.
        final pop = Curves.elasticOut.transform(math.min(1, t / 0.25));
        final fade = t < 0.7 ? 1.0 : 1 - (t - 0.7) / 0.3;
        return Opacity(
          opacity: fade.clamp(0.0, 1.0),
          child: Transform.scale(scale: 0.4 + 0.6 * pop, child: child),
        );
      },
      child: mine
          ? Align(
              key: const ValueKey('reaction_popup_mine'),
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(
                  label: 'You reacted ${reaction.emoji}',
                  liveRegion: true,
                  child: ExcludeSemantics(
                    child: Text(
                      reaction.emoji,
                      style: const TextStyle(fontSize: _emojiSize),
                    ),
                  ),
                ),
              ),
            )
          : Center(
              key: const ValueKey('reaction_popup_theirs'),
              child: Semantics(
                label: '$name reacted ${reaction.emoji}',
                liveRegion: true,
                child: ExcludeSemantics(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        reaction.emoji,
                        style: const TextStyle(fontSize: _emojiSize),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.inverseSurface,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          name,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onInverseSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
