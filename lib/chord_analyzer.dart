/// Deteksi chord, nada dasar, dan tempo dari audio mono.
///
/// Alurnya: cari ketukan, hitung kekuatan 12 nada (chroma) di tiap ketukan,
/// cocokkan dengan pola chord mayor/minor, lalu haluskan urutannya (Viterbi).
library;

import 'dart:math';
import 'dart:typed_data';

import 'chords.dart';

const analysisSampleRate = 11025;

// Ketukan butuh ketelitian waktu, chroma butuh ketelitian frekuensi.
const _onsetSize = 1024, _onsetHop = 256;
const _chromaSize = 4096, _chromaHop = 1024;

ChordSheet analyzeChords(Int16List samples) {
  final seconds = samples.length / analysisSampleRate;
  if (samples.length < _chromaSize) {
    return const ChordSheet(bpm: 0, keyRoot: 0, minor: false, segments: []);
  }

  final onsets = _onsetEnvelope(samples);
  final period = _beatPeriod(onsets);
  final beats = period == null ? <double>[] : _trackBeats(onsets, period);

  var bpm = 0;
  if (beats.length > 4) {
    final gaps = [for (var i = 1; i < beats.length; i++) beats[i] - beats[i - 1]]
      ..sort();
    bpm = (60 / gaps[gaps.length ~/ 2]).round();
  }

  // Tanpa ketukan yang jelas, lagu dipotong tiap setengah detik.
  final edges = <double>[0];
  final inner = beats.length > 4
      ? beats
      : [for (var t = 0.5; t < seconds; t += 0.5) t];
  for (final t in inner) {
    if (t - edges.last > 0.2 && seconds - t > 0.2) edges.add(t);
  }
  edges.add(seconds);

  final frames = _chromaFrames(samples);
  final slices = _sliceChroma(frames, edges);
  final states = _viterbi(slices);

  final segments = <ChordSegment>[];
  Duration at(double s) => Duration(milliseconds: (s * 1000).round());
  var from = 0;
  for (var i = 1; i <= states.length; i++) {
    if (i < states.length && states[i] == states[from]) continue;
    segments.add(
        ChordSegment(at(edges[from]), at(edges[i]), _stateName(states[from])));
    from = i;
  }

  final key = _estimateKey(frames);
  return ChordSheet(
      bpm: bpm, keyRoot: key.$1, minor: key.$2, segments: segments);
}

// ---------------------------------------------------------------- FFT

class _Fft {
  _Fft(this.size)
      : window = Float64List(size),
        _cos = Float64List(size ~/ 2),
        _sin = Float64List(size ~/ 2),
        _re = Float64List(size),
        _im = Float64List(size) {
    for (var i = 0; i < size; i++) {
      window[i] = 0.5 - 0.5 * cos(2 * pi * i / size);
    }
    for (var i = 0; i < size ~/ 2; i++) {
      _cos[i] = cos(2 * pi * i / size);
      _sin[i] = -sin(2 * pi * i / size);
    }
  }

  final int size;
  final Float64List window, _cos, _sin, _re, _im;

  /// Mengisi [out] (size/2) dengan magnitudo spektrum mulai sampel [start].
  void magnitudes(Int16List samples, int start, Float64List out) {
    for (var i = 0; i < size; i++) {
      _re[i] = samples[start + i] / 32768 * window[i];
      _im[i] = 0;
    }
    for (var i = 1, j = 0; i < size; i++) {
      var bit = size >> 1;
      for (; j & bit != 0; bit >>= 1) {
        j ^= bit;
      }
      j ^= bit;
      if (i < j) {
        final t = _re[i];
        _re[i] = _re[j];
        _re[j] = t;
      }
    }
    for (var len = 2; len <= size; len <<= 1) {
      final half = len >> 1, step = size ~/ len;
      for (var i = 0; i < size; i += len) {
        for (var k = 0; k < half; k++) {
          final a = i + k, b = a + half;
          final wr = _cos[k * step], wi = _sin[k * step];
          final re = _re[b] * wr - _im[b] * wi;
          final im = _re[b] * wi + _im[b] * wr;
          _re[b] = _re[a] - re;
          _im[b] = _im[a] - im;
          _re[a] += re;
          _im[a] += im;
        }
      }
    }
    for (var i = 0; i < out.length; i++) {
      out[i] = sqrt(_re[i] * _re[i] + _im[i] * _im[i]);
    }
  }
}

