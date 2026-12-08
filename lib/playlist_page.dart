import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'library.dart';
import 'mini_player.dart';
import 'player_service.dart';
import 'playlist_dialogs.dart';
import 'playlists.dart';
import 'search_page.dart';
import 'song_artwork.dart';
import 'song_tile.dart';
import 'theme.dart';

void openPlaylist(BuildContext context, Playlist playlist) {
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => PlaylistPage(id: playlist.id)),
  );
}

class PlaylistCover extends StatelessWidget {
  const PlaylistCover({super.key, required this.playlist});

  final Playlist playlist;

  @override
  Widget build(BuildContext context) {
    final liked = playlist.id == PlaylistStore.likedId;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: liked
              ? const [Color(0xFF450AF5), Color(0xFFC4EFD9)]
              : const [Color(0xFF535353), Color(0xFF282828)],
        ),
      ),
      child: Center(
        child: Icon(liked ? Icons.favorite : Icons.queue_music,
            color: Colors.white),
      ),
    );
  }
}

class PlaylistPage extends StatelessWidget {
  const PlaylistPage({super.key, required this.id});

  final String id;

  Future<void> _rename(BuildContext context, Playlist p) async {
    final name = await askPlaylistName(context, initial: p.name);
    if (name != null) await PlaylistStore.instance.rename(p, name);
  }

  Future<void> _delete(BuildContext context, Playlist p) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Hapus "${p.name}"?'),
        content: const Text('File lagunya tidak ikut terhapus.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Hapus')),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    Navigator.pop(context);
    await PlaylistStore.instance.delete(p);
  }

  @override
  Widget build(BuildContext context) {
    final store = PlaylistStore.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([store, Library.instance]),
      builder: (context, _) {
        final playlist = store.byId(id);
        if (playlist == null) return const Scaffold(); // Baru saja dihapus.
        final songs = Library.instance.resolve(playlist.paths);
        final custom = id != PlaylistStore.likedId;

        return Scaffold(
          appBar: AppBar(
            actions: [
              if (custom)
                PopupMenuButton<String>(
                  onSelected: (v) => v == 'rename'
                      ? _rename(context, playlist)
                      : _delete(context, playlist),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'rename', child: Text('Ganti nama')),
                    PopupMenuItem(
                        value: 'delete', child: Text('Hapus playlist')),
                  ],
                ),
            ],
          ),
          bottomNavigationBar: const MiniPlayer(),
          body: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            header: _header(context, playlist, songs),
            itemCount: songs.length,
            onReorderItem: (from, to) =>
                store.move(playlist, songs[from].data, songs[to].data),
            itemBuilder: (_, i) => SongTile(
              key: ValueKey(songs[i].data),
              queue: songs,
              index: i,
              playlist: playlist,
              trailing: custom
                  ? ReorderableDragStartListener(
                      index: i,
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.drag_handle, color: muted),
                      ),
                    )
                  : null,
            ),
          ),
        );
      },
    );
  }

  Widget _header(
      BuildContext context, Playlist playlist, List<SongModel> songs) {
    final svc = PlayerService.instance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Center(
          child: SizedBox.square(
            dimension: 180,
            child: songs.isEmpty
                ? PlaylistCover(playlist: playlist)
                : SongArtwork(song: songs.first, size: 180, radius: 4),
          ),
        ),
        const SizedBox(height: 16),
        Text(playlist.name,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        Text('${songs.length} lagu', style: const TextStyle(color: muted)),
        const SizedBox(height: 8),
        Row(children: [
          if (id != PlaylistStore.likedId)
            OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Tambah lagu'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => AddSongsPage(playlist: playlist)),
              ),
            ),
          const Spacer(),
          IconButton(
            tooltip: 'Putar acak',
            icon: const Icon(Icons.shuffle),
            onPressed: songs.isEmpty ? null : () => svc.playShuffled(songs),
          ),
          IconButton.filled(
            tooltip: 'Putar',
            iconSize: 36,
            icon: const Icon(Icons.play_arrow),
            onPressed: songs.isEmpty ? null : () => svc.playFrom(songs, 0),
          ),
        ]),
        if (songs.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('Belum ada lagu.')),
          ),
      ]),
    );
  }
}

/// Memilih banyak lagu sekaligus untuk dimasukkan ke playlist.
class AddSongsPage extends StatefulWidget {
  const AddSongsPage({super.key, required this.playlist});

  final Playlist playlist;

  @override
  State<AddSongsPage> createState() => _AddSongsPageState();
}

class _AddSongsPageState extends State<AddSongsPage> {
  final _chosen = <String>{};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final songs = searchSongs(Library.instance.songs, _query)
        .where((s) => !widget.playlist.paths.contains(s.data))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tambah lagu'),
        actions: [
          TextButton(
            onPressed: _chosen.isEmpty
                ? null
                : () async {
                    await PlaylistStore.instance.add(widget.playlist, _chosen);
                    if (context.mounted) Navigator.pop(context);
                  },
            child: Text('Tambah (${_chosen.length})'),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SearchField(onChanged: (v) => setState(() => _query = v)),
          ),
        ),
      ),
      body: songs.isEmpty
          ? const Center(child: Text('Tidak ada lagu untuk ditambahkan.'))
          : ListView.builder(
              itemCount: songs.length,
              itemBuilder: (_, i) {
                final s = songs[i];
                return CheckboxListTile(
                  value: _chosen.contains(s.data),
                  secondary: SongArtwork(song: s, size: 48, radius: 4),
                  title: Text(s.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(s.artist ?? 'Artis tidak diketahui',
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  onChanged: (v) => setState(() => v == true
                      ? _chosen.add(s.data)
                      : _chosen.remove(s.data)),
                );
              },
            ),
    );
  }
}
