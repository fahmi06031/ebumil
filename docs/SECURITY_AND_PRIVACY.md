# Security and Privacy

## Kontrol yang diterapkan

- Kata sandi baru menggunakan PBKDF2-HMAC-SHA256 dengan salt acak per akun dan 120.000 iterasi. Hash SHA-256 lama hanya diterima untuk migrasi sekali saat login berhasil, lalu langsung dinaikkan ke PBKDF2.
- Perbandingan hash dibuat konstan terhadap isi byte untuk mengurangi kebocoran timing sederhana.
- Lima login gagal memicu jeda akun selama dua menit. Pesan UI tidak mengungkap apakah email terdaftar.
- Sesi lokal dicatat pada tabel `sessions`, dapat dicabut, dan berakhir otomatis setelah periode tidak aktif. Default 30 menit dan admin dapat memilih 5–240 menit.
- Repository memvalidasi role dan assignment. Ibu hanya membaca data miliknya; bidan hanya mengakses ibu yang ditugaskan; Admin tidak memiliki method untuk mengubah pemeriksaan/keputusan medis. RLS dan trigger PostgreSQL juga menolak mutasi klinis dari sesi Admin.
- Data utama menggunakan soft delete, metadata pembuat/pengubah, timestamp, status aktif, dan versioning.
- Koreksi pemeriksaan membutuhkan alasan dan tidak menghapus histori audit.
- Audit tidak menyimpan kata sandi, isi chat, isi catatan medis, atau isi lengkap artikel.
- Notifikasi sistem tidak memuat detail medis sensitif.
- Backup memakai PBKDF2-HMAC-SHA256 150.000 iterasi dan AES-256-GCM. Restore memeriksa format, schema, checksum, dan authentication tag sebelum mengganti data aktif.
- Restore selalu membutuhkan konfirmasi UI. File backup/ekspor diberi peringatan data pribadi.

## Persetujuan dan hak pengguna

Registrasi mewajibkan persetujuan pemrosesan data lokal dan sinkronisasi backend ketika pengguna online. Halaman Keamanan & Privasi menjelaskan model local-first, notification preferences, quiet hours, timeout sesi, dan tombol ekspor data akun. Access token hanya disimpan dalam memori proses; refresh session server disimpan sebagai hash dan dicabut ketika akun diperbarui.

## Batas kepercayaan Supabase

Source Flutter hanya boleh memuat Supabase URL dan anon/publishable key karena keduanya memang merupakan konfigurasi klien yang tunduk pada Row Level Security. `service_role`, private key, database password, dan secret JWT dilarang berada di `lib/`, `web/`, `android/`, atau `ios/`. Jika Supabase digunakan, `service_role` hanya disuntikkan melalui secret manager ke Edge Function/backend dan tidak pernah dikirim dalam respons API, log, atau bundle aplikasi. Script `tool/check_no_client_secrets.ps1` memeriksa aturan ini secara otomatis.

## Model ancaman dan batasan

Versi skripsi menyimpan data pada SQLite perangkat atau IndexedDB browser. Enkripsi backup tidak sama dengan enkripsi database aktif. Perangkat yang telah dibuka/di-root atau profil browser yang dikuasai pihak lain masih dapat mengakses penyimpanan lokal. Untuk produksi diperlukan secure key storage, database-at-rest encryption, backend authorization, revocation terpusat, monitoring, dan kebijakan retensi formal.

Chat bukan layanan darurat. Aplikasi tidak membuat diagnosis, rekomendasi obat, prioritas rujukan, atau keputusan medis otomatis.
