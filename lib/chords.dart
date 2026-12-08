import 'dart:convert';

const _sharps = [
  'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B' //
];
const _flats = [
  'C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B' //
];

/// Label untuk bagian tanpa chord (hening atau tidak jelas).
const noChord = 'N';

String noteName(int pitchClass, {bool flats = false}) =>
    (flats ? _flats : _sharps)[pitchClass % 12];

/// Menggeser chord sejauh [semitones], termasuk bass pada chord seperti D/F#.
/// Teks yang tidak diawali nama nada dibiarkan.
String transposeChord(String chord, int semitones, {bool flats = false}) {
  if (chord == noChord) return chord;
  return chord.split('/').map((part) {
    final match = RegExp(r'^([A-G])([#b]?)').firstMatch(part);
    if (match == null) return part;
    var pc = _sharps.indexOf(match[1]!);
    if (match[2] == '#') pc++;
    if (match[2] == 'b') pc--;
    return noteName((pc + semitones) % 12, flats: flats) +
        part.substring(match.end);
  }).join('/');
}

class ChordSegment {
  const ChordSegment(this.start, this.end, this.chord);

  final Duration start;
  final Duration end;
  final String chord;
}

class ChordSheet {
  const ChordSheet({
    required this.bpm,
    required this.keyRoot,
    required this.minor,
    required this.segments,
    this.transpose = 0,
  });

  final int bpm; // 0 jika tempo tidak terbaca.
  final int keyRoot; // 0 = C ... 11 = B.
  final bool minor;
  final List<ChordSegment> segments;
  final int transpose; // Pilihan pengguna, dalam semitone.

  /// Nada dasar sesudah transpose memakai tanda mol atau kres.
  bool get _useFlats {
    final root = (keyRoot + transpose) % 12;
    return (minor ? const {0, 2, 3, 5, 7, 10} : const {1, 3, 5, 8, 10})
        .contains(root);
  }

  String get keyName =>
      '${noteName((keyRoot + transpose) % 12, flats: _useFlats)}'
      '${minor ? ' minor' : ' mayor'}';

  /// Chord segmen ke-[index] sebagaimana ditampilkan.
  String label(int index) =>
      transposeChord(segments[index].chord, transpose, flats: _useFlats);

  /// Indeks segmen pada [position], atau -1 jika di luar semua segmen.
  int indexAt(Duration position) {
    var low = 0, high = segments.length - 1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (position < segments[mid].start) {
        high = mid - 1;
      } else if (position >= segments[mid].end) {
        low = mid + 1;
      } else {
        return mid;
      }
    }
    return -1;
  }

  ChordSheet withTranspose(int value) => _copy(transpose: value % 12);

  /// Mengganti chord segmen ke-[index]. [shown] ditulis dalam nada yang sedang
  /// tampil, lalu disimpan dalam nada asli.
  ChordSheet withChord(int index, String shown) {
    final old = segments[index];
    final list = List.of(segments);
    list[index] =
        ChordSegment(old.start, old.end, transposeChord(shown, -transpose));
    return _copy(segments: list);
  }

  ChordSheet _copy({List<ChordSegment>? segments, int? transpose}) =>
      ChordSheet(
        bpm: bpm,
        keyRoot: keyRoot,
        minor: minor,
        segments: segments ?? this.segments,
        transpose: transpose ?? this.transpose,
      );

  String toJson() => jsonEncode({
        'version': 1,
        'bpm': bpm,
        'keyRoot': keyRoot,
        'minor': minor,
        'transpose': transpose,
        'segments': [
          for (final s in segments)
            [s.start.inMilliseconds, s.end.inMilliseconds, s.chord]
        ],
      });

  /// Melempar FormatException jika isinya bukan lembar chord yang dikenal.
  factory ChordSheet.fromJson(String text) {
    try {
      final map = jsonDecode(text) as Map<String, dynamic>;
      if (map['version'] != 1) throw const FormatException('versi lain');
      return ChordSheet(
        bpm: map['bpm'] as int,
        keyRoot: map['keyRoot'] as int,
        minor: map['minor'] as bool,
        transpose: map['transpose'] as int,
        segments: [
          for (final s in map['segments'] as List)
            ChordSegment(Duration(milliseconds: s[0] as int),
                Duration(milliseconds: s[1] as int), s[2] as String)
        ],
      );
    } on TypeError {
      throw const FormatException('isi lembar chord rusak');
    }
  }
}
