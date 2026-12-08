import 'package:flutter/material.dart';

import 'home_page.dart';
import 'library.dart';
import 'song_tile.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cari'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SearchField(onChanged: (v) => setState(() => _query = v)),
          ),
        ),
      ),
      body: ListenableBuilder(
        listenable: Library.instance,
        builder: (context, _) {
          final results = searchSongs(Library.instance.songs, _query);
          return LibraryGate(
            child: results.isEmpty
                ? const Center(child: Text('Tidak ada lagu ditemukan.'))
                : ListView.builder(
                    itemCount: results.length,
                    itemBuilder: (_, i) => SongTile(queue: results, index: i),
                  ),
          );
        },
      ),
    );
  }
}

/// Kolom pencarian putih.
class SearchField extends StatelessWidget {
  const SearchField({super.key, required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      onChanged: onChanged,
      style: const TextStyle(color: Colors.black),
      cursorColor: Colors.black,
      decoration: InputDecoration(
        filled: true,
        fillColor: Colors.white,
        isDense: true,
        hintText: 'Cari judul atau artis',
        hintStyle: const TextStyle(color: Colors.black54),
        prefixIcon: const Icon(Icons.search, color: Colors.black87),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
