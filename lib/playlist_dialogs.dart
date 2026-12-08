import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'playlists.dart';
import 'theme.dart';

/// Meminta nama playlist. Null jika dibatalkan.
Future<String?> askPlaylistName(BuildContext context, {String initial = ''}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(initial: initial),
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial});

  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _text.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial.isEmpty ? 'Playlist baru' : 'Ganti nama'),
      content: TextField(
        controller: _text,
        autofocus: true,
        maxLength: 60,
        decoration: const InputDecoration(hintText: 'Nama playlist'),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal')),
        FilledButton(onPressed: _submit, child: const Text('Simpan')),
      ],
    );
  }
}

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Menu satu lagu: suka, tambah ke playlist, atau keluarkan dari [playlist].
Future<void> showSongMenu(BuildContext context, SongModel song,
    {Playlist? playlist}) async {
  final store = PlaylistStore.instance;
  final liked = store.isLiked(song.data);
  final action = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    builder: (sheet) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(song.artist ?? 'Artis tidak diketahui'),
        ),
        const Divider(height: 1),
        ListTile(
          leading: Icon(liked ? Icons.favorite : Icons.favorite_border,
              color: liked ? accent : null),
          title: Text(liked ? 'Batal suka' : 'Sukai lagu ini'),
          onTap: () => Navigator.pop(sheet, 'like'),
        ),
        ListTile(
          leading: const Icon(Icons.playlist_add),
          title: const Text('Tambah ke playlist'),
          onTap: () => Navigator.pop(sheet, 'add'),
        ),
        if (playlist != null && playlist.id != PlaylistStore.likedId)
          ListTile(
            leading: const Icon(Icons.remove_circle_outline),
            title: const Text('Keluarkan dari playlist ini'),
            onTap: () => Navigator.pop(sheet, 'remove'),
          ),
      ]),
    ),
  );
  if (action == 'like') await store.toggleLike(song.data);
  if (action == 'remove') await store.remove(playlist!, song.data);
  if (action == 'add' && context.mounted) await _addToPlaylist(context, song);
}

Future<void> _addToPlaylist(BuildContext context, SongModel song) async {
  final store = PlaylistStore.instance;
  const createNew = '';
  final id = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        ListTile(
          leading: const Icon(Icons.add),
          title: const Text('Playlist baru'),
          onTap: () => Navigator.pop(sheet, createNew),
        ),
        for (final p in store.playlists)
          ListTile(
            leading: const Icon(Icons.queue_music),
            title: Text(p.name),
            subtitle: Text('${p.paths.length} lagu'),
            onTap: () => Navigator.pop(sheet, p.id),
          ),
      ]),
    ),
  );
  if (id == null || !context.mounted) return;

  var target = store.byId(id);
  if (id == createNew) {
    final name = await askPlaylistName(context);
    if (name == null) return;
    target = await store.create(name);
  }
  if (target == null) return;
  final added = await store.add(target, [song.data]);
  if (!context.mounted) return;
  showMessage(
      context,
      added > 0
          ? 'Ditambahkan ke ${target.name}.'
          : 'Lagu sudah ada di ${target.name}.');
}
