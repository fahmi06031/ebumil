# Supabase Auth sebagai autentikasi utama

Ketika `SUPABASE_URL` dan salah satu dari `SUPABASE_PUBLISHABLE_KEY` atau
`SUPABASE_ANON_KEY` diberikan saat build, aplikasi selalu mencoba Supabase Auth
lebih dahulu. Kredensial yang ditolak Supabase tidak pernah diteruskan ke login
lokal. Cache autentikasi lokal hanya menjadi fallback ketika Supabase tidak
terjangkau, sehingga akun yang pernah tersalin ke perangkat tetap bisa bekerja
secara offline.

Peran pengguna dibaca dari `public.profiles.role`, bukan dari metadata yang bisa
dikirim saat pendaftaran. Migration membuat profil `IBU_HAMIL` otomatis melalui
trigger setelah pengguna baru dibuat di `auth.users`. Perubahan peran menjadi
`BIDAN` atau `ADMIN` harus dilakukan oleh alur administratif server.

CRUD akun dari dashboard admin memanggil Edge Function `admin-users`. Function
memverifikasi access token pemanggil dan memastikan profilnya merupakan admin
aktif sebelum memakai Admin API. `SUPABASE_SERVICE_ROLE_KEY` hanya dibaca dari
environment Edge Function dan tidak pernah dikirim ke aplikasi Flutter.

## Reset password

Tombol **Lupa kata sandi?** memanggil `resetPasswordForEmail`. Pesan hasilnya
bersifat generik agar UI tidak mengungkap apakah suatu email terdaftar. Setelah
tautan diverifikasi Supabase, event `passwordRecovery` membuka halaman pembuatan
kata sandi baru. Aplikasi memanggil `updateUser`, menutup recovery session, lalu
meminta pengguna login kembali.

Tambahkan URL callback ke daftar Redirect URLs Supabase Auth. Nilainya dapat
ditentukan saat build:

```powershell
--dart-define=SUPABASE_PASSWORD_REDIRECT_URL=https://aplikasi.example/
```

Untuk pengembangan lokal, `.env.example` menggunakan
`http://127.0.0.1:8765/`, yang juga tercantum pada `supabase/config.toml`.

## Pemulihan sesi

Saat startup, aplikasi membaca sesi persisten dari `currentSession`. Token yang
kedaluwarsa diperbarui melalui `refreshSession`, lalu identitas divalidasi lagi
melalui `getUser` dan profil/peran aktif dimuat dari `public.profiles`. Jika
database Drift belum memiliki mirror akun tersebut, aplikasi membuat mirror
dengan credential acak yang tidak diketahui pengguna; mirror ini tidak membuka
akses login lokal tanpa autentikasi Supabase yang sah.

Auto-refresh token diaktifkan secara eksplisit melalui
`FlutterAuthClientOptions(autoRefreshToken: true)`. Selama aplikasi berjalan,
event `tokenRefreshed` memicu pemuatan ulang `public.profiles`, sehingga perubahan
nama, peran, deaktivasi, atau soft-delete tidak tertahan pada hak akses lama.
Kegagalan jaringan hanya menampilkan status tertunda; hasil refresh dengan profil
tidak valid menutup sesi dan meminta login ulang.

## Verifikasi email

Jika **Confirm email** diaktifkan pada Supabase Auth, hasil `signUp` tanpa sesi
ditandai sebagai menunggu verifikasi. Aplikasi tidak membuat sesi lokal pada
tahap ini. Pengguna dapat mengirim ulang email melalui `resend` dengan tipe
`signup`. Setelah callback menghasilkan event `signedIn` atau `userUpdated`
dengan `emailConfirmedAt`, aplikasi memuat profil aktif dan baru membuka sesi.

Redirect verifikasi dapat diatur melalui `SUPABASE_EMAIL_REDIRECT_URL` dan wajib
didaftarkan pada daftar Redirect URLs di dashboard Supabase. Pesan kirim ulang
dibuat generik agar tidak dapat digunakan untuk enumerasi akun.

## Role pendaftaran publik

Pendaftaran mandiri hanya membuat akun `IBU_HAMIL`. Form Flutter tidak memiliki
pilihan role dan `signUp` hanya mengirim nama. Trigger
`private.handle_new_auth_user()` mengabaikan metadata role dari klien dan menulis
`IBU_HAMIL` secara tetap. Migration
`202608080002_enforce_signup_role.sql` menerapkan ulang aturan ini secara
idempoten untuk database yang migration awalnya sudah pernah dijalankan.

