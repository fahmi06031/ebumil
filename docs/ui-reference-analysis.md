# Analisis Referensi UI

## Ciri utama

Referensi memakai komposisi mobile yang ringan: area header berwarna sangat lembut, judul besar dengan kontras tinggi, kartu putih berlapis, serta area aksi yang mudah dijangkau. Banyak ruang kosong membuat informasi layanan kesehatan terasa tenang, modern, dan profesional. Referensi hanya menjadi acuan bahasa visual; konten dan identitasnya tidak digunakan.

## Palet

- Aksi utama: ungu `#6C4FF8`, gelap `#5136D8`, terang `#8B73FF`.
- Highlight: lavender `#EEE9FF` dan latar lavender `#F5F2FF`.
- Latar pendamping: biru abu `#EEF3FB`, pink lembut `#F8EEF7`, utama `#F8F8FC`.
- Surface: putih `#FFFFFF`; border `#E8E5EE`.
- Teks: utama `#15131A`, sekunder `#77727F`.
- Status: hijau `#3E8E59`, oranye `#E7A928`, merah `#C64D4D`, biru `#5579C6`.

## Bentuk komponen

Kartu memakai radius 22 dp, hero/shell 28 dp, input 16 dp, dan tombol/chip memakai bentuk pill. Tombol ikon berbentuk lingkaran putih berukuran minimum 48 dp. Avatar selalu berupa lingkaran dengan inisial, bukan foto palsu. Bottom navigation putih menggunakan indikator lavender.

## Tipografi

Font sistem sans-serif dipakai agar seluruh aset tetap lokal dan rendering konsisten. Hirarki: sapaan 36 sp dengan bobot normal, nama 36 sp tebal, judul halaman 28 sp tebal, judul bagian 21 sp, judul kartu 16 sp semi-tebal, body 15 sp, caption 12.5 sp. Tidak semua teks dibuat tebal.

## Spacing, radius, shadow, motion

Spacing menggunakan skala 4, 8, 12, 16, 20, 24, dan 32 dp. Radius 12, 16, 22, 28, dan pill. Shadow memiliki opacity rendah, blur 24–32, serta offset vertikal kecil. Transisi state memakai 180–240 ms dengan kurva ease-out.

## Pemetaan ke SIP BUMIL

- Dashboard ibu mengadaptasi header layar kiri, chip akses cepat, kartu informasi kehamilan, kartu janji temu, dan daftar pemeriksaan.
- Dashboard bidan memakai header dan statistik horizontal, grid akses cepat, serta daftar janji/pemeriksaan/konsultasi.
- Detail ibu dan form pemeriksaan mengadaptasi susunan hero dan kartu besar dari layar kanan.
- Login/registrasi memakai latar lavender-biru dan form putih membulat.
- Pemeriksaan, edukasi, notifikasi, serta chat memakai variasi kartu dan bubble yang konsisten.
- Admin menerjemahkan identitas yang sama ke NavigationRail/sidebar, statistik, pencarian, filter, tabel, dan dialog responsif.

## Perbedaan yang disengaja

Foto dokter, nama, harga, rating, lokasi fiktif, jarak, jam layanan, status online, serta latar gurun tidak digunakan. Pilihan appointment dinyatakan sebagai permintaan, bukan klaim slot tersedia. Tidak ada diagnosis, interpretasi medis, atau perhitungan risiko otomatis. Desktop ibu/bidan dipusatkan sebagai shell mobile tanpa frame perangkat; admin memakai area desktop penuh.
