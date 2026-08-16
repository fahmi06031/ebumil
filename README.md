# SIP BUMIL Wabula

SIP BUMIL adalah aplikasi Flutter local-first untuk pendampingan ibu hamil Desa Wabula. Aplikasi berjalan pada Android dan browser, memakai Drift/SQLite native serta SQLite WebAssembly. Saat dikonfigurasi, Supabase Auth, PostgreSQL, Edge Function, dan Realtime menjadi backend online; backend Dart/SQLite tetap tersedia sebagai harness demonstrasi dan integration test lokal.

## Fitur per role

- **Ibu hamil:** registrasi dan persetujuan data, dashboard, pemeriksaan read-only, timeline/jadwal ANC, checklist, catatan suplemen pribadi, janji temu, status rujukan, edukasi, notification center, chat real-time/offline, privasi, dan ekspor akun.
- **Bidan:** ibu assignment, input/koreksi pemeriksaan beralasan, jadwal/status ANC, tindak lanjut, kalender/antrean janji, reschedule, rujukan dan histori, chat/quick reply, laporan aktual, serta alur pascapersalinan.
- **Administrator:** CRUD/soft delete pengguna dan artikel, audit aktivitas, laporan ANC/rujukan, backup terenkripsi, restore, import demo, ekspor JSON/CSV/PDF, riwayat backup, dan konfigurasi timeout sesi. Admin tidak mengubah hasil pemeriksaan medis.

Tidak ada diagnosis, rekomendasi obat, skor risiko, prioritas rujukan, atau keputusan medis otomatis. Nilai risiko dan data klinis berasal dari input bidan.

## Teknologi

- Flutter 3.44.9 dan Dart 3.12.2.
- Riverpod sebagai root state container dengan adapter Provider untuk kompatibilitas layar lama.
- GoRouter untuk redirect autentikasi dan route utama.
- Drift schema v20: SQLite native Android dan SQLite WebAssembly/IndexedDB pada web, termasuk antrean sync, cursor, remote identity, konflik, grant sesi offline tervalidasi, serta metadata soft-delete assignment dan data master.
- Supabase Auth/PostgreSQL dengan RLS, Edge Function sync, change log append-only,
  idempotency hash, conflict versioning, dan Realtime.
- Backend Dart/Shelf dengan SQLite WAL, token HMAC-SHA256, change feed, dan
  WebSocket sebagai harness test lokal tanpa credential cloud.
- PBKDF2-HMAC-SHA256 untuk password; PBKDF2 + AES-256-GCM untuk backup.
- `file_picker`/`file_saver` untuk restore dan download lintas platform.
- `pdf` untuk laporan PDF lokal.

## Struktur utama

```text
lib/
  app/design_system/       palet, radius, tipografi, theme
  data/                    schema Drift dan repository local-first
  domain/repositories/     kontrak repository untuk backend masa depan
  services/                API backend, sync, real-time, backup/restore, ekspor
  state/                   AppState, timeout sesi
  ui/components/           komponen reusable
  ui/screens/              autentikasi dan layar tiga role
docs/                      keamanan, FHIR, test, UAT, screenshot
test/                      repository, widget, keamanan, backup, migrasi
web/                       SQLite WASM dan Drift worker
backend/                   server Dart, database pusat, API, WebSocket, test
supabase/                  config, migration PostgreSQL, seed, Edge Functions
docs/backend/              pemetaan Drift/PostgreSQL dan setup Supabase lokal
```

## Akun demo

Akun berikut hanya untuk mode demo/backend lokal. Akun cloud Supabase dibuat
terpisah dan credential pengujiannya disimpan hanya di file .env yang
diabaikan Git.

| Peran | Email | Kata sandi |
|---|---|---|
| Ibu Hamil | `ibu@sipbumil.id` | `demo123` |
| Bidan | `bidan@sipbumil.id` | `demo123` |
| Admin | `admin@sipbumil.id` | `demo123` |

## Menjalankan dari drive D

