# Struktur Supabase SIP BUMIL

## Pemetaan Drift ke PostgreSQL

| Drift lokal | PostgreSQL Supabase | Kunci relasi utama |
|---|---|---|
| `users` | `profiles` | `profiles.id = auth.users.id`; referensi lokal berbasis integer dipetakan melalui remote identity UUID |
| `pregnancies` | `pregnancy_profiles` | `mother_id → profiles.id` |
| `pregnancy_assignments` | `pregnancy_assignments` | `pregnancy_id`, `midwife_id` |
| `checkups` | `checkups` | `pregnancy_id`, `mother_id`, `midwife_id` |
| `appointments` | `appointments` | `mother_id`, `midwife_id`, `rescheduled_from_id` |
| `articles` | `education_articles` | UUID artikel |
| `notifications` | `notifications` | `user_id → profiles.id` |
| `chat_threads` | `chat_threads` | pasangan `mother_id` dan `midwife_id` |
| `messages` | `chat_messages` | `thread_id`, `sender_id`, `receiver_id` |
| `anc_schedules` | `anc_schedules` | kehamilan, ibu, dan bidan |
| `referrals` | `referrals` | ibu dan bidan |
| `postpartum_follow_ups` | `postpartum_followups` | kehamilan, ibu, dan bidan |
| `activity_logs` | `audit_logs` | actor UUID dan entity UUID |
| remote device state | `user_devices` | pengguna + stable device identifier |
| `sync_queue` | `sync_operations` | operation UUID sebagai idempotency key |
| `app_settings` | `app_settings` | key unik |

Tabel lokal lain seperti checklist, suplemen, follow-up task, notification preferences, appointment event, referral event, session, dan backup history tetap menjadi read model/perangkat sampai migration server khusus ditambahkan. Tidak ada klaim bahwa tabel tersebut sudah tersinkronisasi ke Supabase.

Kolom `users.online_validated_at` dan `users.offline_access_expires_at` adalah
metadata keamanan lokal untuk grant offline. Keduanya tidak dipetakan ke
`profiles`, tidak ikut memberi otorisasi server, dan hanya diperbarui setelah
profil Supabase berhasil diverifikasi.

## Aturan tipe

- Primary key server menggunakan UUID; tabel Drift tetap memakai integer lokal agar migrasi aplikasi lama aman.
- `RemoteIdentities.entityKey` menyimpan UUID server dan menghubungkannya dengan integer lokal.
- Waktu server menggunakan `timestamptz` UTC dan dipetakan ke `DateTime` Dart.
- `version bigint` dipetakan ke `int` Dart dan digunakan sebagai base version optimistic concurrency.
- Soft delete memakai `deleted_at`; record tidak dihapus fisik oleh alur aplikasi normal.
- Nilai status tetap berupa string kapital agar dapat dipetakan langsung ke nilai domain pada repository Drift.

## Kontrol database

Migration mengaktifkan RLS pada seluruh tabel. Migration hardening
`202608080003_harden_rls.sql` menambahkan policy restrictive yang menolak seluruh
akses akun nonaktif/soft-deleted. Admin mendapat akses baca lintas data, tetapi
tidak memperoleh kebijakan mutasi untuk tabel klinis. Ibu hanya mengakses data
sendiri dan hanya dapat mengubah `name` serta `phone` pada profilnya. Ibu tidak
dapat menulis hasil medis dan hanya dapat membuat/mengubah janji miliknya selama
status tetap `PENDING`. Bidan dibatasi oleh assignment aktif. Pesan hanya dapat
dibuat oleh peserta thread, dan update pesan non-admin dibatasi pada status baca.
Trigger audit menyimpan metadata operasi dan nama kolom berubah tanpa menyalin
isi catatan medis ke log.

Migration `202608080004_midwife_checkup_management.sql` mengatur pemeriksaan
secara khusus. Bidan dapat membuat pemeriksaan dan mengoreksi seluruh riwayat
ibu dampingannya, termasuk catatan dari bidan sebelumnya selama assignment
masih aktif. `pregnancy_id` divalidasi agar benar-benar milik `mother_id`.
Identitas pemeriksaan, penulis awal, waktu pemeriksaan, dan histori soft-delete
tidak dapat dipindahkan oleh Bidan. Perubahan data klinis mensyaratkan alasan
koreksi minimal lima karakter dan tetap masuk trigger audit.

