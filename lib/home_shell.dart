import 'dart:async';

import 'package:flutter/material.dart';

import 'collection_page.dart';
import 'home_page.dart';
import 'library.dart';
import 'mini_player.dart';
import 'player_service.dart';
import 'playlist_dialogs.dart';
import 'search_page.dart';

/// Kerangka utama: tab Beranda, Cari, dan Koleksi dengan pemutar mini.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  StreamSubscription<void>? _errorSub;

  @override
  void initState() {
    super.initState();
    _errorSub = PlayerService.instance.errors.listen((_) {
      if (mounted) showMessage(context, 'Lagu tidak bisa diputar.');
    });
    Library.instance.load();
  }

  @override
  void dispose() {
    _errorSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: const [HomePage(), SearchPage(), CollectionPage()],
      ),
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        const MiniPlayer(safeBottom: false),
        NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Beranda',
            ),
            NavigationDestination(icon: Icon(Icons.search), label: 'Cari'),
            NavigationDestination(
              icon: Icon(Icons.library_music_outlined),
              selectedIcon: Icon(Icons.library_music),
              label: 'Koleksi Kamu',
            ),
          ],
        ),
      ]),
    );
  }
}
