# Sinkronisasi offline-online

## Jalur aktif

Drift/SQLite tetap menjadi database kerja perangkat. Mutasi yang dapat
disinkronkan masuk ke `sync_queue` dengan UUID operasi, entity key, payload,
base version, jumlah percobaan, dan waktu retry. Ketika Supabase dikonfigurasi,
Flutter memakai Edge Function `sync`; tanpa konfigurasi Supabase aplikasi tetap
berjalan lokal dan backend Dart dapat dipakai untuk demonstrasi integration
test.

Edge Function selalu membutuhkan session JWT pengguna. Penulisan tabel domain
dilakukan melalui Supabase client milik pemanggil sehingga policy RLS dan
trigger klinis tetap berlaku. `service_role` hanya tersedia di runtime Edge
Function untuk ledger idempotensi, registrasi perangkat, resolusi foreign key,
dan pembacaan change log; key tersebut tidak berada di Flutter.

## Urutan sinkronisasi

1. Operasi `PROCESSING` yang tertinggal dipulihkan menjadi `PENDING`.
2. Snapshot lokal yang berubah masuk outbox dengan operation UUID stabil.
3. Maksimal 200 operasi dikirim. Server menyimpan hash dan hasil operasi.
4. UUID operasi yang sama dengan payload sama mengembalikan hasil lama.
5. UUID sama dengan payload berbeda ditolak sebagai `IDEMPOTENCY_MISMATCH`.
6. Base version berbeda menghasilkan `CONFLICT` tanpa menimpa data.
7. Error sementara menjadi `FAILED` dengan exponential backoff 2â€“64 detik.
8. Setelah delapan percobaan operasi menjadi `DEAD`; error otorisasi menjadi
   `REJECTED` dan tidak diulang tanpa perubahan pengguna.
9. Pull membaca `sync_change_log` berdasarkan cursor global. Setiap entity
   diperiksa lagi menggunakan RLS pemanggil sebelum masuk respons.
10. Satu halaman pull dan pembaruan cursor diterapkan dalam satu transaksi
    Drift. Jika satu perubahan gagal, seluruh halaman dan cursor di-rollback.

## Konflik dan penghapusan

Konflik menyimpan payload lokal, payload server, dan server version di
`sync_conflicts`. Layar penyelesaian menampilkan kedua payload per operasi.
Profil dan data medis tidak pernah memakai server-wins otomatis. Pengguna dapat
menerima versi server secara eksplisit; versi perangkat untuk pemeriksaan harus
dibuat sebagai revisi baru, bukan menimpa row lama. Soft delete dikirim sebagai operasi `DELETE`.
Saat ditarik perangkat lain, tombstone mengisi `deletedAt`, menonaktifkan row,
dan menyimpan versi tombstone agar perubahan lama tidak menghidupkan data lagi.

Audit tidak diterima dari payload klien. Audit resmi dibuat trigger/Edge
Function server dan masuk change log secara append-only agar Admin dapat melihat
aktivitas yang lolos kebijakan akses.

## Cakupan entitas dan Realtime

Kontrak push/pull mencakup `PROFILE`, `PREGNANCY`, `ASSIGNMENT`, `CHECKUP`,
`APPOINTMENT`, `ARTICLE`, `NOTIFICATION`, `CHAT_THREAD`, `CHAT_MESSAGE`, `ANC`,
`REFERRAL`, `POSTPARTUM`, `SETTING`, dan audit read-only. Event PostgreSQL untuk
chat, notifikasi, janji, pemeriksaan, ANC, rujukan, kehamilan, assignment, nifas,
dan edukasi memicu catch-up sync; hasilnya tetap ditulis ke Drift sebelum UI
membaca data.

Chat memakai thread unik ibu–bidan, `client_message_id` untuk deduplikasi,
pagination lokal, status `QUEUED/SENT/DELIVERED/READ/FAILED`, retry pesan gagal,
waktu `sent_at` dari server, notifikasi server, dan Broadcast/Presence privat
untuk typing/online. Subscription tunggal dibersihkan saat logout. Admin dapat
melihat audit metadata tindakan, tetapi policy terbaru tidak memberinya akses
ke thread atau isi pesan.

## Verifikasi

```powershell
powershell -ExecutionPolicy Bypass -File .\tool\check_sync_backend.ps1
& 'D:\flutter-sdk\bin\flutter.bat' test test\sync_integration_test.dart
```

Pengujian cloud membutuhkan `SUPABASE_URL`, publishable/anon key, deployment
migration, dan deployment Edge Function. Jangan menaruh `service_role` di
`.env` Flutter atau `--dart-define`.
