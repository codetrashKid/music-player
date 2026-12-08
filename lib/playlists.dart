import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _key = 'playlists';

/// Daftar lagu buatan pengguna. Lagu disimpan sebagai path file.
class Playlist {
  Playlist({required this.id, required this.name, List<String>? paths})
      : paths = paths ?? [];

  final String id;
  String name;
  final List<String> paths;
}

class PlaylistStore extends ChangeNotifier {
  PlaylistStore();
  static final PlaylistStore instance = PlaylistStore();

  /// Id khusus untuk daftar "Lagu yang Disukai".
  static const likedId = 'liked';

  final liked = Playlist(id: likedId, name: 'Lagu yang Disukai');
  final List<Playlist> playlists = [];

  Playlist? byId(String id) {
    if (id == likedId) return liked;
    for (final p in playlists) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    liked.paths.clear();
    playlists.clear();
    if (raw != null) {
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        liked.paths.addAll((data['liked'] as List).cast<String>());
        for (final p in data['playlists'] as List) {
          playlists.add(Playlist(
            id: p['id'] as String,
            name: p['name'] as String,
            paths: (p['paths'] as List).cast<String>().toList(),
          ));
        }
      } catch (e) {
        debugPrint('Data playlist rusak: $e');
        // Disimpan terpisah supaya tidak hilang tertimpa.
        await prefs.setString('${_key}_rusak', raw);
      }
    }
    notifyListeners();
  }

  Future<void> _changed() async {
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode({
        'liked': liked.paths,
        'playlists': [
          for (final p in playlists)
            {'id': p.id, 'name': p.name, 'paths': p.paths},
        ],
      }),
    );
  }

  Future<Playlist> create(String name) async {
    final playlist = Playlist(
        id: DateTime.now().microsecondsSinceEpoch.toString(), name: name);
    playlists.add(playlist);
    await _changed();
    return playlist;
  }

  Future<void> rename(Playlist p, String name) {
    p.name = name;
    return _changed();
  }

  Future<void> delete(Playlist p) {
    playlists.remove(p);
    return _changed();
  }

  /// Menambahkan lagu yang belum ada; mengembalikan jumlah yang bertambah.
  Future<int> add(Playlist p, Iterable<String> paths) async {
    var added = 0;
    for (final path in paths) {
      if (p.paths.contains(path)) continue;
      p.paths.add(path);
      added++;
    }
    if (added > 0) await _changed();
    return added;
  }

  Future<void> remove(Playlist p, String path) {
    p.paths.remove(path);
    return _changed();
  }

  /// Memindahkan [path] ke posisi yang ditempati [target].
  Future<void> move(Playlist p, String path, String target) async {
    final to = p.paths.indexOf(target);
    if (to < 0 || !p.paths.remove(path)) return;
    p.paths.insert(to, path);
    await _changed();
  }

  bool isLiked(String path) => liked.paths.contains(path);

  Future<void> toggleLike(String path) =>
      isLiked(path) ? remove(liked, path) : add(liked, [path]);
}
