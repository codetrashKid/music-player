/// Satu baris lirik. [time] null jika liriknya tidak bersinkron.
class LyricLine {
  final Duration? time;
  final String text;
  const LyricLine(this.time, this.text);
}

final _timeTag = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
final _infoTag = RegExp(r'^\[[a-zA-Z#]+:.*\]$');
final _offsetTag =
    RegExp(r'^\[offset:\s*([+-]?\d+)\s*\]', multiLine: true);
final _offsetLine =
    RegExp(r'^\[offset:[^\]\n]*\][ \t\r]*(\n|$)', multiLine: true);
final _wordTag = RegExp(r'<\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?>');

/// Membaca format LRC. Teks tanpa penanda waktu dikembalikan apa adanya.
List<LyricLine> parseLyrics(String raw) {
  final text = raw.replaceAll('﻿', '');
  // Offset positif berarti lirik tampil lebih cepat.
  final offset = int.tryParse(_offsetTag.firstMatch(text)?.group(1) ?? '') ?? 0;
  final timed = <LyricLine>[];
  final plain = <LyricLine>[];

  for (final rawLine in text.split('\n')) {
    final line = rawLine.trim();
    var end = 0;
    final times = <Duration>[];
    // Satu baris boleh punya beberapa penanda waktu di depannya.
    while (true) {
      final m = _timeTag.matchAsPrefix(line, end);
      if (m == null) break;
      final ms = int.parse((m.group(3) ?? '0').padRight(3, '0'));
      final t = Duration(
            minutes: int.parse(m.group(1)!),
            seconds: int.parse(m.group(2)!),
            milliseconds: ms,
          ) -
          Duration(milliseconds: offset);
      times.add(t.isNegative ? Duration.zero : t);
      end = m.end;
    }
    final words = line.substring(end).replaceAll(_wordTag, '').trim();
    if (times.isNotEmpty) {
      for (final t in times) {
        timed.add(LyricLine(t, words));
      }
    } else if (!_infoTag.hasMatch(line)) {
      plain.add(LyricLine(null, words));
    }
  }

  if (timed.isNotEmpty) {
    timed.sort((a, b) => a.time!.compareTo(b.time!));
    return timed;
  }
  while (plain.isNotEmpty && plain.first.text.isEmpty) {
    plain.removeAt(0);
  }
  while (plain.isNotEmpty && plain.last.text.isEmpty) {
    plain.removeLast();
  }
  return plain;
}

/// Menggeser waktu lirik LRC lewat tag offset; teks aslinya tidak diubah.
/// [delta] positif membuat lirik tampil lebih cepat.
String shiftLyrics(String raw, Duration delta) {
  final text = raw.replaceAll('\uFEFF', '');
  final old = int.tryParse(_offsetTag.firstMatch(text)?.group(1) ?? '') ?? 0;
  final rest = text.replaceAll(_offsetLine, '');
  return '[offset:${old + delta.inMilliseconds}]\n$rest';
}

/// Menulis baris bertanda waktu menjadi teks LRC.
String toLrc(List<LyricLine> lines) {
  String two(int n) => n.toString().padLeft(2, '0');
  return lines.map((l) {
    final t = l.time!;
    final hundredths = t.inMilliseconds.remainder(1000) ~/ 10;
    return '[${two(t.inMinutes)}:${two(t.inSeconds.remainder(60))}.'
        '${two(hundredths)}]${l.text}';
  }).join('\n');
}

/// Indeks baris yang sedang dinyanyikan, atau -1 sebelum baris pertama.
int activeLine(List<LyricLine> lines, Duration position) {
  var active = -1;
  for (var i = 0; i < lines.length; i++) {
    final t = lines[i].time;
    if (t == null || t > position) break;
    active = i;
  }
  return active;
}

/// Memilih hasil pencarian LRCLIB yang durasinya paling dekat dengan lagu.
/// Hasil yang selisihnya lebih dari 10 detik dianggap versi lain.
String? pickLyrics(List<dynamic> results, Duration duration) {
  String? best;
  var bestScore = double.infinity;
  for (final r in results.whereType<Map<String, dynamic>>()) {
    final synced = r['syncedLyrics'] as String?;
    final plain = r['plainLyrics'] as String?;
    final hasSynced = synced != null && synced.trim().isNotEmpty;
    final text = hasSynced ? synced : plain;
    if (text == null || text.trim().isEmpty) continue;

    final seconds = (r['duration'] as num?)?.toDouble();
    final diff = seconds == null || duration == Duration.zero
        ? 10.0
        : (seconds - duration.inMilliseconds / 1000).abs();
    if (diff > 10) continue;

    // Lirik bersinkron diutamakan, asalkan durasinya masih cocok.
    final score = diff + (hasSynced ? 0 : 5);
    if (score < bestScore) {
      bestScore = score;
      best = text;
    }
  }
  return best;
}
