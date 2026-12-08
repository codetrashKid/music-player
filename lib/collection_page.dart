import 'package:flutter/material.dart';

import 'playlist_dialogs.dart';
import 'playlist_page.dart';
import 'playlists.dart';

class CollectionPage extends StatelessWidget {
  const CollectionPage({super.key});

  Future<void> _create(BuildContext context) async {
    final name = await askPlaylistName(context);
    if (name == null) return;
    final playlist = await PlaylistStore.instance.create(name);
    if (context.mounted) openPlaylist(context, playlist);
  }

  @override
  Widget build(BuildContext context) {
    final store = PlaylistStore.instance;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Koleksi Kamu'),
        actions: [
          IconButton(
            tooltip: 'Playlist baru',
            icon: const Icon(Icons.add),
            onPressed: () => _create(context),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) => ListView(children: [
          for (final p in [store.liked, ...store.playlists])
            ListTile(
              leading: SizedBox.square(
                  dimension: 56, child: PlaylistCover(playlist: p)),
              title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('Playlist • ${p.paths.length} lagu'),
              onTap: () => openPlaylist(context, p),
            ),
          ListTile(
            leading: const SizedBox.square(
                dimension: 56, child: Icon(Icons.add, size: 32)),
            title: const Text('Buat playlist'),
            onTap: () => _create(context),
          ),
        ]),
      ),
    );
  }
}