// ---------------------------------------------------------------- Ketukan

/// Seberapa kuat "pukulan" baru di tiap potongan waktu (spectral flux),
/// dinormalkan terhadap simpangan bakunya.
Float64List _onsetEnvelope(Int16List samples) {
  final fft = _Fft(_onsetSize);
  final count = (samples.length - _onsetSize) ~/ _onsetHop + 1;
  final flux = Float64List(count);
  var previous = Float64List(_onsetSize ~/ 2);
  var current = Float64List(_onsetSize ~/ 2);
  for (var f = 0; f < count; f++) {
    fft.magnitudes(samples, f * _onsetHop, current);
    var sum = 0.0;
    for (var i = 0; i < current.length; i++) {
      current[i] = log(1 + 100 * current[i]);
      final rise = current[i] - previous[i];
      if (f > 0 && rise > 0) sum += rise;
    }
    flux[f] = sum;
    final t = previous;
    previous = current;
    current = t;
  }

  // Buang rata-rata lokal supaya bagian keras tidak mendominasi.
  final out = Float64List(count);
  const reach = 20;
  var window = 0.0, low = 0, high = 0;
  for (var f = 0; f < count; f++) {
    while (high < min(count, f + reach + 1)) {
      window += flux[high++];
    }
    while (low < f - reach) {
      window -= flux[low++];
    }
    out[f] = max(0, flux[f] - window / (high - low));
  }
  var squares = 0.0;
  for (final v in out) {
    squares += v * v;
  }
  final deviation = sqrt(squares / count);
  if (deviation > 1e-9) {
    for (var f = 0; f < count; f++) {
      out[f] /= deviation;
    }
  }
  return out;
}

/// Jarak antar ketukan dalam satuan frame, dicari antara 60 dan 200 BPM.
double? _beatPeriod(Float64List onsets) {
  const fps = analysisSampleRate / _onsetHop;
  final first = (fps * 60 / 200).floor(), last = (fps * 60 / 60).ceil();
  if (onsets.length < last * 4) return null;
  final score = Float64List(last + 2);
  var best = -1;
  for (var lag = first - 1; lag <= last + 1; lag++) {
    var sum = 0.0;
    for (var i = lag; i < onsets.length; i++) {
      sum += onsets[i] * onsets[i - lag];
    }
    // Tempo sekitar 110 BPM diutamakan, supaya tidak mudah jadi dua kalinya.
    final octaves = log(fps * 60 / lag / 110) / ln2;
    score[lag] =
        sum / (onsets.length - lag) * exp(-0.5 * pow(octaves / 0.9, 2));
    if (lag >= first && lag <= last && (best < 0 || score[lag] > score[best])) {
      best = lag;
    }
  }
  if (score[best] <= 0) return null;
  final a = score[best - 1], b = score[best], c = score[best + 1];
  final curve = a - 2 * b + c;
  final shift = curve < 0 ? (0.5 * (a - c) / curve).clamp(-0.5, 0.5) : 0.0;
  return best + shift;
}

/// Posisi ketukan (detik) yang pas dengan onset dan berjarak teratur
/// (pemrograman dinamis, cara Ellis).
List<double> _trackBeats(Float64List onsets, double period) {
  final total = Float64List(onsets.length);
  final from = List<int>.filled(onsets.length, -1);
  for (var t = 0; t < onsets.length; t++) {
    var best = 0.0, link = -1;
    final start = max(0, t - (period * 2).round());
    for (var p = start; p <= t - (period / 2).round(); p++) {
      final off = log((t - p) / period);
      final value = total[p] - 100 * off * off;
      if (link < 0 || value > best) {
        best = value;
        link = p;
      }
    }
    total[t] = onsets[t] + max(0, best);
    from[t] = best > 0 ? link : -1;
  }
  var end = onsets.length - 1;
  for (var t = max(0, end - period.round()); t < onsets.length; t++) {
    if (total[t] > total[end]) end = t;
  }
  final beats = <double>[];
  for (var t = end; t >= 0; t = from[t]) {
    beats.add((t * _onsetHop + _onsetSize / 2) / analysisSampleRate);
  }
  return beats.reversed.toList();
}

