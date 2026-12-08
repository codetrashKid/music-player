import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'player_service.dart';
import 'playlist_dialogs.dart';
import 'playlists.dart';
import 'song_artwork.dart';
import 'theme.dart';

/// Satu baris lagu. Mengetuknya memutar [queue] mulai dari [index].
class SongTile extends StatelessWidget {
  const SongTile({
    super.key,
    required this.queue,
    required this.index,
    this.playlist,
    this.trailing,
  });

  final List<SongModel> queue;
  final int index;

  /// Terisi jika baris ini ditampilkan di dalam sebuah playlist.
  final Playlist? playlist;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final svc = PlayerService.instance;
    final song = queue[index];
    return StreamBuilder<SequenceState?>(
      stream: svc.player.sequenceStateStream,
      builder: (context, _) {
        final playing = svc.currentSong?.id == song.id;
        return ListTile(
          contentPadding: const EdgeInsets.only(left: 16, right: 4),
          leading: SongArtwork(song: song, size: 48, radius: 4),
          title: Text(song.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: playing ? accent : Colors.white)),
          subtitle: Text(song.artist ?? 'Artis tidak diketahui',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'Opsi lagu',
              icon: const Icon(Icons.more_vert, color: muted),
              onPressed: () => showSongMenu(context, song, playlist: playlist),
            ),
            if (trailing != null) trailing!,
          ]),
          onTap: () => svc.playFrom(queue, index),
        );
      },
    );
  }
}