Setelah signup tanpa konfirmasi email, aplikasi tetap memverifikasi hasil profil.
Jika server mengembalikan `BIDAN` atau `ADMIN`, sesi langsung ditutup, mirror
lokal tidak dibuat, dan percobaan dicatat sebagai aktivitas keamanan. Akun Bidan
dan Admin hanya dapat dibuat melalui operasi CRUD Admin yang terlindungi.

### Pembuatan akun istimewa oleh Admin

Akun `BIDAN` dan `ADMIN` tidak dapat dibuat dalam mode lokal tanpa server.
`AppState.adminCreateUser` terlebih dahulu memastikan aktor memiliki role
`ADMIN`, kemudian memanggil Edge Function `admin-users`. Fungsi tersebut memakai
`verify_jwt = true`, memverifikasi JWT kembali melalui `auth.getUser()`, dan
membaca profil pemanggil untuk memastikan role `ADMIN`, status aktif, serta tidak
soft-deleted.

`SUPABASE_SERVICE_ROLE_KEY` hanya dibaca dari environment Edge Function dan
dipakai setelah pemeriksaan pemanggil selesai. Kunci tersebut tidak pernah
dikirim atau disimpan di Flutter. Pembuatan Auth user dilakukan melalui
`auth.admin.createUser`; kegagalan pembaruan profil menghapus kembali Auth user
agar tidak meninggalkan akun parsial. Operasi juga menulis audit dengan request
ID. Detail exception internal dicatat pada log server tetapi respons klien dibuat
generik.

Backend Dart demonstrasi menerapkan aturan setara: endpoint `/api/v1/admin/users`
memerlukan token server dengan claim `ADMIN`, sedangkan endpoint registrasi
publik selalu mengabaikan role kiriman dan membuat `IBU_HAMIL`.

### Aktivasi akun lokal tanpa migrasi password

Dashboard Admin menyediakan aksi **Aktivasi online** untuk akun yang sebelumnya
hanya ada di Drift. Aksi ini mengirim nama, email, dan peran ke Edge Function;
interface Flutter tidak memiliki parameter hash password untuk operasi tersebut.
Edge Function memanggil `auth.admin.inviteUserByEmail`, menandai sumber aktivasi
sebagai `LOCAL_ACCOUNT`, memperbarui peran profil setelah trigger signup selesai,
dan mencatat `ACTIVATE_LOCAL_ACCOUNT` ke audit server.

Pengguna menetapkan password Supabase sendiri dari email undangan. Hash PBKDF2
lokal tidak dibaca, tidak dikirim, dan tidak digunakan untuk membuat kredensial
Supabase. Atur callback server melalui secret/environment
`SUPABASE_ACTIVATION_REDIRECT_URL`; URL tersebut harus berada dalam daftar
Redirect URLs Supabase. Pengiriman email nyata bergantung pada SMTP yang
dikonfigurasi pada proyek Supabase.

Jika email telah mempunyai akun Supabase, operasi mengembalikan konflik dan
Admin dapat menggunakan alur reset password. Tidak ada upaya menimpa akun cloud
atau menyalin password lokal secara otomatis.

### Batas akses data (RLS)

Migration `202608080003_harden_rls.sql` menambahkan policy restrictive yang
mensyaratkan profil aktif pada seluruh 16 tabel. Bidan hanya dapat membaca profil
dan data ibu dengan assignment aktif; ibu hanya membaca profil/data miliknya,
tidak dapat menulis data kehamilan atau hasil medis, dan hanya dapat mengubah
janji miliknya selama status lama dan baru tetap `PENDING`. Profil non-admin
hanya dapat mengubah `name` dan `phone`. Notifikasi ibu bersifat baca-saja, serta
thread dan pesan chat divalidasi terhadap partisipan dan assignment aktif.

## Kedaluwarsa sesi

Waktu `expiresAt` dari sesi Supabase ditampilkan terpisah dari timeout tidak
aktif lokal. SDK mencoba refresh sebelum access token kedaluwarsa. Event
`signedOut` membersihkan pengguna aktif, waktu expiry, timer,
koneksi real-time, transport sinkronisasi, dan token backend. Timeout tidak aktif
lokal menjalankan pembersihan yang sama serta menulis audit “Sesi berakhir”.

## Akun dinonaktifkan

`public.profiles.is_active = false` atau `deleted_at is not null` diperlakukan
sebagai penolakan akses, bukan gangguan jaringan. Login tidak boleh fallback ke
password lokal pada kondisi tersebut. Sesi yang sudah aktif juga ditutup ketika
revalidasi setelah refresh token mendeteksi profil nonaktif/hilang. Admin Edge
Function menonaktifkan profil sekaligus melakukan ban pada akun Auth; aplikasi
mencatat percobaan dan penutupan sesi pada audit lokal tanpa menyimpan password.

