import 'package:flutter_test/flutter_test.dart';
import 'package:musik_player/lyrics.dart';

void main() {
  test('LRC: info tag dilewati, waktu ganda dipecah dan diurutkan', () {
    final lines = parseLyrics(
        '﻿[ti:Contoh]\r\n[00:10.50][00:30]reff\r\n[00:20.05]bait\r\n');
    expect(lines.map((l) => l.text), ['reff', 'bait', 'reff']);
    expect(lines.map((l) => l.time!.inMilliseconds), [10500, 20050, 30000]);
  });

  test('LRC: offset positif memajukan lirik', () {
    final lines = parseLyrics('[offset:+500]\n[00:10.00]a');
    expect(lines.single.time, const Duration(milliseconds: 9500));
  });

  test('teks biasa tetap utuh tanpa waktu', () {
    final lines = parseLyrics('\n[Chorus]\nsatu\n\ndua\n\n');
    expect(lines.map((l) => l.text), ['[Chorus]', 'satu', '', 'dua']);
    expect(lines.every((l) => l.time == null), isTrue);
  });

  test('baris aktif mengikuti posisi', () {
    final lines = parseLyrics('[00:05.00]a\n[00:10.00]b');
    expect(activeLine(lines, const Duration(seconds: 1)), -1);
    expect(activeLine(lines, const Duration(seconds: 5)), 0);
    expect(activeLine(lines, const Duration(seconds: 60)), 1);
  });

  test('hasil online: durasi harus cocok, versi sinkron diutamakan', () {
    Map<String, dynamic> r(num duration, {String? synced, String? plain}) =>
        {'duration': duration, 'syncedLyrics': synced, 'plainLyrics': plain};
    const song = Duration(seconds: 200);

    expect(
        pickLyrics([r(200, plain: 'polos'), r(202, synced: 'sinkron')], song),
        'sinkron');
    expect(pickLyrics([r(300, synced: 'versi lain')], song), isNull);
    expect(pickLyrics([r(200)], song), isNull);
  });

  test('geser lirik: tag offset diperbarui, bisa dibalik', () {
    const raw = '[ti:x]\n[offset:+200]\n[00:10.00]a';
    const half = Duration(milliseconds: 500);
    final earlier = shiftLyrics(raw, half);
    expect(parseLyrics(earlier).single.time,
        const Duration(milliseconds: 9300));
    expect(parseLyrics(shiftLyrics(earlier, -half)).single.time,
        const Duration(milliseconds: 9800));
    expect('[offset:'.allMatches(earlier).length, 1);
  });

  test('hasil ketuk ditulis sebagai LRC yang bisa dibaca lagi', () {
    final lrc = toLrc(const [
      LyricLine(Duration(milliseconds: 1230), 'satu'),
      LyricLine(Duration(minutes: 2, seconds: 5), 'dua'),
    ]);
    expect(lrc, '[00:01.23]satu\n[02:05.00]dua');
    expect(parseLyrics(lrc).map((l) => l.text), ['satu', 'dua']);
  });
}
