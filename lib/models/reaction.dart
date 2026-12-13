/// One emoji sent to the opponent in an online match. Only the latest one is
/// kept on the match; [id] is unique per send, so a device shows each
/// reaction once however often the match is re-delivered.
class Reaction {
  const Reaction({required this.emoji, required this.from, required this.id});

  /// The emojis a player can send, in picker order.
  static const List<String> emojis = [
    '👍',
    '😂',
    '😮',
    '😢',
    '😡',
    '🎉',
    '🔥',
    '😏',
  ];

  final String emoji;

  /// Uid of the sender.
  final String from;
  final String id;

  Map<String, dynamic> toJson() => {'emoji': emoji, 'from': from, 'id': id};

  /// Null for anything that isn't a well-formed reaction.
  static Reaction? tryParse(Object? json) {
    if (json is! Map) return null;
    final emoji = json['emoji'];
    final from = json['from'];
    final id = json['id'];
    if (emoji is! String || from is! String || id is! String) return null;
    return Reaction(emoji: emoji, from: from, id: id);
  }

  @override
  bool operator ==(Object other) =>
      other is Reaction &&
      other.emoji == emoji &&
      other.from == from &&
      other.id == id;

  @override
  int get hashCode => Object.hash(emoji, from, id);
}
