# Pengujian RLS UUID isolation

`rls_uuid_isolation_test.sql` adalah integration test PostgreSQL berbasis
pgTAP. Test membuat identitas Supabase Auth terisolasi, memasang claim JWT
untuk masing-masing pengguna, lalu menjalankan query sebagai role
`authenticated` agar RLS benar-benar berlaku.

Cakupan utamanya:

- Ibu A tidak dapat membaca atau memutasi row Ibu B dengan mengganti UUID.
- Bidan A hanya dapat mengakses data Ibu A yang memiliki assignment aktif.
- UUID thread dan pesan chat milik pasangan lain tetap tertutup.
- `INSERT` dengan `mother_id`, `thread_id`, atau UUID target palsu ditolak.
- Admin dapat membaca lintas akun, tetapi tidak memutasi data klinis.
- Akun nonaktif tetap ditolak walaupun claim JWT berisi UUID yang valid.

Semua fixture dibungkus transaction dan diakhiri `rollback`, sehingga tidak
meninggalkan akun atau data uji.

## Menjalankan

Prasyarat: Docker Desktop aktif dan Supabase CLI tersedia.

```powershell
supabase start
supabase db reset
powershell -ExecutionPolicy Bypass -File .\tool\run_rls_tests.ps1
```

`supabase db reset` bersifat destruktif untuk database Supabase lokal. Jangan
menjalankannya terhadap database cloud atau database yang berisi data penting.
Runner hanya menjalankan `supabase test db`; runner tidak melakukan reset.

Workflow `.github/workflows/supabase-rls-tests.yml` menjalankan stack Supabase
terisolasi dan suite pgTAP pada setiap push/pull request yang mengubah backend.
Workflow tidak memakai credential atau secret proyek cloud.

Lulusnya pemeriksaan statis tidak sama dengan lulusnya pengujian RLS. Status
RLS hanya boleh dinyatakan lulus setelah output pgTAP menunjukkan seluruh 65
assertion berhasil.

`sync_change_log_test.sql` menambahkan sembilan assertion untuk change log
append-only, cursor baru pada setiap update, tombstone soft delete, hash
idempotensi, isolasi ledger per pengguna, dan penolakan akses langsung ke
change log internal.
