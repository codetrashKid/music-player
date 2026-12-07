import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'folders.dart';
import 'player_page.dart';
import 'player_service.dart';
import 'song_artwork.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _query = OnAudioQuery();
  final _svc = PlayerService.instance;
  List<SongModel> _all = []; // Lagu di folder terpilih.
  List<SongModel> _library = []; // Semua lagu di perangkat.
  Set<String> _folders = {};
  String _filter = '';
  bool _loading = true;
  bool _denied = false;
  bool _failed = false;
  StreamSubscription<void>? _errorSub;

  @override
  void initState() {
    super.initState();
    _errorSub = _svc.errors.listen((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
            const SnackBar(content: Text('Lagu tidak bisa diputar.')));
    });
    _load();
  }

  @override
  void dispose() {
    _errorSub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _denied = false;
      _failed = false;
    });
    try {
      final ok = await _query.permissionsStatus() ||
          await _query.permissionsRequest();
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _loading = false;
          _denied = true;
        });
        return;
      }
      final songs = await _query.querySongs(
        sortType: SongSortType.TITLE,
        orderType: OrderType.ASC_OR_SMALLER,
        uriType: UriType.EXTERNAL,
        ignoreCase: true,
      );
      final folders = await loadFolders();
      if (!mounted) return;
      setState(() {
        _library = songs
            .where((s) => s.isMusic == true && (s.duration ?? 0) > 30000)
            .toList();
        _folders = folders;
        _all = songsInFolders(_library, folders);
        _loading = false;
      });
    } catch (e) {
      debugPrint('Gagal memuat lagu: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _chooseFolders() async {
    final chosen = await pickFolders(context, _library, _folders);
    if (chosen == null) return;
    await saveFolders(chosen);
    if (!mounted) return;
    setState(() {
      _folders = chosen;
      _all = songsInFolders(_library, chosen);
    });
  }

  List<SongModel> get _shown {
    if (_filter.isEmpty) return _all;
    final q = _filter.toLowerCase();
    return _all
        .where((s) =>
            s.title.toLowerCase().contains(q) ||
            (s.artist ?? '').toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final list = _shown;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Musik Saya'),
        actions: [
          IconButton(
            tooltip: 'Folder musik',
            icon: Icon(
                _folders.isEmpty ? Icons.folder_outlined : Icons.folder),
            onPressed: _loading || _denied || _failed ? null : _chooseFolders,
          ),
          IconButton(
            tooltip: 'Acak semua',
            icon: const Icon(Icons.shuffle),
            onPressed: _all.isEmpty
                ? null
                : () async {
                    await _svc.player.setShuffleModeEnabled(true);
                    await _svc.playQueue(_all, Random().nextInt(_all.length));
                  },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SearchBar(
              hintText: 'Cari judul atau artis',
              leading: const Icon(Icons.search),
              elevation: const WidgetStatePropertyAll(0),
              onChanged: (v) => setState(() => _filter = v),
            ),
          ),
        ),
      ),
      body: _body(list),
      bottomNavigationBar: const MiniPlayer(),
    );
  }

  Widget _body(List<SongModel> list) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_denied) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Izin akses musik diperlukan.'),
          const SizedBox(height: 12),
          FilledButton(onPressed: _load, child: const Text('Beri izin')),
        ]),
      );
    }
    if (_failed) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Gagal memuat daftar lagu.'),
          const SizedBox(height: 12),
          FilledButton(onPressed: _load, child: const Text('Coba lagi')),
        ]),
      );
    }
    if (list.isEmpty) {
      return const Center(child: Text('Tidak ada lagu ditemukan.'));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        itemCount: list.length,
        itemBuilder: (_, i) {
          final s = list[i];
          return StreamBuilder<SequenceState?>(
            stream: _svc.player.sequenceStateStream,
            builder: (_, snap) {
              final playing = _svc.currentSong?.id == s.id;
              return ListTile(
                leading: SongArtwork(song: s, size: 48),
                title: Text(s.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontWeight: playing ? FontWeight.bold : null,
                        color: playing
                            ? Theme.of(context).colorScheme.primary
                            : null)),
                subtitle: Text(s.artist ?? 'Artis tidak diketahui',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Text(fmt(Duration(milliseconds: s.duration ?? 0))),
                onTap: () async {
                  await _svc.player.setShuffleModeEnabled(false);
                  await _svc.playQueue(list, i);
                },
              );
            },
          );
        },
      ),
    );
  }
}

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final svc = PlayerService.instance;
    return StreamBuilder<SequenceState?>(
      stream: svc.player.sequenceStateStream,
      builder: (context, _) {
        final song = svc.currentSong;
        if (song == null) return const SizedBox.shrink();
        return Material(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          child: SafeArea(
            top: false,
            child: InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  fullscreenDialog: true,
                  builder: (_) => const PlayerPage(),
                ),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                StreamBuilder<PositionData>(
                  stream: svc.positionData,
                  builder: (_, snap) {
                    final d = snap.data;
                    final v = (d == null || d.duration.inMilliseconds == 0)
                        ? 0.0
                        : d.position.inMilliseconds / d.duration.inMilliseconds;
                    return LinearProgressIndicator(
                        value: v.clamp(0.0, 1.0), minHeight: 2);
                  },
                ),
                ListTile(
                  leading: SongArtwork(song: song, size: 48),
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
                        icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                        onPressed: svc.togglePlay,
                      );
                    },
                  ),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}
