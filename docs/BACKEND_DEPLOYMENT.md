# Backend, sinkronisasi, dan deployment

## Menjalankan lokal dari drive D

Salin `.env.example` menjadi `.env`, isi hanya konfigurasi lokal yang diperlukan, lalu jalankan terminal pertama. `tool/run_backend.ps1` membaca `.env` tanpa mencetak nilainya; environment variable yang sudah diberikan oleh sistem/deployment selalu memiliki prioritas lebih tinggi.

Terminal pertama:

```powershell
powershell -ExecutionPolicy Bypass -File D:\APLIKASIYA\sip_bumil_flutter\tool\run_backend.ps1
```

Terminal kedua untuk web:

```powershell
$env:PUB_CACHE='D:\DevCaches\pub-cache'
& 'D:\flutter-sdk\bin\flutter.bat' run -d chrome --dart-define=SIP_BACKEND_URL=http://127.0.0.1:8088
```

Android emulator memakai `http://10.0.2.2:8088`. Perangkat fisik memakai alamat IP LAN komputer. Untuk akses LAN, atur `SIP_BACKEND_HOST=0.0.0.0`, secret acak yang kuat, dan `SIP_CORS_ORIGIN` spesifik. Aturan firewall tetap harus mengizinkan port pilihan.

## Produksi

Backend dapat dibangun dari `backend/Dockerfile`. Wajib gunakan volume persisten untuk `/data`, HTTPS reverse proxy, secret acak minimal 32 byte, origin web eksplisit, backup terenkripsi, monitoring, dan pembatasan akses jaringan database.

Credential produksi hanya diberikan melalui environment variable atau secret manager platform. File `.env`, key, service account, dan database runtime sudah dikecualikan dalam `.gitignore`; `.env.example` hanya berisi nama variabel dan nilai lokal non-rahasia. Jika server hanya berjalan pada loopback tanpa `SIP_BACKEND_SECRET`, proses membuat secret sementara secara acak untuk sesi tersebut.

```powershell
docker build -t sip-bumil-backend .\backend
docker run -p 8088:8088 -v sip-bumil-data:/data `
  -e SIP_BACKEND_SECRET='<secret-acak-kuat>' `
  -e SIP_CORS_ORIGIN='https://alamat-aplikasi.example' `
  sip-bumil-backend
```

Build Flutter diarahkan ke URL HTTPS publik:

```powershell
& 'D:\flutter-sdk\bin\flutter.bat' build web --release `
  --dart-define=SIP_BACKEND_URL=https://api.example
```

Tanpa kredensial hosting dan domain milik pengguna, repositori ini tidak melakukan publikasi internet otomatis. Backend lokal/LAN dan protokol dua klien diuji secara nyata di proyek.

## Protokol

- `POST /api/v1/auth/login`, `/register`, `/refresh`: akun online, access token 15 menit, refresh session 30 hari.
- `POST /api/v1/sync/push`: operasi idempotent ber-ID, base version, scope role dan pemilik.
- `GET /api/v1/sync/pull?cursor=N`: change feed incremental.
- `GET /api/v1/ws/chat?token=...`: chat WebSocket terautentikasi.
- `/api/v1/admin/users` dan `/api/v1/admin/audit`: CRUD akun online dan audit pusat khusus admin.

Perangkat menyimpan antrean, cursor, remote identity, dan konflik di Drift schema v4. Konflik tidak menimpa data diam-diam; pengguna dapat memilih mengirim ulang versi perangkat dari Pusat Sinkronisasi.
