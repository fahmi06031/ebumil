# Test Plan

## Sasaran

Memverifikasi autentikasi, otorisasi role/assignment, migrasi, transaksi jadwal, CRUD, ANC, rujukan, audit, laporan, backup/restore, navigasi, persistence, responsivitas, dan build Android/Web.

## Lapisan pengujian

1. Unit validator: role, waktu layanan, status, kata sandi backup, dan alasan tindakan.
2. Repository: CRUD, soft delete, audit, authorization, ANC, rujukan, laporan, chat, notification preferences, postpartum.
3. Autentikasi: PBKDF2, salt, legacy upgrade, failed-attempt throttling, session revoke/timeout.
4. Database: create schema v3 dan migrasi nyata v2→v3 dengan data lama.
5. Portabilitas: backup encrypt/decrypt, password salah, schema/checksum, restore snapshot, JSON/CSV/PDF.
6. Widget/navigation: login, redirect GoRouter, shell ketiga role, CRUD admin, pusat layanan, layout 390×844 dan 1440×900.
7. Browser: SQLite WASM, refresh persistence, download file, file picker restore, page error, request failure.
8. Build: analyzer, seluruh test, web release, dan APK debug.

## Data dan keamanan

Semua data uji fiktif. Test tidak boleh mencetak password, isi medis, atau backup cleartext. Iterasi PBKDF2 pada test diturunkan melalui constructor injection hanya untuk kecepatan; runtime tetap 120.000/150.000 iterasi.

## Kriteria lulus

- `flutter analyze` tanpa issue.
- Seluruh automated test lulus tanpa dihapus.
- Build web dan APK selesai dengan exit code 0.
- Tidak ada overflow/page error/request failure pada ukuran browser yang diuji.
- Persistence tetap ada setelah reload pada profil browser yang sama.
