import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'lyrics.dart';
import 'player_service.dart';
import 'theme.dart';

/// Memberi waktu pada tiap baris dengan mengetuk saat baris itu dinyanyikan.
/// Mengembalikan teks LRC, atau null jika dibatalkan.
class LyricsSyncPage extends StatefulWidget {
  const LyricsSyncPage({super.key, required this.song, required this.lines});

  final SongModel song;
  final List<String> lines;

  @override
  State<LyricsSyncPage> createState() => _LyricsSyncPageState();
}

class _LyricsSyncPageState extends State<LyricsSyncPage> {
  final _svc = PlayerService.instance;
  final _times = <Duration>[];
  final _current = GlobalKey();
  StreamSubscription<int?>? _songSub;
  LoopMode _loopBefore = LoopMode.off;

  bool get _done => _times.length == widget.lines.length;
  bool get _sameSong => _svc.currentSong?.id == widget.song.id;

  @override
  void initState() {
    super.initState();
    _loopBefore = _svc.player.loopMode;
    // Lagu diulang supaya tidak pindah ke lagu lain saat sedang menandai.
    _svc.player.setLoopMode(LoopMode.one);
    _restart();
    // Lagu diganti dari notifikasi: batalkan.
    _songSub = _svc.player.currentIndexStream.listen((_) {
      if (_sameSong || !mounted) return;
      _songSub?.cancel();
      Navigator.pop(context);
    });
  }

  @override
  void dispose() {
    _songSub?.cancel();
    _svc.player.setLoopMode(_loopBefore);
    super.dispose();
  }

  Future<void> _restart() async {
    setState(_times.clear);
    await _svc.player.seek(Duration.zero);
    _svc.player.play();
  }

  void _mark() {
    if (_done || !_sameSong) return;
    final now = _svc.player.position;
    // Lagu yang berulang membuat waktu mundur; abaikan ketukan itu.
    if (_times.isNotEmpty && now < _times.last) return;
    setState(() => _times.add(now));
    _follow();
  }

  void _undo() {
    if (_times.isEmpty) return;
    setState(_times.removeLast);
    _svc.player.seek(_times.isEmpty ? Duration.zero : _times.last);
    _follow();
  }

  void _follow() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final line = _current.currentContext;
      if (line != null) {
        Scrollable.ensureVisible(line,
            alignment: 0.3, duration: const Duration(milliseconds: 200));
      }
    });
  }

  void _save() {
    Navigator.pop(
      context,
      toLrc([
        for (var i = 0; i < _times.length; i++)
          LyricLine(_times[i], widget.lines[i]),
      ]),
    );
  }

  Color _lineColor(int i) {
    if (i == _times.length) return accent;
    return i < _times.length ? Colors.white : muted;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Samakan lirik'),
        actions: [
          IconButton(
            tooltip: 'Ulang dari awal',
            icon: const Icon(Icons.replay),
            onPressed: _restart,
          ),
          IconButton(
            tooltip: 'Batalkan tanda terakhir',
            icon: const Icon(Icons.undo),
            onPressed: _times.isEmpty ? null : _undo,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Ketuk tombol di bawah tepat saat baris hijau mulai dinyanyikan.',
              style: TextStyle(color: muted),
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < widget.lines.length; i++)
              Padding(
                key: i == _times.length ? _current : null,
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  widget.lines[i],
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: _lineColor(i),
                  ),
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            StreamBuilder<bool>(
              stream: _svc.player.playingStream,
              builder: (_, snap) => IconButton(
                tooltip: 'Putar atau jeda',
                icon:
                    Icon((snap.data ?? false) ? Icons.pause : Icons.play_arrow),
                onPressed: _svc.togglePlay,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56)),
                onPressed: _done ? _save : _mark,
                child: Text(_done
                    ? 'Simpan'
                    : 'Tandai baris (${_times.length}/${widget.lines.length})'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
