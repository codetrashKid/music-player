import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import 'player_page.dart';
import 'player_service.dart';
import 'song_artwork.dart';
import 'theme.dart';

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, this.safeBottom = true});

  /// False jika sudah ada bilah navigasi di bawahnya.
  final bool safeBottom;

  @override
  Widget build(BuildContext context) {
    final svc = PlayerService.instance;
    return StreamBuilder<SequenceState?>(
      stream: svc.player.sequenceStateStream,
      builder: (context, _) {
        final song = svc.currentSong;
        if (song == null) return const SizedBox.shrink();
        return SafeArea(
          top: false,
          bottom: safeBottom,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
            child: Material(
              color: surfaceHigh,
              borderRadius: BorderRadius.circular(8),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    fullscreenDialog: true,
                    builder: (_) => const PlayerPage(),
                  ),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.only(left: 8, right: 4),
                    leading: SongArtwork(song: song, size: 40, radius: 4),
                    title: Text(song.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(song.artist ?? '',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: StreamBuilder<PlayerState>(
                      stream: svc.player.playerStateStream,
                      builder: (_, snap) {
                        final playing = (snap.data?.playing ?? false) &&
                            snap.data?.processingState !=
                                ProcessingState.completed;
                        return IconButton(
                          icon: Icon(playing ? Icons.pause : Icons.play_arrow,
                              color: Colors.white),
                          onPressed: svc.togglePlay,
                        );
                      },
                    ),
                  ),
                  StreamBuilder<PositionData>(
                    stream: svc.positionData,
                    builder: (_, snap) {
                      final d = snap.data;
                      final v = (d == null || d.duration.inMilliseconds == 0)
                          ? 0.0
                          : d.position.inMilliseconds /
                              d.duration.inMilliseconds;
                      return LinearProgressIndicator(
                          value: v.clamp(0.0, 1.0),
                          color: Colors.white,
                          backgroundColor: Colors.white24,
                          minHeight: 2);
                    },
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}