## Redirect berbasis peran

Setelah autentikasi dan pemuatan profil, router mengarahkan `IBU_HAMIL` ke
`/app/ibu`, `BIDAN` ke `/app/bidan`, dan `ADMIN` ke `/app/admin`. Route milik
peran lain tidak dapat dipakai untuk mempertahankan shell yang salah dan langsung
dikembalikan ke dashboard yang sah. Perubahan peran setelah refresh token juga
mereset tab aktif dan memicu redirect ulang. `/app` dipertahankan sebagai alias
kompatibilitas yang tidak merender dashboard sebelum perannya ditentukan.

## Loading dan error state

Bootstrap database, seed, pemulihan sesi, dan pembacaan profil dijalankan setelah
shell aplikasi tampil. Selama proses tersebut UI menampilkan indikator
`Menyiapkan SIP BUMIL...`. Kegagalan bootstrap tidak menghasilkan layar kosong:
pengguna mendapat pesan aman dan tombol `Coba Lagi`.

Login, pendaftaran, reset password, pembaruan password, serta kirim ulang
verifikasi menampilkan spinner dan menonaktifkan tombol selama request aktif.
Semua operasi memakai blok penyelesaian yang mengembalikan status loading pada
kondisi sukses maupun exception. Kesalahan ditampilkan dalam panel aksesibel
tanpa membocorkan stack trace atau detail internal layanan.

## Menjalankan Flutter

Nilai `.env` tidak dibundel otomatis ke Flutter. Berikan nilai publik melalui
`--dart-define`:

```powershell
flutter run -d chrome `
  --dart-define=SUPABASE_URL=https://PROJECT.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=PUBLIC_ANON_KEY
```

Publishable key baru juga didukung:

```powershell
flutter build web `
  --dart-define=SUPABASE_URL=https://PROJECT.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_xxx
```

Jangan gunakan `service_role` key pada salah satu perintah tersebut. Kunci itu
tidak boleh berada di Flutter, browser, APK, source control, maupun `.env`
klien. `.env` lokal telah diabaikan Git; `.env.example` hanya berisi nama
variabel dan nilai kosong.

## Mode tanpa konfigurasi

Jika kedua nilai publik belum tersedia, inisialisasi Supabase dinonaktifkan dan
aplikasi memakai autentikasi lokal. Ini disengaja agar pengembangan dan layanan
offline tetap dapat berjalan. UI menampilkan provider autentikasi dan transport
sinkronisasi secara terpisah.

## Sesi offline yang pernah tervalidasi

Jika Supabase sudah dikonfigurasi tetapi tidak terjangkau, fallback tidak memakai
semua akun SQLite secara otomatis. Akses offline hanya diberikan kepada akun yang
pernah menyelesaikan login dan pembacaan profil Supabase pada perangkat yang sama.
Drift menyimpan `online_validated_at` dan `offline_access_expires_at`; tidak ada
access token, refresh token, atau kata sandi mentah yang disalin ke kolom tersebut.

Grant offline berlaku tujuh hari sejak validasi cloud terakhir. Login offline
tetap memerlukan kata sandi yang cocok dengan hash PBKDF2 lokal. Sesi aktif dapat
dipulihkan tanpa login ulang selama belum melewati timeout sesi perangkat. Logout,
session expiration, dan penolakan akun mencabut sesi lokal. Kegagalan restore
karena tidak ada sesi, profil hilang, atau akun nonaktif tidak pernah dianggap
sebagai kondisi offline; fallback otomatis hanya berjalan jika penyebabnya adalah
kegagalan jaringan yang dikenali.

Dashboard menampilkan banner mode offline. Perubahan tetap disimpan local-first
dan menunggu transport sinkronisasi tersedia kembali.

## Verifikasi

- `test/supabase_auth_flow_test.dart` memverifikasi Supabase diprioritaskan,
  penolakan cloud tidak bisa dibypass, dan fallback hanya terjadi ketika layanan
  tidak tersedia.
- `test/loading_error_widget_test.dart` memverifikasi tombol loading terkunci,
  indikator proses tampil, pesan error terlihat, dan aksi retry tersedia.
- Pengujian autentikasi juga memastikan akun seed yang belum pernah divalidasi
  ditolak saat offline dan sesi tervalidasi dapat dipulihkan ketika jaringan putus.
- Pengujian terhadap proyek Supabase sungguhan membutuhkan Project URL dan
  publishable/anon key. Tanpa keduanya, jangan menganggap login jaringan telah
  teruji.
