import 'package:flutter/foundation.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'folders.dart';

enum LibraryStatus { loading, ready, denied, failed }

/// Lagu yang ada di perangkat, dipakai bersama oleh semua halaman.
class Library extends ChangeNotifier {
  Library._();
  static final Library instance = Library._();

  final _query = OnAudioQuery();
  LibraryStatus status = LibraryStatus.loading;
  List<SongModel> all = []; // Semua lagu di perangkat.
  List<SongModel> songs = []; // Lagu di folder terpilih.
  Set<String> folders = {};
  Map<String, SongModel> _byPath = {};

  Future<void> load() async {
    // Saat menyegarkan, daftar lama tetap tampil.
    if (status != LibraryStatus.ready) _set(LibraryStatus.loading);
    try {
      final ok = await _query.permissionsStatus() ||
          await _query.permissionsRequest();
      if (!ok) return _set(LibraryStatus.denied);
      final found = await _query.querySongs(
        sortType: SongSortType.TITLE,
        orderType: OrderType.ASC_OR_SMALLER,
        uriType: UriType.EXTERNAL,
        ignoreCase: true,
      );
      folders = await loadFolders();
      all = found
          .where((s) => s.isMusic == true && (s.duration ?? 0) > 30000)
          .toList();
      _byPath = {for (final s in all) s.data: s};
      songs = songsInFolders(all, folders);
      _set(LibraryStatus.ready);
    } catch (e) {
      debugPrint('Gagal memuat lagu: $e');
      _set(LibraryStatus.failed);
    }
  }

  Future<void> setFolders(Set<String> chosen) async {
    await saveFolders(chosen);
    folders = chosen;
    songs = songsInFolders(all, chosen);
    notifyListeners();
  }

  /// Lagu untuk daftar path; file yang sudah tidak ada dilewati.
  List<SongModel> resolve(List<String> paths) => [
        for (final p in paths)
          if (_byPath[p] != null) _byPath[p]!
      ];

  void _set(LibraryStatus value) {
    status = value;
    notifyListeners();
  }
}

List<SongModel> searchSongs(List<SongModel> songs, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return songs;
  return songs
      .where((s) =>
          s.title.toLowerCase().contains(q) ||
          (s.artist ?? '').toLowerCase().contains(q))
      .toList();
}
