import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

/// Gambar sampul yang tertanam di metadata file.
class _EmbeddedArt {
  static const _maxEntries = 60;
  static final _cache = <String, Future<Uint8List?>>{};
  static Future<void> _queue = Future.value();

  static Future<Uint8List?> load(String path) {
    final cached = _cache.remove(path);
    if (cached != null) return _cache[path] = cached; // Pindah ke paling baru.

    // Dibaca satu per satu supaya scroll cepat tidak membuka banyak isolate.
    final result = _queue.then((_) => _read(path));
    _queue = result.then((_) {});
    _cache[path] = result;
    if (_cache.length > _maxEntries) _cache.remove(_cache.keys.first);
    return result;
  }

  static Future<Uint8List?> _read(String path) async {
    try {
      return await Isolate.run(() {
        final pictures = readMetadata(File(path), getImage: true).pictures;
        if (pictures.isEmpty) return null;
        final front = pictures.firstWhere(
          (p) => p.pictureType == PictureType.coverFront,
          orElse: () => pictures.first,
        );
        return front.bytes;
      });
    } catch (_) {
      return null; // Format tidak didukung atau file tidak bisa dibaca.
    }
  }
}

/// Warna latar yang diambil dari sampul lagu.
class SongColorBuilder extends StatefulWidget {
  const SongColorBuilder(
      {super.key, required this.song, required this.builder});

  final SongModel song;
  final Widget Function(BuildContext context, Color color) builder;

  @override
  State<SongColorBuilder> createState() => _SongColorBuilderState();
}

class _SongColorBuilderState extends State<SongColorBuilder> {
  static const _fallback = Color(0xFF404040);
  Color _color = _fallback;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SongColorBuilder old) {
    super.didUpdateWidget(old);
    if (old.song.data != widget.song.data) _load();
  }

  Future<void> _load() async {
    final path = widget.song.data;
    var color = _fallback;
    try {
      final bytes = await _EmbeddedArt.load(path);
      if (bytes != null) {
        final scheme = await ColorScheme.fromImageProvider(
          provider: ResizeImage(MemoryImage(bytes), width: 64),
          brightness: Brightness.dark,
        );
        color = scheme.primaryContainer;
      }
    } catch (_) {
      // Gambar rusak: pakai warna bawaan.
    }
    if (mounted && path == widget.song.data) setState(() => _color = color);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _color);
}

/// Sampul lagu: dari metadata file, lalu MediaStore, lalu ikon not musik.
class SongArtwork extends StatefulWidget {
  const SongArtwork({
    super.key,
    required this.song,
    required this.size,
    this.radius = 8,
    this.iconSize = 24,
  });

  final SongModel song;
  final double size;
  final double radius;
  final double iconSize;

  @override
  State<SongArtwork> createState() => _SongArtworkState();
}

class _SongArtworkState extends State<SongArtwork> {
  late Future<Uint8List?> _art = _EmbeddedArt.load(widget.song.data);

  @override
  void didUpdateWidget(SongArtwork old) {
    super.didUpdateWidget(old);
    if (old.song.data != widget.song.data) {
      _art = _EmbeddedArt.load(widget.song.data);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pixels =
        (widget.size * MediaQuery.devicePixelRatioOf(context)).round();
    final placeholder = ColoredBox(
      color: scheme.secondaryContainer,
      child: Center(
        child: Icon(Icons.music_note,
            size: widget.iconSize, color: scheme.onSecondaryContainer),
      ),
    );
    final fallback = QueryArtworkWidget(
      key: ValueKey(widget.song.id),
      id: widget.song.id,
      type: ArtworkType.AUDIO,
      size: pixels,
      artworkWidth: widget.size,
      artworkHeight: widget.size,
      artworkFit: BoxFit.cover,
      artworkBorder: BorderRadius.zero,
      nullArtworkWidget: placeholder,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: SizedBox.square(
        dimension: widget.size,
        child: FutureBuilder<Uint8List?>(
          // Kunci mencegah gambar lagu sebelumnya muncul sekilas.
          key: ValueKey(widget.song.data),
          future: _art,
          builder: (_, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return placeholder;
            }
            final bytes = snap.data;
            if (bytes == null) return fallback;
            return Image.memory(
              bytes,
              fit: BoxFit.cover,
              cacheWidth: pixels,
              errorBuilder: (_, __, ___) => fallback,
            );
          },
        ),
      ),
    );
  }
}
