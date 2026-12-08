import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'chord_service.dart';
import 'chords.dart';
import 'player_service.dart';
import 'theme.dart';

/// Chord lagu yang sedang diputar; ikut berganti saat lagunya berganti.
class ChordPage extends StatelessWidget {
  const ChordPage({super.key});

  @override
  Widget build(BuildContext context) {
    final svc = PlayerService.instance;
    return StreamBuilder<SequenceState?>(
      stream: svc.player.sequenceStateStream,
      builder: (context, _) {
        final song = svc.currentSong;
        if (song == null) return const Scaffold();
        return _SongChords(key: ValueKey(song.id), song: song);
      },
    );
  }
}

String _shown(String chord) => chord == noChord ? '–' : chord;

class _SongChords extends StatefulWidget {
  const _SongChords({super.key, required this.song});

  final SongModel song;

  @override
  State<_SongChords> createState() => _SongChordsState();
}

class _SongChordsState extends State<_SongChords> {
  final _chords = ChordService.instance;
  ChordSheet? _sheet;
  bool _loading = true;
  bool _analyzing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // Mungkin analisis dari kunjungan sebelumnya masih berjalan.
    if (_chords.running(widget.song) != null) return _analyze();
    ChordSheet? sheet;
    try {
      sheet = await _chords.load(widget.song);
    } catch (e) {
      debugPrint('Gagal memuat chord: $e');
    }
    if (!mounted) return;
    setState(() {
      _sheet = sheet;
      _loading = false;
    });
  }

  Future<void> _analyze() async {
    setState(() {
      _loading = false;
      _analyzing = true;
    });
    try {
      final sheet = await _chords.analyze(widget.song);
      if (mounted) setState(() => _sheet = sheet);
    } catch (e) {
      debugPrint('Gagal menganalisis chord: $e');
      if (mounted) _message('Lagu ini tidak bisa dianalisis.');
    }
    if (mounted) setState(() => _analyzing = false);
  }

  Future<void> _reanalyze() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Analisis ulang?'),
        content: const Text('Koreksi chord dan transpose akan hilang.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Analisis ulang'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _analyze();
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _update(ChordSheet sheet) async {
    setState(() => _sheet = sheet);
    try {
      await _chords.save(widget.song, sheet);
    } catch (e) {
      debugPrint('Gagal menyimpan chord: $e');
      if (mounted) _message('Perubahan tidak bisa disimpan.');
    }
  }

  Future<void> _edit(int index) async {
    final chord = await showDialog<String>(
      context: context,
      builder: (_) => _EditDialog(chord: _shown(_sheet!.label(index))),
    );
    if (chord == null || !mounted || _analyzing) return;
    await _update(_sheet!
        .withChord(index, chord.isEmpty || chord == '–' ? noChord : chord));
  }

  @override
  Widget build(BuildContext context) {
    final sheet = _sheet;
    final ready = sheet != null && !_analyzing && sheet.segments.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.song.title,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (ready)
            IconButton(
              tooltip: 'Analisis ulang',
              icon: const Icon(Icons.refresh),
              onPressed: _reanalyze,
            ),
        ],
      ),
      body: _body(),
      bottomNavigationBar: ready ? _bottomBar(sheet) : null,
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_analyzing) {
      return const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Menganalisis lagu…'),
        ]),
      );
    }
    final sheet = _sheet;
    if (sheet == null || sheet.segments.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
              'Chord, nada dasar, dan tempo diperkirakan dari audio lagu, '
              'langsung di perangkat. Hasilnya bisa keliru.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _analyze,
              icon: const Icon(Icons.graphic_eq),
              label: const Text('Deteksi chord'),
            ),
          ]),
        ),
      );
    }
    return _ChordView(sheet: sheet, onEdit: _edit);
  }

  Widget _bottomBar(ChordSheet sheet) {
    final svc = PlayerService.instance;
    // Ditampilkan dalam rentang -5 sampai +6 semitone.
    final steps = sheet.transpose > 6 ? sheet.transpose - 12 : sheet.transpose;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(children: [
          IconButton(
            tooltip: 'Turunkan nada',
            icon: const Icon(Icons.remove),
            onPressed: () =>
                _update(sheet.withTranspose(sheet.transpose - 1)),
          ),
          Text('Transpose ${steps > 0 ? '+' : ''}$steps'),
          IconButton(
            tooltip: 'Naikkan nada',
            icon: const Icon(Icons.add),
            onPressed: () =>
                _update(sheet.withTranspose(sheet.transpose + 1)),
          ),
          const Spacer(),
          StreamBuilder<PlayerState>(
            stream: svc.player.playerStateStream,
            builder: (_, s) {
              final playing = (s.data?.playing ?? false) &&
                  s.data?.processingState != ProcessingState.completed;
              return IconButton.filled(
                tooltip: playing ? 'Jeda' : 'Putar',
                icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                onPressed: svc.togglePlay,
              );
            },
          ),
          const SizedBox(width: 8),
        ]),
      ),
    );
  }
}

