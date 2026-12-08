import 'package:flutter/material.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'home_shell.dart';
import 'playlists.dart';
import 'splash_page.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.example.musik_player.audio',
    androidNotificationChannelName: appName,
    androidNotificationOngoing: true,
  );
  await PlaylistStore.instance.load();
  runApp(const MusicApp());
}

class MusicApp extends StatelessWidget {
  const MusicApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const SplashPage(next: HomeShell()),
    );
  }
}
