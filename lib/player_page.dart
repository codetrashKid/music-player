import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'chord_page.dart';
import 'lyrics_page.dart';
import 'player_service.dart';
import 'playlist_dialogs.dart';
import 'playlists.dart';
import 'song_artwork.dart';
import 'theme.dart';

class PlayerPage extends StatelessWidget {
  const PlayerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final svc = PlayerService.instance;
    return StreamBuilder<SequenceState?>(
      stream: svc.player.sequenceStateStream,
      builder: (context, _) {
        final song = svc.currentSong;
        if (song == null) return const Scaffold();
        return SongColorBuilder(
          song: song,
          builder: (context, color) => AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [color, background],
              ),
            ),
            child: _content(context, song),
          ),
        );
      },
    );
  }

  Widget _content(BuildContext context, SongModel song) {
    final svc = PlayerService.instance;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.keyboard_arrow_down),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Sedang diputar', style: TextStyle(fontSize: 14)),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Opsi lagu',
            icon: const Icon(Icons.more_vert),
            onPressed: () => showSongMenu(context, song),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(children: [
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: LayoutBuilder(
                    builder: (_, box) => SongArtwork(
                      song: song,
                      size: box.maxWidth,
                      radius: 8,
                      iconSize: 96,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.bold)),
                      Text(song.artist ?? 'Artis tidak diketahui',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: muted)),
                    ]),
              ),
              ListenableBuilder(
                listenable: PlaylistStore.instance,
                builder: (_, __) {
                  final liked = PlaylistStore.instance.isLiked(song.data);
                  return IconButton(
                    tooltip: liked ? 'Batal suka' : 'Sukai',
                    icon: Icon(liked ? Icons.favorite : Icons.favorite_border,
                        color: liked ? accent : Colors.white),
                    onPressed: () =>
                        PlaylistStore.instance.toggleLike(song.data),
                  );
                },
              ),
            ]),
            const SizedBox(height: 8),
            StreamBuilder<PositionData>(
              stream: svc.positionData,
              builder: (_, snap) {
                final d = snap.data ??
                    PositionData(Duration.zero, Duration.zero, Duration.zero);
                final max = d.duration.inMilliseconds.toDouble();
                final val = d.position.inMilliseconds
                    .toDouble()
                    .clamp(0.0, max > 0 ? max : 1.0);
                return Column(children: [
                  Slider(
                    value: val,
                    max: max > 0 ? max : 1.0,
                    onChanged: (v) =>
                        svc.player.seek(Duration(milliseconds: v.round())),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [Text(fmt(d.position)), Text(fmt(d.duration))],
                    ),
                  ),
                ]);
              },
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                StreamBuilder<bool>(
                  stream: svc.player.shuffleModeEnabledStream,
                  builder: (_, s) => IconButton(
                    tooltip: 'Acak',
                    icon: Icon(Icons.shuffle,
                        color: (s.data ?? false) ? accent : Colors.white),
                    onPressed: () async {
                      final on = !(s.data ?? false);
                      if (on) await svc.player.shuffle();
                      await svc.player.setShuffleModeEnabled(on);
                    },
                  ),
                ),
                IconButton(
                  iconSize: 40,
                  color: Colors.white,
                  icon: const Icon(Icons.skip_previous),
                  onPressed: svc.player.seekToPrevious,
                ),
                StreamBuilder<PlayerState>(
                  stream: svc.player.playerStateStream,
                  builder: (_, s) {
                    final playing = (s.data?.playing ?? false) &&
                        s.data?.processingState != ProcessingState.completed;
                    return IconButton.filled(
                      iconSize: 44,
                      style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black),
                      icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                      onPressed: svc.togglePlay,
                    );
                  },
                ),
                IconButton(
                  iconSize: 40,
                  color: Colors.white,
                  icon: const Icon(Icons.skip_next),
                  onPressed: svc.player.seekToNext,
                ),
                StreamBuilder<LoopMode>(
                  stream: svc.player.loopModeStream,
                  builder: (_, s) {
                    final m = s.data ?? LoopMode.off;
                    return IconButton(
                      tooltip: 'Ulangi',
                      icon: Icon(
                        m == LoopMode.one ? Icons.repeat_one : Icons.repeat,
                        color: m != LoopMode.off ? accent : Colors.white,
                      ),
                      onPressed: () => svc.player
                          .setLoopMode(LoopMode.values[(m.index + 1) % 3]),
                    );
                  },
                ),
              ],
            ),
            ValueListenableBuilder<Duration?>(
              valueListenable: svc.sleepRemaining,
              builder: (_, d, __) => SizedBox(
                height: 24,
                child: d == null ? null : Text('Berhenti dalam ${fmt(d)}'),
              ),
            ),
            Row(children: [
              IconButton(
                tooltip: 'Timer tidur',
                icon: const Icon(Icons.bedtime_outlined),
                onPressed: () => _sleepSheet(context),
              ),
              const Spacer(),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                icon: const Icon(Icons.piano),
                label: const Text('Chord'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ChordPage()),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                icon: const Icon(Icons.lyrics_outlined),
                label: const Text('Lirik'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const LyricsPage()),
                ),
              ),
            ]),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
  }

  void _sleepSheet(BuildContext context) {
    final svc = PlayerService.instance;
    showModalBottomSheet(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final m in [15, 30, 45, 60])
            ListTile(
              title: Text('$m menit'),
              onTap: () {
                svc.setSleepTimer(Duration(minutes: m));
                Navigator.pop(sheet);
              },
            ),
          ListTile(
            title: const Text('Matikan timer'),
            onTap: () {
              svc.setSleepTimer(null);
              Navigator.pop(sheet);
            },
          ),
        ]),
      ),
    );
  }
}
