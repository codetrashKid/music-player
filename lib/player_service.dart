import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:math';

import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:rxdart/rxdart.dart';

class PositionData {
  final Duration position;
  final Duration buffered;
  final Duration duration;
  PositionData(this.position, this.buffered, this.duration);
}

/// Satu pemutar untuk seluruh aplikasi.
class PlayerService {
  PlayerService._() {
    // Error saat pemutaran berjalan, mis. lagu berikutnya rusak atau terhapus.
    player.playbackEventStream.listen(
      (_) {},
      onError: (Object e, StackTrace s) => _errors.add(null),
    );
  }
  static final PlayerService instance = PlayerService._();

  final AudioPlayer player = AudioPlayer();
  List<SongModel> songs = [];

  final _errors = StreamController<void>.broadcast();

  /// Memberi sinyal setiap kali sebuah lagu gagal diputar.
  Stream<void> get errors => _errors.stream;

  Timer? _sleepTimer;
  final ValueNotifier<Duration?> sleepRemaining = ValueNotifier(null);
  Timer? _tick;

  Stream<PositionData> get positionData =>
      Rx.combineLatest3<Duration, Duration, Duration?, PositionData>(
        player.positionStream,
        player.bufferedPositionStream,
        player.durationStream,
        (p, b, d) => PositionData(p, b, d ?? Duration.zero),
      );

  SongModel? get currentSong {
    final i = player.currentIndex;
    if (i == null || i < 0 || i >= songs.length) return null;
    return songs[i];
  }

  /// Memutar [list] berurutan mulai dari [index].
  Future<void> playFrom(List<SongModel> list, int index) async {
    await player.setShuffleModeEnabled(false);
    await playQueue(list, index);
  }

  /// Memutar [list] secara acak.
  Future<void> playShuffled(List<SongModel> list) async {
    await player.setShuffleModeEnabled(true);
    await playQueue(list, Random().nextInt(list.length));
  }

  Future<void> playQueue(List<SongModel> list, int index) async {
    // Disalin supaya perubahan playlist tidak menggeser antrean.
    list = List.of(list);
    songs = list;
    final sources = list.map((s) {
      final uri = s.uri != null ? Uri.parse(s.uri!) : Uri.file(s.data);
      return AudioSource.uri(
        uri,
        tag: MediaItem(
          id: s.id.toString(),
          title: s.title,
          artist: s.artist ?? 'Artis tidak diketahui',
          album: s.album,
          // Sampul di notifikasi dan layar kunci (Android 10+).
          artUri: s.uri != null ? Uri.parse(s.uri!) : null,
          extras: const {'loadThumbnailUri': 'true'},
        ),
      );
    }).toList();

    try {
      await player.setAudioSource(
        ConcatenatingAudioSource(children: sources),
        initialIndex: index,
      );
    } on PlayerInterruptedException {
      return; // Pengguna sudah memilih lagu lain sebelum yang ini termuat.
    } catch (e) {
      debugPrint('Gagal memutar: $e');
      _errors.add(null);
      return;
    }
    player.play();
  }

  /// Play/pause. Jika antrean sudah habis, mulai lagi dari awal.
  Future<void> togglePlay() async {
    if (player.processingState == ProcessingState.completed) {
      await player.seek(Duration.zero, index: player.effectiveIndices?.first);
      await player.play();
    } else if (player.playing) {
      await player.pause();
    } else {
      await player.play();
    }
  }

  void setSleepTimer(Duration? d) {
    _sleepTimer?.cancel();
    _tick?.cancel();
    sleepRemaining.value = d;
    if (d == null) return;
    final end = DateTime.now().add(d);
    _sleepTimer = Timer(d, () {
      player.pause();
      sleepRemaining.value = null;
      _tick?.cancel();
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final left = end.difference(DateTime.now());
      sleepRemaining.value = left.isNegative ? null : left;
    });
  }
}

String fmt(Duration d) {
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
}
