# Menjalankan Supabase lokal

Prasyarat: Docker Desktop atau container runtime kompatibel dan Supabase CLI. Simpan seluruh cache/runtime pada drive D jika drive C terbatas.

```powershell
Set-Location D:\APLIKASIYA\sip_bumil_flutter
supabase start
supabase db reset --local
supabase functions serve health
supabase status
```

Endpoint default yang dikonfigurasi:

- API: `http://127.0.0.1:54321`
- PostgreSQL: port `54322`
- Studio: `http://127.0.0.1:54323`
- Inbucket: `http://127.0.0.1:54324`
- Health Edge Function: `http://127.0.0.1:54321/functions/v1/health`

Jangan menyalin key lokal ke source Flutter. Ambil URL dan publishable/anon key dari `supabase status`, lalu simpan hanya dalam `.env` lokal atau `--dart-define`. Credential server tidak boleh masuk bundle aplikasi.
