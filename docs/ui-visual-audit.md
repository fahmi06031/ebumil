# Audit Visual

- [x] Background lembut.
- [x] Header mempunyai hierarki jelas.
- [x] Tombol utama berbentuk pill.
- [x] Tombol ikon berbentuk lingkaran.
- [x] Card mempunyai radius konsisten.
- [x] Shadow tidak berlebihan.
- [x] Chip aktif menggunakan ungu.
- [x] Avatar berbentuk lingkaran.
- [x] Spacing konsisten.
- [x] Tidak ada overflow pada ukuran preview yang diuji.
- [x] Tidak ada konten gambar referensi yang disalin.
- [x] Semua tombol berfungsi sesuai alurnya.
- [x] Tampilan ibu dan bidan konsisten.
- [x] Admin tetap satu identitas visual.
- [x] CRUD pengguna mempunyai aksi tambah, ubah, hapus, validasi, dan konfirmasi yang jelas.
- [x] Aktivitas sistem mudah dicari dan difilter tanpa overflow pada desktop.
- [x] Mobile shell terlihat baik di browser.

## Hasil perbandingan

Inspeksi membandingkan kelembutan palet, whitespace, bentuk pill, tombol lingkaran, radius kartu, shadow, hirarki tipografi, dan keterbacaan—bukan kesamaan konten atau foto. Aplikasi mempertahankan identitas layanan ibu hamil Desa Wabula, memakai inisial lokal, dan tidak memuat aset eksternal saat runtime.

Ukuran yang diperiksa: mobile 390×844 dan desktop 1440×900. Screenshot final berada di `docs/screenshots/final/`; salinan referensi berada di `docs/references/ui_reference.jpg`.

Pemeriksaan runtime terbaru juga mencakup `admin_dashboard_runtime.png`, `admin_users_crud_runtime.png`, dan `admin_activity_runtime.png` pada build web release. Tidak ditemukan page error maupun request yang gagal.

Versi schema v3 diperiksa ulang pada 390×844 dan 1440×900. Bukti terbaru berada di `docs/screenshots/final-v3/`, mencakup login, ketiga dashboard, pemeriksaan, janji, edukasi, chat, profil, ANC, rujukan, laporan, backup, serta dashboard setelah reload/persistence.
