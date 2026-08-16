# Black Box Testing

| ID | Aktor | Skenario | Input/Aksi | Hasil yang diharapkan |
|---|---|---|---|---|
| BB-01 | Semua | Login valid | Akun demo + `demo123` | Masuk ke shell role yang benar |
| BB-02 | Semua | Login berulang gagal | Password salah 5× | Akun dijeda sementara tanpa membocorkan detail |
| BB-03 | Ibu | Akses pemeriksaan akun lain | Manipulasi mother ID | Repository menolak |
| BB-04 | Bidan | Input ibu tanpa assignment | Pilih ibu tidak ditugaskan | Repository menolak |
| BB-05 | Ibu | Janji bentrok | Waktu sama pada bidan sama | Transaksi gagal tanpa record ganda |
| BB-06 | Bidan | Tolak/batalkan | Alasan kosong | Validasi menolak |
| BB-07 | Bidan | Buat ANC | Ibu assignment + waktu valid | Jadwal dan audit tersimpan |
| BB-08 | Bidan | Buat rujukan | Fasilitas, alasan, prioritas manual | Draft dan event tersimpan |
| BB-09 | Ibu | Lihat rujukan | Buka pusat layanan | Hanya rujukan sendiri terlihat |
| BB-10 | Admin | Ubah data medis | Mencari kontrol edit pemeriksaan | Tidak tersedia/ditolak repository |
| BB-11 | Admin | Backup | Password ≥8 | File terenkripsi dan history tercatat |
| BB-12 | Admin | Restore sandi salah | File valid + password salah | Tidak ada data diganti |
| BB-13 | Admin | Restore benar | Konfirmasi + file kompatibel | Snapshot mengganti data dalam transaksi |
| BB-14 | Bidan/Admin | Laporan | Buka laporan | Angka sesuai query SQLite, bukan hardcoded |
| BB-15 | Semua | Reload browser | Refresh profil yang sama | Data IndexedDB tetap tersedia, login ulang diperlukan |
| BB-16 | Semua | Text scale/layout | Mobile dan desktop | Tidak overflow, kontrol tetap dapat disentuh |

BB-01 sampai BB-14 memiliki cakupan automated test/repository/widget. BB-15 dan BB-16 diperiksa pada browser release saat verifikasi visual.
