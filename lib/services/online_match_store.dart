import '../models/online_match.dart';
import '../models/reaction.dart';

/// Remote storage for [OnlineMatch]es. Plain interface so the service can be
/// tested without Firebase.
abstract class OnlineMatchStore {
  /// Stores a new match and returns its generated id.
  Future<String> create(OnlineMatch match);

  Future<OnlineMatch?> get(String id);

  /// Emits the match whenever it changes; null once it is deleted.
  Stream<OnlineMatch?> watch(String id);

  /// Every match [uid] is a player in, re-emitted on any change.
  Stream<List<OnlineMatch>> watchFor(String uid);

  Future<void> update(OnlineMatch match);

  /// Adds [uid] to the match's rematch votes. Atomic, so both players voting
  /// at once keep both votes.
  Future<void> addRematchVote(String id, String uid);

  /// Records the match started for a rematch.
  Future<void> setRematchMatch(String id, String newMatchId);

  /// Replaces the match's latest reaction. A field-level write, so it never
  /// touches the game state.
  Future<void> setReaction(String id, Reaction reaction);

  Future<void> delete(String id);
}
