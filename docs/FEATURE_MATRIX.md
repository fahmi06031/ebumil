# Feature Matrix SIP BUMIL

Audit awal dilakukan pada 8 Agustus 2026 terhadap `pubspec.yaml`, seluruh `lib/`, skema Drift, repository, state, navigasi, UI, test, aset web, dan dokumentasi.

Status: **Selesai** = terhubung ke SQLite dan UI; **Sebagian** = tersedia dengan batasan yang dijelaskan; **Belum** = sengaja tidak diimplementasikan atau membutuhkan backend/perangkat.

## Fondasi

| Fitur | Status awal | Status akhir | Catatan |
|---|---|---|---|
| Flutter Android/Web | Selesai | Selesai | Build Android dan Web |
| Drift SQLite native/WebAssembly | Selesai | Selesai | Schema v20, migrasi lama teruji, metadata sync pada 14 entitas |
| Riverpod | Belum | Selesai | Root state menggunakan Riverpod; Provider menjadi adapter kompatibilitas UI lama |
| GoRouter | Belum | Selesai | Redirect autentikasi `/login`, `/register`, `/app` |
| Offline/local indicator | Belum | Selesai | Tampil pada pusat layanan |
| Local-first lintas perangkat | Sebagian | Selesai melalui backend Dart | Antrean, idempotency, cursor, konflik versi, dan test perangkat A ke B; transport Supabase belum diuji cloud |

## Ibu hamil

| Fitur | Status awal | Status akhir |
|---|---|---|
| Registrasi, login, profil | Selesai | Selesai |
| Persetujuan pemrosesan data | Belum | Selesai |
| Dashboard kehamilan | Selesai | Selesai |
| Riwayat pemeriksaan read-only | Selesai | Selesai + otorisasi repository |
| Janji temu | Selesai | Selesai + konflik slot, filter, kalender, pembatalan beralasan |
| Timeline/jadwal ANC | Belum | Selesai |
| Pengingat kunjungan | Belum | Selesai di notification center |
| Checklist pemeriksaan/persalinan | Belum | Selesai |
| Catatan konsumsi suplemen | Belum | Selesai, bukan rekomendasi medis |
| Informasi tanda bahaya | Belum | Selesai, edukatif + kontak layanan |
| Status rujukan dan PDF | Belum | Selesai |
| Chat lokal | Selesai | Local-first + pagination, receipt, unread, retry, deduplikasi, pesan sistem, typing/presence privat, dan peringatan darurat |
| Notification center | Selesai | Selesai + filter, baca satu/semua, preferensi, quiet hours |
| Ekspor data akun JSON | Belum | Selesai |

## Bidan

| Fitur | Status awal | Status akhir |
|---|---|---|
| Dashboard dan ibu dampingan | Selesai | Selesai + pembatasan assignment |
| Input pemeriksaan | Selesai | Selesai + riwayat seluruh ibu dampingan, koreksi beralasan, audit, dan validasi relasi kehamilan pada RLS |
| Jadwal/status ANC | Belum | Selesai + assignment aktif, tambah, jadwal ulang, perubahan status, notifikasi, audit, dan tanpa delete permanen |
| Daftar ANC terlewat | Belum | Selesai melalui filter status |
| Tugas tindak lanjut | Belum | Selesai pada repository/data; UI ringkas melalui pusat layanan |
| Rujukan dan histori status | Belum | Selesai + assignment aktif, edit draft, state machine, alasan pembatalan, notifikasi, pesan sistem, audit, dan tanpa delete permanen |
| Kalender/antrean janji | Sebagian | Selesai + hanya Bidan penerima ber-assignment aktif yang dapat memproses |
| Reschedule/pembatalan | Belum | Selesai + state machine status, alasan wajib, konflik slot, notifikasi, pesan sistem, dan audit |
| Quick reply dan jam layanan chat | Belum | Selesai + akses hanya peserta, assignment aktif Bidan, validasi baca/kirim/unread, dan identitas thread immutable |
| Laporan aktual + CSV/PDF | Belum | Selesai |
| Penyelesaian kehamilan/postpartum | Belum | Selesai |

## Administrator

| Fitur | Status awal | Status akhir |
|---|---|---|
| CRUD pengguna | Selesai | Selesai + soft delete, role guard, versioning |
| CRUD artikel | Selesai | Selesai + soft delete dan notifikasi |
| CRUD assignment | Belum | Selesai + validasi peran/kehamilan aktif, notifikasi, akhiri, soft delete, audit, dan histori immutable |
| CRUD data master | Belum | Selesai + tipe STRING/INTEGER/BOOLEAN/JSON, validasi nilai, versioning, soft delete, dan audit |
| Audit aktivitas | Selesai | Selesai + seluruh mutasi Admin, actor/action/entity, filter kategori, tanpa secret, dan append-only |
| Statistik ANC/rujukan | Belum | Selesai, read-only medis + guard repository, RLS, dan trigger anti-mutasi Admin |
| Laporan SQLite aktual | Belum | Selesai |
| Backup terenkripsi | Belum | Selesai, PBKDF2 + AES-256-GCM |
| Restore + validasi | Belum | Selesai, konfirmasi UI, versi, checksum, MAC |
| Ekspor JSON/CSV/PDF | Belum | Selesai |
| Riwayat backup | Belum | Selesai |
| Import/reset data demo | Belum | Selesai; reset hanya debug mode |
| Timeout sesi | Belum | Selesai, dapat dikonfigurasi 5–240 menit |

## Batasan jujur

| Fitur | Status | Alasan |
|---|---|---|
| Sinkronisasi antarperangkat | Selesai pada backend Dart | Diuji dengan dua database Drift terisolasi dan server HTTP nyata; deployment Supabase belum diuji |
| Chat real-time lintas perangkat | Siap source; fallback Dart teruji | Supabase Postgres Changes, Broadcast/Presence privat, catch-up Drift, dan cleanup listener sudah diimplementasikan; runtime cloud belum diuji |
| Supabase Auth, RLS, dan Edge Function | Siap source, belum deploy | Migration dan kontrol secret lulus pemeriksaan statis; memerlukan Project URL/key dan runtime Supabase untuk uji end-to-end |
| SATUSEHAT | Belum | Hanya pemetaan konseptual FHIR; bukan transaksi resmi |
| Push notification | Belum | Membutuhkan backend/push provider |
| Android system local notification | Belum | Notification center sudah lengkap; plugin OS ditunda agar build demo lintas platform tetap stabil |
| Lampiran medis chat | Belum | Tidak ditambahkan karena proteksi penyimpanan/akses belum memadai |
| Diagnosis, obat, skor risiko otomatis | Tidak dibuat | Sengaja dilarang; data medis berasal dari input bidan |
| Lokalisasi multi-bahasa penuh | Sebagian | Seluruh UI utama berbahasa Indonesia; ekstraksi semua string lama ke ARB masih tahap backend/produk berikutnya |