class _EditDialog extends StatefulWidget {
  const _EditDialog({required this.chord});

  final String chord;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final _text = TextEditingController(text: widget.chord)
    ..selection =
        TextSelection(baseOffset: 0, extentOffset: widget.chord.length);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() => Navigator.pop(context, _text.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ubah chord'),
      content: TextField(
        controller: _text,
        autofocus: true,
        autocorrect: false,
        maxLength: 10,
        decoration: const InputDecoration(hintText: 'mis. Am, G7, D/F#'),
        onSubmitted: (_) => _done(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        TextButton(onPressed: _done, child: const Text('Simpan')),
      ],
    );
  }
}

class _ChordView extends StatefulWidget {
  const _ChordView({required this.sheet, required this.onEdit});

  final ChordSheet sheet;
  final void Function(int index) onEdit;

  @override
  State<_ChordView> createState() => _ChordViewState();
}

class _ChordViewState extends State<_ChordView> {
  final _player = PlayerService.instance.player;
  late final Stream<Duration> _position = _player.createPositionStream(
    minPeriod: const Duration(milliseconds: 50),
    maxPeriod: const Duration(milliseconds: 100),
  );
  late List<GlobalKey> _keys = _newKeys();
  int _scrolledTo = -1;

  List<GlobalKey> _newKeys() =>
      List.generate(widget.sheet.segments.length, (_) => GlobalKey());

  @override
  void didUpdateWidget(_ChordView old) {
    super.didUpdateWidget(old);
    if (old.sheet.segments.length != widget.sheet.segments.length) {
      _keys = _newKeys();
      _scrolledTo = -1;
    }
  }

  void _follow(int index) {
    if (index == _scrolledTo || index < 0) return;
    _scrolledTo = index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || index >= _keys.length) return;
      final tile = _keys[index].currentContext;
      if (tile == null) return;
      Scrollable.ensureVisible(tile,
          alignment: 0.3, duration: const Duration(milliseconds: 300));
    });
  }

  @override
  Widget build(BuildContext context) {
    final sheet = widget.sheet;
    return StreamBuilder<Duration>(
      stream: _position,
      builder: (_, snap) {
        final position = snap.data ?? _player.position;
        final active = sheet.indexAt(position);
        // Chord berikutnya, juga sebelum segmen pertama mulai.
        var next = active + 1;
        if (active < 0 && position > Duration.zero) next = sheet.segments.length;
        _follow(active);
        return Column(children: [
          _header(sheet, active, next),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              child: Align(
                alignment: Alignment.topLeft,
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  for (var i = 0; i < sheet.segments.length; i++)
                    _tile(sheet, i, i == active),
                ]),
              ),
            ),
          ),
        ]);
      },
    );
  }

  Widget _header(ChordSheet sheet, int active, int next) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(children: [
        Text(
          'Nada dasar ${sheet.keyName}'
          '${sheet.bpm > 0 ? '  •  ${sheet.bpm} BPM' : ''}',
          style: const TextStyle(color: muted),
        ),
        const SizedBox(height: 8),
        Text(
          active < 0 ? '–' : _shown(sheet.label(active)),
          style: const TextStyle(
              fontSize: 72, fontWeight: FontWeight.bold, color: accent),
        ),
        Text(
          next < sheet.segments.length
              ? 'Berikutnya: ${_shown(sheet.label(next))}'
              : '',
          style: const TextStyle(fontSize: 18, color: muted),
        ),
        const SizedBox(height: 8),
        const Text(
          'Ketuk chord untuk melompat, tahan untuk mengoreksi.',
          style: TextStyle(fontSize: 12, color: muted),
        ),
      ]),
    );
  }

  Widget _tile(ChordSheet sheet, int index, bool active) {
    final start = sheet.segments[index].start;
    return Material(
      key: _keys[index],
      color: active ? accent : surfaceHigh,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _player.seek(start),
        onLongPress: () => widget.onEdit(index),
        child: SizedBox(
          width: 76,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _shown(sheet.label(index)),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: active ? Colors.black : Colors.white,
                  ),
                ),
              ),
              Text(
                fmt(start),
                style: TextStyle(
                    fontSize: 11, color: active ? Colors.black87 : muted),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
