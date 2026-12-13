import 'package:flutter/material.dart';

import '../models/friend_profile.dart';
import '../models/game_mode.dart';
import '../services/online_match_service.dart';
import 'in_memory_online_match_store.dart';
import 'online_demo_app.dart';

/// Entry point for the two-phone online demo. Not part of the app:
/// `flutter run -d web-server -t lib/demo/online_demo_main.dart`.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final service = OnlineMatchService(InMemoryOnlineMatchStore());
  final invite = await service.challenge(
    const FriendProfile(uid: 'a', name: 'Ada', code: 'AAAAAA'),
    const FriendProfile(uid: 'b', name: 'Bob', code: 'BBBBBB'),
    GameMode.standard,
  );
  final match = await service.accept(invite, 'b');
  runApp(OnlineDemoApp(service: service, matchId: match.id));
}
