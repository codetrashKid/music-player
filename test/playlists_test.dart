import 'package:flutter_test/flutter_test.dart';
import 'package:musik_player/playlists.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('playlist tersimpan dan bisa dimuat lagi', () async {
    final store = PlaylistStore();
    final p = await store.create('Santai');
    expect(await store.add(p, ['/a', '/b', '/a']), 2);
    await store.add(p, ['/c']);
    await store.move(p, '/c', '/a');
    await store.rename(p, 'Pagi');
    await store.toggleLike('/b');

    final loaded = PlaylistStore();
    await loaded.load();
    expect(loaded.playlists.single.name, 'Pagi');
    expect(loaded.playlists.single.paths, ['/c', '/a', '/b']);
    expect(loaded.isLiked('/b'), isTrue);

    await loaded.toggleLike('/b');
    await loaded.delete(loaded.playlists.single);
    await store.load();
    expect(store.playlists, isEmpty);
    expect(store.liked.paths, isEmpty);
  });

  test('data rusak tidak membuat gagal dan tetap disimpan', () async {
    SharedPreferences.setMockInitialValues({'playlists': 'bukan json'});
    final store = PlaylistStore();
    await store.load();
    expect(store.playlists, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('playlists_rusak'), 'bukan json');
  });
}
