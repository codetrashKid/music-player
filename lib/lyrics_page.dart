import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'lyrics.dart';
import 'lyrics_service.dart';
import 'lyrics_sync_page.dart';
import 'player_service.dart';
import 'song_artwork.dart';

/// Lirik lagu yang sedang diputar; ikut berganti saat lagunya berganti.
class LyricsPage extends StatelessWidget {
  const LyricsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final svc = PlayerService.instance;
    return StreamBuilder<SequenceState?>(
      stream: svc.player.sequenceStateStream,
      builder: (context, _) {
        final song = svc.currentSong;
        if (song == null) return const Scaffold();
        return _SongLyrics(key: ValueKey(song.id), song: song);
      },
    );
  }
}

class _SongLyrics extends StatefulWidget {
  const _SongLyrics({super.key, required this.song});

  final SongModel song;

  @override
  State<_SongLyrics> createState() => _SongLyricsState();
}

class _SongLyricsState extends State<_SongLyrics> {
  final _lyrics = LyricsService.instance;
  List<LyricLine> _lines = [];
  String _raw = '';
  bool _loading = true;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final saved = await _lyrics.hasSaved(widget.song);
      final text = await _lyrics.local(widget.song);
      if (!mounted) return;
      setState(() {
        _saved = saved;
        _raw = text ?? '';
        _lines = parseLyrics(_raw);
        _loading = false;
      });
    } catch (e) {
      debugPrint('Gagal memuat lirik: $e');
      if (!mounted) return;
      setState(() => _loading = false);
      _message('Lirik tidak bisa dibaca.');
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _searchOnline() async {
    setState(() => _loading = true);
    try {
      final text = await _lyrics.search(widget.song);
      if (text != null) await _lyrics.save(widget.song, text);
      if (!mounted) return;
      if (text == null) _message('Lirik tidak ditemukan.');
    } catch (e) {
      debugPrint('Gagal mencari lirik: $e');
      if (!mounted) return;
      _message('Gagal mengambil lirik. Periksa koneksi internet.');
    }
    await _load();
  }

  Future<void> _upload() async {
    try {
      // Android tidak mengenali tipe .lrc, jadi ekstensi dicek sendiri.
      final file = await FilePicker.pickFile();
      if (file == null || !mounted) return;
      final ext = file.extension?.toLowerCase();
      if (ext != 'lrc' && ext != 'txt') {
        _message('Pilih file .lrc atau .txt.');
        return;
      }
      final bytes = await file.xFile.readAsBytes();
      if (bytes.length > 512 * 1024) {
        if (mounted) _message('File terlalu besar untuk sebuah lirik.');
        return;
      }
      String text;
      try {
        text = utf8.decode(bytes);
      } on FormatException {
        text = latin1.decode(bytes);
      }
      if (parseLyrics(text).isEmpty) {
        if (mounted) _message('File lirik kosong.');
        return;
      }
      await _lyrics.save(widget.song, text);
      if (mounted) await _load();
    } catch (e) {
      debugPrint('Gagal mengunggah lirik: $e');
      if (mounted) _message('File tidak bisa dibuka.');
    }
  }

  Future<void> _delete() async {
    await _lyrics.delete(widget.song);
    if (mounted) await _load();
  }

  bool get _synced => _lines.isNotEmpty && _lines.first.time != null;

  /// Memajukan (positif) atau memundurkan lirik, lalu menyimpannya.
  Future<void> _shift(Duration delta) async {
    final text = shiftLyrics(_raw, delta);
    setState(() {
      _raw = text;
      _lines = parseLyrics(text);
      _saved = true;
    });
    try {
      await _lyrics.save(widget.song, text);
    } catch (e) {
      debugPrint('Gagal menyimpan lirik: $e');
      if (mounted) _message('Perubahan tidak bisa disimpan.');
    }
  }

  Future<void> _syncByTap() async {
    final texts = [
      for (final l in _lines)
        if (l.text.isNotEmpty) l.text
    ];
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
          builder: (_) => LyricsSyncPage(song: widget.song, lines: texts)),
    );
    if (result == null) return;
    // Disimpan walau halaman ini sudah berganti lagu.
    try {
      await _lyrics.save(widget.song, result);
    } catch (e) {
      debugPrint('Gagal menyimpan lirik: $e');
      if (mounted) _message('Lirik tidak bisa disimpan.');
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return SongColorBuilder(song: widget.song, builder: _page);
  }

  Widget _page(BuildContext context, Color color) {
    return Scaffold(
      backgroundColor: color,
      bottomNavigationBar: _loading || _lines.isEmpty ? null : _syncBar(),
      appBar: AppBar(
        backgroundColor: color,
        title: Text(widget.song.title,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Cari online',
            icon: const Icon(Icons.travel_explore),
            onPressed: _loading ? null : _searchOnline,
          ),
          IconButton(
            tooltip: 'Unggah file lirik',
            icon: const Icon(Icons.upload_file),
            onPressed: _loading ? null : _upload,
          ),
          if (_lines.isNotEmpty)
            IconButton(
              tooltip: 'Samakan dengan lagu',
              icon: const Icon(Icons.touch_app_outlined),
              onPressed: _loading ? null : _syncByTap,
            ),
          if (_saved)
            IconButton(
              tooltip: 'Hapus lirik tersimpan',
              icon: const Icon(Icons.delete_outline),
              onPressed: _loading ? null : _delete,
            ),
        ],
      ),
      body: _body(),
    );
  }

  Widget _syncBar() {
    const step = Duration(milliseconds: 500);
    final style = TextButton.styleFrom(foregroundColor: Colors.white);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: _synced
            ? Row(children: [
                Expanded(
                  child: TextButton(
                    style: style,
                    onPressed: () => _shift(-step),
                    child: const Text('Lirik kecepatan',
                        textAlign: TextAlign.center),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    style: style,
                    onPressed: () => _shift(step),
                    child: const Text('Lirik terlambat',
                        textAlign: TextAlign.center),
                  ),
                ),
              ])
            : TextButton.icon(
                style: style,
                onPressed: _syncByTap,
                icon: const Icon(Icons.touch_app_outlined),
                label: const Text('Samakan lirik dengan lagu'),
              ),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_lines.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Belum ada lirik.'),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _searchOnline,
            icon: const Icon(Icons.travel_explore),
            label: const Text('Cari online'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _upload,
            icon: const Icon(Icons.upload_file),
            label: const Text('Unggah file .lrc / .txt'),
          ),
        ]),
      );
    }
    return _LyricsView(lines: _lines);
  }
}

