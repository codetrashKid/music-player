import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:path_provider/path_provider.dart';

import 'chord_analyzer.dart';
import 'chords.dart';

class ChordService {
  ChordService._();
  static final ChordService instance = ChordService._();

  static const _decoder = MethodChannel('musik_player/decoder');

  final _running = <int, Future<ChordSheet>>{};

  Future<File> _file(SongModel song) async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/chords/${song.id}.json');
  }

  /// Hasil tersimpan, atau null jika belum ada atau tidak terbaca.
  Future<ChordSheet?> load(SongModel song) async {
    final file = await _file(song);
    if (!await file.exists()) return null;
    try {
      return ChordSheet.fromJson(await file.readAsString());
    } on FormatException catch (e) {
      debugPrint('Chord tersimpan rusak: $e');
      return null;
    }
  }

  Future<void> save(SongModel song, ChordSheet sheet) async {
    final file = await _file(song);
    await file.parent.create(recursive: true);
    await file.writeAsString(sheet.toJson(), flush: true);
  }

  /// Analisis yang sedang berjalan untuk [song], jika ada.
  Future<ChordSheet>? running(SongModel song) => _running[song.id];

  /// Menganalisis lagu lalu menyimpan hasilnya. Tetap berjalan walau halaman
  /// pemanggilnya sudah ditutup.
  Future<ChordSheet> analyze(SongModel song) =>
      _running[song.id] ??= _analyze(song).whenComplete(() {
        // Jangan dikembalikan: remove() memberi Future ini sendiri, sehingga
        // whenComplete akan menunggunya dan tidak pernah selesai.
        _running.remove(song.id);
      });

  Future<ChordSheet> _analyze(SongModel song) async {
    final cache = await getTemporaryDirectory();
    final pcm = File('${cache.path}/chords_${song.id}.pcm');
    try {
      await _decoder.invokeMethod<void>('decode', {
        'source': song.uri ?? song.data,
        'output': pcm.path,
        'sampleRate': analysisSampleRate,
      });
      final sheet = await _analyzeFile(pcm.path);
      await save(song, sheet);
      return sheet;
    } finally {
      if (await pcm.exists()) await pcm.delete();
    }
  }

  // Dipisah supaya isolate hanya membawa path, bukan objek halaman.
  static Future<ChordSheet> _analyzeFile(String path) => Isolate.run(() {
        final bytes = File(path).readAsBytesSync();
        return analyzeChords(
            bytes.buffer.asInt16List(0, bytes.lengthInBytes ~/ 2));
      });
}
