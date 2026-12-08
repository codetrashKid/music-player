import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:musik_player/chord_analyzer.dart';
import 'package:musik_player/chords.dart';

/// Lagu buatan: bass dan triad berharmonik di tiap ketukan, plus bunyi pukulan.
Int16List synth(
  List<(int, bool)> chords, {
  required int bpm,
  int beatsPerChord = 4,
  double detune = 0,
}) {
  final beat = (analysisSampleRate * 60 / bpm).round();
  final out = Int16List(chords.length * beatsPerChord * beat);
  final random = Random(1);
  for (var i = 0; i < out.length; i++) {
    final (root, minor) = chords[i ~/ (beat * beatsPerChord)];
    final t = i / analysisSampleRate;
    final inBeat = (i % beat) / analysisSampleRate;
    var value = 0.0;
    final notes = [36 + root, 60 + root, 60 + root + (minor ? 3 : 4), 67 + root];
    for (final note in notes) {
      final hz = 440 * pow(2, (note + detune - 69) / 12);
      for (var h = 1; h <= 4; h++) {
        value += sin(2 * pi * hz * h * t) / (h * h);
      }
    }
    value *= 0.12 * exp(-2 * inBeat);
    value += (random.nextDouble() * 2 - 1) * 0.3 * exp(-60 * inBeat);
    out[i] = (value.clamp(-1.0, 1.0) * 32767).round();
  }
  return out;
}

/// Chord yang tampil di tengah tiap blok chord.
List<String> heard(ChordSheet sheet, int count, Duration each) => [
      for (var i = 0; i < count; i++)
        sheet.label(sheet.indexAt(each * i + each * 0.5))
    ];

void main() {
  // C - G - Am - F, dua putaran.
  const song = [(0, false), (7, false), (9, true), (5, false)];

  test('analisis: chord, nada dasar, dan tempo lagu buatan', () {
    final sheet = analyzeChords(synth([...song, ...song], bpm: 120));
    expect(heard(sheet, 8, const Duration(seconds: 2)),
        ['C', 'G', 'Am', 'F', 'C', 'G', 'Am', 'F']);
    expect(sheet.keyName, 'C mayor');
    expect(sheet.bpm, inInclusiveRange(117, 123));
  });

  test('analisis: setelan nada yang meleset dan nada dasar lain', () {
    // Digeser dua semitone lalu disetel 35 sen lebih rendah: D - A - Bm - G.
    final sheet = analyzeChords(synth(
      [for (final (r, m) in [...song, ...song]) ((r + 2) % 12, m)],
      bpm: 96,
      detune: -0.35,
    ));
    expect(heard(sheet, 8, const Duration(milliseconds: 2500)),
        ['D', 'A', 'Bm', 'G', 'D', 'A', 'Bm', 'G']);
    expect(sheet.keyName, 'D mayor');
    expect(sheet.bpm, inInclusiveRange(93, 99));
  });

  test('analisis: hening tidak diberi chord, audio terlalu pendek kosong', () {
    final silent = analyzeChords(Int16List(analysisSampleRate * 10));
    expect(silent.segments.map((s) => s.chord), [noChord]);
    expect(silent.bpm, 0);
    expect(analyzeChords(Int16List(100)).segments, isEmpty);
  });

  test('transpose chord termasuk bass dan tambahan', () {
    expect(transposeChord('C', 2), 'D');
    expect(transposeChord('Bbm7', 2), 'Cm7');
    expect(transposeChord('D/F#', -2), 'C/E');
    expect(transposeChord('A', 1, flats: true), 'Bb');
    expect(transposeChord('B', 1), 'C');
    expect(transposeChord(noChord, 3), noChord);
  });

  test('lembar chord: transpose, koreksi, posisi, dan simpan', () {
    const sheet = ChordSheet(bpm: 100, keyRoot: 0, minor: false, segments: [
      ChordSegment(Duration.zero, Duration(seconds: 2), 'C'),
      ChordSegment(Duration(seconds: 2), Duration(seconds: 4), 'F'),
    ]);
    final up = sheet.withTranspose(3);
    expect(up.keyName, 'Eb mayor');
    expect(up.label(1), 'Ab');

    // Koreksi diketik dalam nada tampil, disimpan dalam nada asli.
    final fixed = up.withChord(1, 'Bb7');
    expect(fixed.segments[1].chord, 'G7');
    expect(fixed.label(1), 'Bb7');

    final loaded = ChordSheet.fromJson(fixed.toJson());
    expect(loaded.transpose, 3);
    expect(loaded.label(1), 'Bb7');
    expect(loaded.indexAt(const Duration(seconds: 2)), 1);
    expect(loaded.indexAt(const Duration(seconds: 4)), -1);
    expect(() => ChordSheet.fromJson('{}'), throwsFormatException);
    expect(() => ChordSheet.fromJson('[1]'), throwsFormatException);
  });
}