class _LyricsView extends StatefulWidget {
  const _LyricsView({required this.lines});

  final List<LyricLine> lines;

  @override
  State<_LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<_LyricsView> {
  final _player = PlayerService.instance.player;
  late List<GlobalKey> _keys;
  int _scrolledTo = -1;

  @override
  void initState() {
    super.initState();
    _resetKeys();
  }

  @override
  void didUpdateWidget(_LyricsView old) {
    super.didUpdateWidget(old);
    if (old.lines != widget.lines) _resetKeys();
  }

  void _resetKeys() {
    _keys = List.generate(widget.lines.length, (_) => GlobalKey());
    _scrolledTo = -1;
  }

  void _follow(int index) {
    if (index == _scrolledTo || index < 0) return;
    _scrolledTo = index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || index >= _keys.length) return;
      final line = _keys[index].currentContext;
      if (line == null) return;
      Scrollable.ensureVisible(line,
          alignment: 0.4, duration: const Duration(milliseconds: 300));
    });
  }

  @override
  Widget build(BuildContext context) {
    final synced = widget.lines.first.time != null;

    return StreamBuilder<Duration>(
      stream: _player.positionStream,
      builder: (_, snap) {
        final active = synced
            ? activeLine(widget.lines, snap.data ?? _player.position)
            : -1;
        _follow(active);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < widget.lines.length; i++)
                InkWell(
                  key: _keys[i],
                  // Ketuk baris untuk melompat ke waktunya.
                  onTap: synced
                      ? () => _player.seek(widget.lines[i].time)
                      : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      widget.lines[i].text,
                      style: TextStyle(
                        fontSize: 24,
                        height: 1.3,
                        fontWeight: FontWeight.bold,
                        color: !synced || i == active
                            ? Colors.white
                            : i < active
                                ? Colors.white60
                                : Colors.white38,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