```powershell
$env:JAVA_HOME='D:\Android\jbr'
$env:PUB_CACHE='D:\DevCaches\pub-cache'
$env:GRADLE_USER_HOME='D:\DevCaches\gradle'
$env:TEMP='D:\DevCaches\tmp'
$env:TMP='D:\DevCaches\tmp'

& 'D:\flutter-sdk\bin\flutter.bat' pub get
& 'D:\flutter-sdk\bin\dart.bat' run build_runner build
powershell -ExecutionPolicy Bypass -File .\tool\run_backend.ps1
& 'D:\flutter-sdk\bin\flutter.bat' run -d chrome --dart-define=SIP_BACKEND_URL=http://127.0.0.1:8088
```

Android:

```powershell
& 'D:\flutter-sdk\bin\flutter.bat' run -d <android-device-id>
& 'D:\flutter-sdk\bin\flutter.bat' build apk --debug
```

Web membutuhkan `web/sqlite3.wasm` dan `web/drift_worker.js`; keduanya tersimpan di proyek.

Untuk menjalankan konfigurasi Supabase cloud yang sudah tersimpan di .env:

    .\tool\flutter_cloud.ps1 run-web

Build release cloud:

    .\tool\flutter_cloud.ps1 analyze
    .\tool\flutter_cloud.ps1 test
    .\tool\flutter_cloud.ps1 build-web

Smoke test Realtime dua sesi:

    & 'D:\flutter-sdk\bin\dart.bat' run .\tool\cloud_realtime_smoke.dart

## Backup dan restore

Masuk sebagai admin lalu buka **Pusat Layanan → Backup & Portabilitas**.

1. Isi kata sandi backup minimal delapan karakter.
2. Pilih **Buat Backup Terenkripsi** untuk menyimpan `.sipbackup`.
3. Untuk restore, masukkan kata sandi, pilih **Restore Backup**, baca konfirmasi, lalu pilih file.
4. Aplikasi memeriksa versi schema, checksum, dan authentication tag sebelum transaksi restore.

File backup/ekspor dapat mengandung data pribadi. Simpan di lokasi tepercaya dan jangan membagikan kata sandinya.

## Test dan build

```powershell
& 'D:\flutter-sdk\bin\dart.bat' format lib test
& 'D:\flutter-sdk\bin\flutter.bat' analyze
& 'D:\flutter-sdk\bin\flutter.bat' test
& 'D:\flutter-sdk\bin\flutter.bat' build web --release
& 'D:\flutter-sdk\bin\flutter.bat' build apk --debug
```

Hasil aktual dicatat di [TEST_RESULTS.md](docs/TEST_RESULTS.md) dan [verification.md](docs/verification.md). Matriks fitur lengkap tersedia di [FEATURE_MATRIX.md](docs/FEATURE_MATRIX.md).
Laporan deployment cloud ada di
[CLOUD_DEPLOYMENT_REPORT.md](docs/backend/CLOUD_DEPLOYMENT_REPORT.md).

## Backend dan mode offline

Setiap perangkat tetap memiliki SQLite sendiri dan dapat bekerja offline. Setelah
login Supabase, perubahan antrean dikirim ke Edge Function dan change feed yang
lolos RLS ditarik ke perangkat. Kegagalan memakai retry/backoff; konflik versi
tidak ditimpa diam-diam; soft delete disebarkan sebagai tombstone. Tanpa
credential Supabase, mode offline dan backend test lokal tetap dapat dipakai.
Detailnya ada di
[OFFLINE_ONLINE_SYNC.md](docs/backend/OFFLINE_ONLINE_SYNC.md). Pemetaan
[FHIR_MAPPING.md](docs/FHIR_MAPPING.md) tetap konseptual dan bukan klaim
integrasi SATUSEHAT.

## Desain dan dokumentasi

Referensi visual digunakan sebagai inspirasi gaya—ungu/lavender, kartu putih membulat, pill button, whitespace, dan tipografi bersih—tanpa menyalin foto atau kontennya. Seluruh aset runtime berada di proyek.

- [Security and Privacy](docs/SECURITY_AND_PRIVACY.md)
- [Test Plan](docs/TEST_PLAN.md)
- [Black Box Testing](docs/BLACK_BOX_TESTING.md)
- [UAT Guide](docs/UAT_GUIDE.md)
- [SUS Questionnaire](docs/SUS_QUESTIONNAIRE.md)
- Screenshot aktual: `docs/screenshots/`