// ---------------------------------------------------------------- Chroma

class _Frame {
  _Frame(this.energy);

  final double energy;
  final chroma = Float64List(12);
  final bass = Float64List(12);
}

List<_Frame> _chromaFrames(Int16List samples) {
  final fft = _Fft(_chromaSize);
  final magnitude = Float64List(_chromaSize ~/ 2);
  const binHz = analysisSampleRate / _chromaSize;
  final lowBin = (55 / binHz).floor(), highBin = (2000 / binHz).ceil();
  final count = (samples.length - _chromaSize) ~/ _chromaHop + 1;

  final frames = <_Frame>[];
  final peaks = <List<(double, double)>>[]; // (nada MIDI, bobot) tiap frame.
  var offsetX = 0.0, offsetY = 0.0; // Untuk menaksir setelan nada lagu.
  for (var f = 0; f < count; f++) {
    fft.magnitudes(samples, f * _chromaHop, magnitude);
    var energy = 0.0, loudest = 0.0;
    for (var i = lowBin; i < highBin; i++) {
      energy += magnitude[i] * magnitude[i];
      loudest = max(loudest, magnitude[i]);
    }
    final found = <(double, double)>[];
    for (var i = lowBin; i < highBin; i++) {
      final b = magnitude[i];
      if (b < loudest * 0.02 ||
          b <= magnitude[i - 1] ||
          b < magnitude[i + 1]) {
        continue;
      }
      final a = log(magnitude[i - 1] + 1e-12), c = log(magnitude[i + 1] + 1e-12);
      final curve = a - 2 * log(b) + c;
      final shift = curve < 0 ? 0.5 * (a - c) / curve : 0.0;
      final midi = 69 + 12 * log((i + shift) * binHz / 440) / ln2;
      final weight = sqrt(b);
      found.add((midi, weight));
      offsetX += weight * cos(2 * pi * midi);
      offsetY += weight * sin(2 * pi * midi);
    }
    peaks.add(found);
    frames.add(_Frame(sqrt(energy)));
  }

  final tuning = atan2(offsetY, offsetX) / (2 * pi);
  for (var f = 0; f < count; f++) {
    for (final (midi, weight) in peaks[f]) {
      final tuned = midi - tuning;
      final note = tuned.round();
      final value = weight * (1 - (tuned - note).abs());
      // Nada tinggi lebih banyak berisi harmonik, jadi bobotnya dikurangi.
      frames[f].chroma[note % 12] += value * (note > 72 ? 0.5 : 1);
      if (note < 55) frames[f].bass[note % 12] += value;
    }
  }
  return frames;
}

class _Slice {
  final chroma = Float64List(12);
  final bass = Float64List(12);
  double energy = 0;
}

/// Rata-rata chroma di antara dua tepi ketukan yang berurutan.
List<_Slice> _sliceChroma(List<_Frame> frames, List<double> edges) {
  double center(int f) =>
      (f * _chromaHop + _chromaSize / 2) / analysisSampleRate;

  final slices = <_Slice>[];
  var f = 0;
  for (var i = 0; i + 1 < edges.length; i++) {
    final slice = _Slice();
    while (f < frames.length - 1 && center(f) < edges[i]) {
      f++;
    }
    var n = 0;
    for (var g = f;
        g < frames.length && (n == 0 || center(g) < edges[i + 1]);
        g++, n++) {
      for (var k = 0; k < 12; k++) {
        slice.chroma[k] += frames[g].chroma[k];
        slice.bass[k] += frames[g].bass[k];
      }
      slice.energy += frames[g].energy;
    }
    slice.energy /= n;
    slices.add(slice);
  }
  return slices;
}

// ---------------------------------------------------------------- Chord