Migration `202608080005_midwife_anc_management.sql` mengganti policy ANC lama
yang memakai `FOR ALL` dengan policy insert dan update terpisah tanpa hak delete.
Bidan ber-assignment aktif dapat melihat seluruh jadwal ibu dampingannya,
membuat jadwal, mengubah label/catatan, menjadwalkan ulang, dan memperbarui
status. Relasi kehamilan dan ibu divalidasi, sedangkan identitas row, pembuat
awal, soft-delete, dan histori aktif tidak dapat diubah Bidan.

Migration `202608080006_midwife_appointment_processing.sql` membatasi update
janji kepada Bidan yang tercantum pada `midwife_id` dan masih memiliki assignment
aktif untuk ibu tersebut. Trigger menerapkan transisi status yang diizinkan,
melarang perubahan identitas/tujuan/histori, menolak penyelesaian janji masa
depan, serta memakai transaction advisory lock untuk mencegah dua jadwal aktif
Bidan bertumpang tindih. Tidak ada policy delete untuk Bidan.

Migration `202608080007_midwife_referral_management.sql` mengganti policy
rujukan `FOR ALL` dengan insert/update tanpa delete. Bidan dengan assignment
aktif dapat membuat dan mengubah draft, lalu memproses rujukan melalui urutan
`DRAFT → DIKIRIM → DITERIMA → DIPROSES → SELESAI`; pembatalan membutuhkan
alasan. Setelah draft dikirim, fasilitas tujuan, alasan klinis, dan prioritas
terkunci. Identitas, pembuat awal, dan histori soft-delete tetap immutable.

Migration `202608080008_midwife_chat_participant_access.sql` membatasi thread,
pesan, pengiriman pesan, pembaruan metadata thread, dan status baca berdasarkan
peserta. Bidan wajib tercantum sebagai peserta sekaligus masih memiliki
assignment aktif kepada ibu pada thread tersebut. Identitas pasangan thread,
status aktif, pembuat awal, dan soft-delete tidak dapat dipindahkan melalui
update klien. Policy insert juga memvalidasi peran pasangan, akun aktif,
sender/receiver, tipe pesan, dan status awal pesan. Admin dapat mengaudit
metadata aktivitas tanpa memperoleh akses isi chat melalui repository aplikasi.

Migration `202608080009_admin_management.sql` menghapus mutasi profil langsung
dari policy Admin sehingga akun istimewa tetap dikelola lewat Edge Function.
Assignment, artikel, dan data master menggunakan policy insert/update tanpa
hard delete. Trigger assignment memvalidasi kehamilan, peran, akun aktif,
transisi akhir, dan identitas histori. Trigger data master memvalidasi key serta
nilai `STRING`, `INTEGER`, `BOOLEAN`, atau `JSON`, sekaligus menjaga metadata
pembuat dan soft-delete tetap immutable.

Migration `202608080010_admin_medical_read_only.sql` memasang trigger pertahanan
berlapis pada profil kehamilan, pemeriksaan, ANC, rujukan, dan postpartum.
Sesi Admin aplikasi ditolak untuk operasi insert, update, maupun delete pada
data klinis meskipun sebuah policy mutasi keliru ditambahkan kemudian. Admin
tetap memiliki akses baca untuk pengawasan dan laporan; perubahan klinis hanya
dilakukan Bidan sesuai assignment dan policy khusus. Operasi maintenance server
tetap dipisahkan melalui service role yang tidak pernah berada di Flutter.

Migration `202608080011_admin_audit_integrity.sql` menjadikan `audit_logs`
append-only untuk seluruh sesi aplikasi: update dan delete ditolak oleh trigger,
dan policy mutasi defensif dihapus. Trigger audit data yang sudah ada mencatat
perubahan tabel administratif, sedangkan Edge Function `admin-users` menulis
audit semantik wajib untuk aktivasi, pembuatan, pembaruan, dan deaktivasi akun,
lengkap dengan actor, entity, dan `request_id` tanpa menyimpan password.

Migration `202608090013_complete_sync_realtime_chat.sql` melengkapi kontrak
schema v20: revisi pemeriksaan append-only, `client_message_id`, receipt pesan,
status postpartum, trigger change log untuk 14 entitas, waktu pesan resmi dari
server, notifikasi/pesan sistem, dan publikasi Realtime. Broadcast typing dan
Presence memakai channel privat `chat:<thread_uuid>`; policy memanggil
`private.can_access_chat_thread` sehingga hanya ibu dan bidan peserta aktif yang
dapat bergabung. Admin tidak mendapat policy untuk membaca thread atau isi
pesan.

Migration belum dieksekusi pada PostgreSQL lokal di environment ini karena Docker dan Supabase CLI tidak tersedia. Pemeriksaan `tool/check_supabase_schema.ps1` hanya memvalidasi kelengkapan source secara statis.
