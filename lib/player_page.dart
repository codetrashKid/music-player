import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'player_service.dart';

class PlayerPage extends StatelessWidget {
  const PlayerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final svc = PlayerService.instance;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.keyboard_arrow_down),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Sedang diputar'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Timer tidur',
            icon: const Icon(Icons.bedtime_outlined),
            onPressed: () => _sleepSheet(context),
          ),
        ],
      ),
      body: StreamBuilder<SequenceState?>(
        stream: svc.player.sequenceStateStream,
        builder: (context, _) {
          final song = svc.currentSong;
          if (song == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(children: [
              const Spacer(),
              AspectRatio(
                aspectRatio: 1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: QueryArtworkWidget(
                    id: song.id,
                    type: ArtworkType.AUDIO,
                    size: 800,
                    quality: 100,
                    artworkFit: BoxFit.cover,
                    artworkBorder: BorderRadius.zero,
                    nullArtworkWidget: Container(
                      color: scheme.secondaryContainer,
                      child: Icon(Icons.music_note,
                          size: 96, color: scheme.onSecondaryContainer),
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(song.artist ?? 'Artis tidak diketahui',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium),
              ),
              const SizedBox(height: 12),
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
                      onChanged: (v) => svc.player
                          .seek(Duration(milliseconds: v.round())),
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
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  StreamBuilder<bool>(
                    stream: svc.player.shuffleModeEnabledStream,
                    builder: (_, s) => IconButton(
                      icon: Icon(Icons.shuffle,
                          color: (s.data ?? false) ? scheme.primary : null),
                      onPressed: () async {
                        final on = !(s.data ?? false);
                        if (on) await svc.player.shuffle();
                        await svc.player.setShuffleModeEnabled(on);
                      },
                    ),
                  ),
                  IconButton(
                    iconSize: 40,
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
                        icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                        onPressed: svc.togglePlay,
                      );
                    },
                  ),
                  IconButton(
                    iconSize: 40,
                    icon: const Icon(Icons.skip_next),
                    onPressed: svc.player.seekToNext,
                  ),
                  StreamBuilder<LoopMode>(
                    stream: svc.player.loopModeStream,
                    builder: (_, s) {
                      final m = s.data ?? LoopMode.off;
                      return IconButton(
                        icon: Icon(
                          m == LoopMode.one ? Icons.repeat_one : Icons.repeat,
                          color: m != LoopMode.off ? scheme.primary : null,
                        ),
                        onPressed: () => svc.player.setLoopMode(
                            LoopMode.values[(m.index + 1) % 3]),
                      );
                    },
                  ),
                ],
              ),
              ValueListenableBuilder<Duration?>(
                valueListenable: svc.sleepRemaining,
                builder: (_, d, __) => d == null
                    ? const SizedBox(height: 24)
                    : Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('Berhenti dalam ${fmt(d)}'),
                      ),
              ),
              const SizedBox(height: 16),
            ]),
          );
        },
      ),
    );
  }

  void _sleepSheet(BuildContext context) {
    final svc = PlayerService.instance;
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final m in [15, 30, 45, 60])
            ListTile(
              title: Text('$m menit'),
              onTap: () {
                svc.setSleepTimer(Duration(minutes: m));
                Navigator.pop(context);
              },
            ),
          ListTile(
            title: const Text('Matikan timer'),
            onTap: () {
              svc.setSleepTimer(null);
              Navigator.pop(context);
            },
          ),
        ]),
      ),
    );
  }
}
