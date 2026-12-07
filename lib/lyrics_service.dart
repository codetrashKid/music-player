import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:http/http.dart' as http;
import 'package:on_audio_query/on_audio_query.dart';
import 'package:path_provider/path_provider.dart';

import 'lyrics.dart';

class LyricsService {
  LyricsService._();
  static final LyricsService instance = LyricsService._();

  Future<File> _file(SongModel song) async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/lyrics/${song.id}.lrc');
  }

  /// Lirik tersimpan (unggahan atau unduhan), lalu lirik di tag file.
  /// Tidak memakai internet.
  Future<String?> local(SongModel song) async {
    final saved = await _file(song);
    if (await saved.exists()) return saved.readAsString();
    return _embedded(song.data);
  }

  Future<bool> hasSaved(SongModel song) async => (await _file(song)).exists();

  Future<void> save(SongModel song, String text) async {
    final file = await _file(song);
    await file.parent.create(recursive: true);
    await file.writeAsString(text);
  }

  Future<void> delete(SongModel song) async {
    final file = await _file(song);
    if (await file.exists()) await file.delete();
  }

  /// Mencari di lrclib.net. Judul dan artis lagu dikirim ke layanan itu.
  /// Mengembalikan null jika tidak ada yang cocok.
  Future<String?> search(SongModel song) async {
    final artist = song.artist;
    final uri = Uri.https('lrclib.net', '/api/search', {
      'track_name': song.title,
      if (artist != null && artist != '<unknown>') 'artist_name': artist,
    });
    final response = await http.get(uri, headers: {
      'User-Agent': 'MusikPlayer/1.0'
    }).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}', uri: uri);
    }
    final results = jsonDecode(utf8.decode(response.bodyBytes)) as List;
    return pickLyrics(results, Duration(milliseconds: song.duration ?? 0));
  }

  static Future<String?> _embedded(String path) async {
    try {
      final text =
          await Isolate.run(() => readMetadata(File(path)).lyrics);
      return text == null || text.trim().isEmpty ? null : text;
    } catch (_) {
      return null; // Format tidak didukung atau file tidak bisa dibaca.
    }
  }
}
