import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _key = 'music_folders';

String folderOf(String path) {
  final i = path.lastIndexOf('/');
  return i <= 0 ? '/' : path.substring(0, i);
}

/// Folder yang dipilih pengguna. Kosong berarti semua folder.
Future<Set<String>> loadFolders() async {
  final prefs = await SharedPreferences.getInstance();
  return (prefs.getStringList(_key) ?? const []).toSet();
}

Future<void> saveFolders(Set<String> folders) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList(_key, folders.toList());
}

/// Lagu di folder terpilih, termasuk subfoldernya.
List<SongModel> songsInFolders(List<SongModel> songs, Set<String> folders) {
  if (folders.isEmpty) return songs;
  return songs
      .where((s) => folders.any((f) => s.data.startsWith('$f/')))
      .toList();
}

/// Mengembalikan pilihan baru, atau null jika dibatalkan.
Future<Set<String>?> pickFolders(
  BuildContext context,
  List<SongModel> songs,
  Set<String> selected,
) {
  final counts = <String, int>{};
  for (final s in songs) {
    counts.update(folderOf(s.data), (n) => n + 1, ifAbsent: () => 1);
  }
  // Folder tersimpan yang kini kosong tetap ditampilkan agar bisa dilepas.
  for (final f in selected) {
    counts.putIfAbsent(f, () => 0);
  }
  final folders = counts.keys.toList()..sort();
  final chosen = {...selected};

  return showModalBottomSheet<Set<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => StatefulBuilder(
      builder: (context, setState) => FractionallySizedBox(
        heightFactor: 0.75,
        child: Column(children: [
          const ListTile(
            title: Text('Folder musik'),
            subtitle: Text('Tanpa centang berarti semua folder dipakai.'),
          ),
          Expanded(
            child: ListView(children: [
              for (final f in folders)
                CheckboxListTile(
                  value: chosen.contains(f),
                  title: Text(f.split('/').last),
                  subtitle: Text('${counts[f]} lagu • $f'),
                  onChanged: (v) => setState(
                      () => v == true ? chosen.add(f) : chosen.remove(f)),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              TextButton(
                onPressed: () => setState(chosen.clear),
                child: const Text('Hapus pilihan'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => Navigator.pop(context, chosen),
                child: const Text('Simpan'),
              ),
            ]),
          ),
        ]),
      ),
    ),
  );
}
