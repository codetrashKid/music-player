import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musik_player/chord_service.dart';
import 'package:on_audio_query/on_audio_query.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('analyze selesai dan tidak lagi tercatat berjalan', () async {
    final dir = await Directory.systemTemp.createTemp('chord_test');
    addTearDown(() => dir.delete(recursive: true));
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => dir.path,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('musik_player/decoder'),
      (call) async {
        final output = (call.arguments as Map)['output'] as String;
        await File(output).writeAsBytes(Uint8List(2048));
        return null;
      },
    );

    final song = SongModel({'_id': 1, '_data': 'lagu.mp3'});
    final service = ChordService.instance;
    await service.analyze(song).timeout(const Duration(seconds: 10));

    expect(service.running(song), isNull);
    expect(await service.load(song), isNotNull);
  });
}