// Status 0-11 mayor, 12-23 minor, 24 tanpa chord.
const _states = 25, _none = 24;

String _stateName(int state) => state == _none
    ? noChord
    : '${noteName(state % 12)}${state >= 12 ? 'm' : ''}';

Float64List _scores(_Slice slice, double quiet) {
  final scores = Float64List(_states);
  var norm = 0.0, bassTop = 0.0;
  for (var k = 0; k < 12; k++) {
    norm += slice.chroma[k] * slice.chroma[k];
    bassTop = max(bassTop, slice.bass[k]);
  }
  if (slice.energy <= quiet || norm == 0) {
    scores[_none] = 1;
    return scores;
  }
  norm = sqrt(norm);
  for (var state = 0; state < _none; state++) {
    final root = state % 12;
    final third = (root + (state < 12 ? 4 : 3)) % 12;
    final fifth = (root + 7) % 12;
    final match =
        (slice.chroma[root] + slice.chroma[third] + slice.chroma[fifth]) /
            (norm * sqrt(3));
    final bass = bassTop == 0 ? 0.0 : slice.bass[root] / bassTop;
    scores[state] = match + 0.1 * bass;
  }
  // Chroma yang rata (hanya drum atau derau) bernilai sekitar 0,5.
  scores[_none] = 0.6;
  return scores;
}

/// Urutan chord terbaik, dengan penalti untuk tiap pergantian supaya hasilnya
/// tidak berkedip-kedip.
List<int> _viterbi(List<_Slice> slices) {
  const weight = 12.0, change = 1.2;
  final energies = [for (final s in slices) s.energy]..sort();
  final quiet = energies[(energies.length * 0.9).floor()] * 0.03;

  var total = Float64List(_states);
  final links = <Int8List>[];
  for (final slice in slices) {
    final scores = _scores(slice, quiet);
    var top = 0;
    for (var s = 1; s < _states; s++) {
      if (total[s] > total[top]) top = s;
    }
    final next = Float64List(_states);
    final link = Int8List(_states);
    for (var s = 0; s < _states; s++) {
      final stay = total[s] >= total[top] - change;
      link[s] = stay ? s : top;
      next[s] = (stay ? total[s] : total[top] - change) + weight * scores[s];
    }
    total = next;
    links.add(link);
  }

  var state = 0;
  for (var s = 1; s < _states; s++) {
    if (total[s] > total[state]) state = s;
  }
  final path = List<int>.filled(slices.length, state);
  for (var i = slices.length - 1; i > 0; i--) {
    state = links[i][state];
    path[i - 1] = state;
  }
  return path;
}

// ---------------------------------------------------------------- Nada dasar

// Profil Krumhansl-Kessler, dimulai dari nada dasarnya.
const _majorProfile = [
  6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88 //
];
const _minorProfile = [
  6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17 //
];

(int, bool) _estimateKey(List<_Frame> frames) {
  final total = Float64List(12);
  for (final f in frames) {
    for (var k = 0; k < 12; k++) {
      total[k] += f.chroma[k];
    }
  }
  var best = (0, false);
  var bestScore = double.negativeInfinity;
  for (final minor in [false, true]) {
    final profile = minor ? _minorProfile : _majorProfile;
    for (var root = 0; root < 12; root++) {
      final score = _correlation(
          [for (var k = 0; k < 12; k++) total[(root + k) % 12]], profile);
      if (score > bestScore) {
        bestScore = score;
        best = (root, minor);
      }
    }
  }
  return best;
}

double _correlation(List<double> a, List<double> b) {
  final meanA = a.reduce((x, y) => x + y) / a.length;
  final meanB = b.reduce((x, y) => x + y) / b.length;
  var ab = 0.0, aa = 0.0, bb = 0.0;
  for (var i = 0; i < a.length; i++) {
    ab += (a[i] - meanA) * (b[i] - meanB);
    aa += (a[i] - meanA) * (a[i] - meanA);
    bb += (b[i] - meanB) * (b[i] - meanB);
  }
  return aa == 0 ? 0 : ab / sqrt(aa * bb);
}
