# Verifikasi Akhir

Tanggal: 8 Agustus 2026, Asia/Makassar.

## Toolchain dan storage

- Flutter 3.44.9 / Dart 3.12.2 di `D:\flutter-sdk`.
- Android SDK/JBR di `D:\Android`.
- Gradle, Pub, dan temporary build cache berada di `D:\DevCaches`.
- Drift schema v3 membuka SQLite native pada Android dan `sqlite3.wasm` + `drift_worker.js` pada web.

## Hasil aktual

- `dart run build_runner build`: berhasil tanpa warning relasi Drift.
- `flutter analyze`: **No issues found**.
- `flutter test`: **13 tests passed**.
- `flutter build web --release`: berhasil; Wasm dry run berhasil.
- `flutter build apk --debug`: berhasil.
- Web: `build/web/`.
- APK: `build/app/outputs/flutter-apk/app-debug.apk`.

## Browser

Preview release dibuka di Chrome melalui `http://127.0.0.1:8765`. Tampilan diuji pada mobile 390×844 dan desktop 1440×900. Screenshot aktual berada di `docs/screenshots/final-v3/`.

Audit mencakup ketiga role, pusat layanan, ANC, rujukan, laporan, backup, chat, dan layar lama. Tidak ditemukan overflow pada screenshot yang diperiksa, page error, atau request failure. Bug reload awal pada pengecekan seed checklist ditemukan oleh audit, diperbaiki, diberi regression test, lalu reload diulang sampai lulus. Setelah reload pengguna wajib login ulang dan data IndexedDB tetap tersedia.

## Keamanan dan batasan

- Password runtime PBKDF2 bersalt; backup PBKDF2 + AES-256-GCM.
- Repository menerapkan role/assignment guard.
- Audit tidak menyimpan password, isi chat, atau catatan medis lengkap.
- Tidak ada backend, sinkronisasi antarperangkat, diagnosis otomatis, atau klaim integrasi SATUSEHAT.
- Android device integration test belum dijalankan karena tidak ada perangkat fisik yang tersedia.
- Gradle memberi warning kompatibilitas Built-in Kotlin masa depan dari plugin file picker/file saver; build sekarang berhasil.
