# BirevAy Music App (offline, Android)

Pemutar musik untuk lagu lokal di perangkat.

## Fitur
- Layar pembuka 5 detik.
- Tampilan gelap dengan tab Beranda, Cari, dan Koleksi Kamu.
- Playlist buatan sendiri (tambah, urutkan, ganti nama, hapus) dan Lagu yang
  Disukai.
- Pilih folder sumber musik (ikon folder di Beranda).
- Sampul diambil dari metadata file, dengan cadangan dari MediaStore.
- Lirik: dari tag file, file `.lrc`/`.txt` unggahan sendiri, atau dicari di
  [LRCLIB](https://lrclib.net). Pencarian online hanya berjalan saat tombolnya
  ditekan, dan mengirim judul serta artis lagu ke layanan tersebut.
- Lirik yang meleset bisa digeser per 0,5 detik; lirik tanpa waktu bisa
  disamakan dengan lagu dengan mengetuk tiap baris saat dinyanyikan.

- Chord: perkiraan chord (mayor/minor), nada dasar, dan tempo dari audio lagu,
  dihitung di perangkat. Chord berjalan mengikuti lagu, bisa ditranspose, dan
  bisa dikoreksi dengan menahan chord-nya. Hasilnya perkiraan dan bisa keliru.

## Menjalankan
```
flutter pub get
flutter run
```

## Release APK
Setiap push ke `main` (selain perubahan file `.md`) menjalankan GitHub Actions
`.github/workflows/release.yml`. APK-nya muncul di halaman **Releases** dengan
tag `v<versi>-build.<nomor>`. Versi diambil dari `pubspec.yaml`.

## Kunci tanda tangan (disarankan)
Tanpa kunci sendiri, APK ditandatangani dengan kunci debug yang berbeda di tiap
build GitHub, sehingga APK baru tidak bisa dipasang menimpa yang lama.

1. Buat keystore sekali saja dan simpan baik-baik, jangan di-commit:
   ```
   keytool -genkeypair -v -keystore release.jks -alias musik -keyalg RSA -keysize 2048 -validity 10000
   ```
2. Ubah ke base64 (Git Bash): `base64 -w0 release.jks > release.b64`
3. Di GitHub: **Settings > Secrets and variables > Actions**, tambahkan
   `KEYSTORE_BASE64` (isi `release.b64`), `KEYSTORE_PASSWORD`, `KEY_ALIAS`
   (`musik`), dan `KEY_PASSWORD`.

## Catatan plugin
`packages/on_audio_query_android` adalah salinan `on_audio_query_android` 1.1.0
(lisensi BSD-3) yang konfigurasi Gradle-nya disesuaikan agar bisa di-build.
