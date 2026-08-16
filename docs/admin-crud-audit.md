# CRUD Admin dan Audit Aktivitas

Panel administrator menyediakan pengelolaan penuh untuk pengguna dan artikel. Pengguna dapat ditambah, dilihat, diperbarui, dicari, difilter berdasarkan peran, serta dihapus melalui dialog konfirmasi. Artikel dapat ditambah, dilihat, diperbarui, difilter, dan dihapus.

Halaman **Aktivitas Sistem** menampilkan jejak audit terbaru dan menyediakan pencarian serta filter kategori. Setiap entri berisi nama dan peran pelaku, kategori, aksi, deskripsi ringkas, dan waktu kejadian. Data disimpan lokal pada tabel Drift `activity_logs`, termasuk setelah data pengguna sumber dihapus.

Kategori yang dicatat mencakup autentikasi, pengguna, assignment, artikel, data
master, pengaturan, backup/import data, janji temu, pemeriksaan, konsultasi,
notifikasi, navigasi, dan sistem. Informasi rahasia, nilai data master, isi
artikel, password, atau catatan medis tidak disalin ke jejak audit. Audit server
mencatat actor, action, entity, request ID, dan bersifat append-only bagi sesi
aplikasi.

Aturan pengaman:

- akun yang sedang digunakan tidak dapat dihapus;
- peran akun yang sedang digunakan tidak dapat diganti;
- administrator terakhir tidak dapat dihapus atau diturunkan perannya;
- penghapusan pengguna meminta konfirmasi dan membersihkan data relasional terkait;
- pembaruan kata sandi bersifat opsional dan nilai aslinya tidak pernah disimpan di audit.
