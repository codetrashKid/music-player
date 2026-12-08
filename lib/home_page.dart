import 'package:flutter/material.dart';

import 'folders.dart';
import 'library.dart';
import 'player_service.dart';
import 'playlist_page.dart';
import 'playlists.dart';
import 'song_tile.dart';
import 'theme.dart';

String greeting(int hour) {
  if (hour >= 4 && hour < 11) return 'Selamat pagi';
  if (hour >= 11 && hour < 15) return 'Selamat siang';
  if (hour >= 15 && hour < 18) return 'Selamat sore';
  return 'Selamat malam';
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  Future<void> _chooseFolders(BuildContext context) async {
    final library = Library.instance;
    final chosen = await pickFolders(context, library.all, library.folders);
    if (chosen != null) await library.setFolders(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final library = Library.instance;
    final store = PlaylistStore.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([library, store]),
      builder: (context, _) {
        final songs = library.songs;
        final ready = library.status == LibraryStatus.ready;
        return Scaffold(
          appBar: AppBar(
            title: Text(greeting(DateTime.now().hour)),
            actions: [
              IconButton(
                tooltip: 'Folder musik',
                icon: Icon(library.folders.isEmpty
                    ? Icons.folder_outlined
                    : Icons.folder),
                onPressed: ready ? () => _chooseFolders(context) : null,
              ),
            ],
          ),
          body: LibraryGate(
            child: RefreshIndicator(
              onRefresh: library.load,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverGrid.count(
                      crossAxisCount: 2,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 3,
                      children: [
                        for (final p in [
                          store.liked,
                          ...store.playlists.take(5),
                        ])
                          _QuickTile(playlist: p),
                      ],
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                      child: Row(children: [
                        const Expanded(
                          child: Text('Semua lagu',
                              style: TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.bold)),
                        ),
                        IconButton.filled(
                          tooltip: 'Acak semua',
                          icon: const Icon(Icons.shuffle),
                          onPressed: songs.isEmpty
                              ? null
                              : () =>
                                  PlayerService.instance.playShuffled(songs),
                        ),
                      ]),
                    ),
                  ),
                  if (songs.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: Text('Tidak ada lagu ditemukan.')),
                      ),
                    )
                  else
                    SliverList.builder(
                      itemCount: songs.length,
                      itemBuilder: (_, i) => SongTile(queue: songs, index: i),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({required this.playlist});

  final Playlist playlist;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: surfaceHigh,
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openPlaylist(context, playlist),
        child: Row(children: [
          AspectRatio(aspectRatio: 1, child: PlaylistCover(playlist: playlist)),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(playlist.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.bold)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Menampilkan [child] hanya setelah daftar lagu siap.
class LibraryGate extends StatelessWidget {
  const LibraryGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final library = Library.instance;
    Widget retry(String text, String button) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text),
            const SizedBox(height: 12),
            FilledButton(onPressed: library.load, child: Text(button)),
          ]),
        );
    return switch (library.status) {
      LibraryStatus.loading => const Center(child: CircularProgressIndicator()),
      LibraryStatus.denied =>
        retry('Izin akses musik diperlukan.', 'Beri izin'),
      LibraryStatus.failed => retry('Gagal memuat daftar lagu.', 'Coba lagi'),
      LibraryStatus.ready => child,
    };
  }
}
