# Laporan Deployment Supabase Cloud

Tanggal verifikasi: 9 Agustus 2026 (Asia/Makassar).

## Target

- Proyek: **SIP BUMIL**
- Project ref: jpazojnmwrezkelniuek
- Region: ap-southeast-1
- Status saat verifikasi: sehat
- Konfigurasi klien: publishable key di .env lokal yang diabaikan Git
- Secret server: dikelola Supabase; tidak disimpan di Flutter atau Git

## Migration yang diterapkan

1. initial_schema
2. enforce_signup_role
3. harden_rls
4. midwife_checkup_management
5. midwife_anc_management
6. midwife_appointment_processing
7. midwife_referral_management
8. midwife_chat_participant_access
9. admin_management
10. admin_medical_read_only
11. admin_audit_integrity
12. offline_online_sync
13. complete_sync_realtime_chat
14. production_hardening
15. service_role_private_helpers
16. index_chat_thread_midwife
17. suppress_noop_sync_events

Migration menghasilkan 17 tabel publik dengan UUID, metadata audit/versi,
soft delete, foreign key, constraint, trigger waktu, change log sinkronisasi,
dan RLS. Seed cloud berisi tiga pengaturan aplikasi dan satu artikel edukasi.

## Layanan

- Edge Function health: ACTIVE, JWT wajib.
- Edge Function admin-users: ACTIVE, JWT wajib; create/update/deactivate hanya
  untuk Admin aktif dan seluruh tindakan ditulis ke audit.
- Edge Function sync: ACTIVE, JWT wajib; push/pull, device ledger, version
  check, idempotency hash, tombstone, dan cursor.
- Realtime: 12 tabel domain dipublikasikan. Listener chat diuji memakai dua
  sesi klien berbeda.
- Storage: bucket privat profile-media, batas 5 MiB, JPEG/PNG/WebP, policy
  folder pemilik untuk select/insert/update/delete.

## Hasil pengujian cloud

| Pengujian | Hasil |
|---|---|
| Login Admin, Bidan, Ibu | Lulus, token 1 jam diterbitkan |
| Role redirect browser | Lulus ke /app/admin, /app/bidan, dan /app/ibu |
| CRUD akun Admin | Create, update, deactivate, audit: lulus |
| Akun nonaktif | Login ditolak; token lama tidak dapat membaca row |
| RLS pgTAP | 67/67 lulus |
| Change log pgTAP | 9/9 lulus |
| REST IDOR lintas UUID | 15/15 lulus |
| Admin terhadap data medis | INSERT pemeriksaan ditolak |
| Privasi chat Admin/pihak lain | Query mengembalikan nol row |
| Sync push/pull | Lulus |
| Idempotensi outbox | Retry UUID/payload sama tidak diproses dua kali |
| Idempotency mismatch | UUID sama dengan payload berbeda ditolak |
| Pull isolation | Tidak ada row milik ibu lain yang bocor |
| Realtime chat | Event lintas sesi diterima satu kali dan tersimpan |
| Storage owner folder | Upload/hapus pemilik lulus; pengguna lain ditolak |
| Health Edge Function | HTTP 200 |
| UPDATE tanpa perubahan domain | Versi, audit, dan cursor tetap stabil |

## Hasil pengujian source

- flutter analyze: lulus tanpa issue.
- flutter test: 91 test lulus.
- Backend dart analyze: lulus tanpa issue.
- Backend dart test: 8 test lulus.
- flutter build web --release: lulus.
- Pemeriksaan secret klien, schema Supabase, kontrak sync, dan kontrak test
  RLS: lulus.
- Preview release dibuka pada http://127.0.0.1:8765 dan dashboard ketiga role
  diperiksa melalui Chrome.

## Temuan yang belum dapat diubah lewat MCP

Security Advisor memberi satu peringatan: **Leaked Password Protection
Disabled**. Aktifkan melalui Dashboard Supabase pada pengaturan keamanan kata
sandi sebelum penggunaan produksi. Konfigurasi SMTP khusus juga diperlukan
agar delivery email reset password/verifikasi dapat diuji penuh.

Peringatan performance yang tersisa hanya unused_index pada database yang
masih baru dan multiple_permissive_policies karena policy dipisahkan per
role/operasi. Tidak ada foreign key tanpa indeks pada pemeriksaan akhir.
