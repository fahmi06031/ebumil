# UAT Guide

## Persiapan

Gunakan Chrome/Android test, data fiktif, dan akun demo. Jangan memasukkan identitas pasien nyata. Catat versi build, perangkat, browser, ukuran layar, waktu, dan penguji.

## Alur ibu hamil

1. Login sebagai ibu.
2. Periksa dashboard dan riwayat pemeriksaan yang read-only.
3. Buat janji pada waktu valid dan coba waktu bentrok.
4. Buka Pusat Layanan: ANC, checklist, catatan suplemen, rujukan, privasi.
5. Kirim chat dan pastikan peringatan bukan layanan darurat tampil.
6. Filter/baca notifikasi dan ekspor data akun.

## Alur bidan

1. Login sebagai bidan dan pastikan hanya ibu assignment terlihat.
2. Tambah pemeriksaan dan jadwal ANC.
3. Ubah status ANC; filter `TERLEWAT`.
4. Buat rujukan dengan prioritas manual dan ubah status.
5. Kelola janji, reschedule, dan penolakan beralasan.
6. Uji quick reply chat, laporan, CSV, PDF, dan alur postpartum.

## Alur admin

1. Login admin; lakukan CRUD pengguna, artikel, assignment, dan data master.
2. Pastikan aktivitas muncul pada audit.
3. Buka statistik ANC/rujukan tanpa kontrol edit medis.
4. Buat backup terenkripsi; coba restore dengan password salah lalu benar.
5. Periksa riwayat backup, ekspor laporan, timeout sesi, dan reset demo hanya pada debug build.

## Penerimaan

Setiap skenario diberi Lulus/Gagal, bukti screenshot, komentar, severity, dan langkah reproduksi. Gagal kritis mencakup kebocoran data lintas role, kehilangan data tanpa konfirmasi, backup cleartext, crash, atau diagnosis otomatis.
