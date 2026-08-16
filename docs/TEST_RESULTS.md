# Hasil Pengujian

Tanggal verifikasi terakhir: 9 Agustus 2026, Asia/Makassar.

## Hasil aktual

| Pemeriksaan | Hasil |
|---|---|
| `flutter analyze` | Lulus, tidak ada issue |
| Seluruh `flutter test` | 91 test lulus |
| `dart analyze` pada backend | Lulus, tidak ada issue |
| Seluruh test backend Dart | 8 test lulus |
| Build web release | Lulus, `build/web` dihasilkan |
| Dry-run kompatibilitas WebAssembly | Lulus dari proses build Flutter |
| Integrasi offline-online | 4 test lulus: dua perangkat, backoff, rollback cursor, tombstone |
| Chat fallback real-time | Test dua klien WebSocket lulus |
| Pemeriksaan source sinkronisasi | Lulus melalui `tool/check_sync_backend.ps1` |
| Kontrak RLS UUID isolation | Lulus statis, 67 assertion pgTAP terdeteksi |
| Eksekusi pgTAP RLS pada PostgreSQL cloud | 67/67 assertion lulus |
| Eksekusi pgTAP change log sinkronisasi | 9/9 assertion lulus |
| RLS/IDOR melalui REST menggunakan JWT nyata | 15/15 skenario lulus |
| Supabase Auth cloud | Login tiga role, role redirect, deaktivasi, dan token lama terblokir lulus |
| Edge Function sync cloud | Health, push/pull, cursor, idempotensi, dan mismatch UUID lulus |
| Supabase Realtime cloud | Event chat dua sesi diterima sekali tanpa reload |
| Supabase Storage cloud | Upload/hapus folder sendiri lulus; akses folder pengguna lain ditolak RLS |

Suite Flutter meliputi autentikasi online dan sesi offline tervalidasi, role
redirect, migrasi Drift hingga schema v20, CRUD dan audit Admin, batas assignment
Bidan, data medis append-only, janji, ANC, rujukan, postpartum, chat, outbox,
idempotensi, retry/backoff, konflik, tombstone, cursor, dan sinkronisasi dua
database perangkat melalui backend HTTP nyata. Empat test kontrak Supabase
memeriksa 14 pemetaan entitas, pembatasan chat Admin, waktu resmi server,
revisi pemeriksaan, dan listener Realtime.

Suite backend meliputi login, registrasi, otorisasi peran, push/pull, audit
pusat, CRUD akun Admin, penolakan non-Admin, dan chat WebSocket dua klien.
Backend memberikan waktu resmi pesan, melakukan deduplikasi berdasarkan
operation/client message ID, dan mengembalikan payload server ke cache Drift.

## Inspeksi browser

Build release dibuka melalui Chrome dari `http://127.0.0.1:8765`.

- Login Admin pada desktop berhasil dan dashboard, CRUD, banner data medis
  read-only, serta aktivitas Admin diperiksa.
- Login Bidan pada viewport 390x844 berhasil; daftar ibu, detail ibu, dan chat
  dapat dibuka tanpa overflow.
- Masalah loading chat berulang ditemukan saat inspeksi. Penyebabnya adalah
  pembuatan `Future` baru pada setiap rebuild dan query assignment yang
  mengasumsikan hanya satu row lokal. Future sekarang dicache, error state
  tersedia, cleanup listener tidak lagi membaca context yang sudah dilepas,
  dan query akses memakai existence/limit yang aman terhadap hasil sinkronisasi.
- Pesan unik dikirim dari UI browser, tersimpan lokal, disinkronkan ke backend,
  lalu tampil dengan status `SENT` tanpa reload manual.
- Pemeriksaan final tidak menghasilkan console error maupun page error.

Preview dan backend fallback sengaja tetap aktif setelah verifikasi:

- Web: `http://127.0.0.1:8765`
- Health backend: `http://127.0.0.1:8088/health`

## Verifikasi cloud

Deployment dilakukan melalui koneksi MCP OAuth ke proyek **SIP BUMIL**. Tujuh
belas migration diterapkan, seluruh 17 tabel publik memakai RLS, tiga Edge
Function berstatus aktif dengan verifikasi JWT, 12 tabel dimasukkan ke
publication Realtime, dan bucket profile-media bersifat privat.

Preview release cloud dibuka melalui Chrome. Login dan role redirect berhasil
untuk Ibu, Bidan, dan Admin. Setelah catch-up sync, assignment serta janji
muncul pada perangkat Bidan. Halaman Aktivitas Admin menampilkan event
administratif dan aktivitas pengguna yang berasal dari audit PostgreSQL.

Advisor tidak menemukan RLS yang hilang atau foreign key tanpa indeks. Temuan
informasi tersisa adalah indeks yang belum dipakai pada database baru dan
beberapa policy permisif per operasi/role. Advisor Auth masih memperingatkan
bahwa **Leaked Password Protection** belum diaktifkan; toggle ini tidak tersedia
melalui konektor MCP dan perlu diaktifkan pada Dashboard Auth sebelum produksi.
Pengiriman email reset/verifikasi melalui SMTP juga belum divalidasi. Tidak ada
service_role key atau secret asli di source Flutter.
