# Backend and Sync Status

## Sudah diimplementasikan

SQLite tetap menjadi sumber data lokal perangkat. Supabase Auth menjadi jalur
identitas utama ketika dikonfigurasi, sedangkan backend Dart/Shelf dipertahankan
sebagai harness demonstrasi lokal. Drift schema v6 menyimpan outbox, cursor,
remote identity, fingerprint, retry/backoff, tombstone, dan konflik. Edge
Function `sync` memakai JWT pengguna, RLS, operation UUID idempoten, base
version, serta change log PostgreSQL append-only.

## Arsitektur aktif

1. SQLite dipertahankan sebagai cache offline dan read model cepat.
2. Backend menjadi hub pertukaran data dengan authorization server-side berdasarkan user, role, pemilik, dan bidan terkait.
3. Setiap mutasi lokal menghasilkan item `sync_queue` dengan operation ID idempotent, entity type, entity ID, base version, payload minimum, timestamp, dan retry count.
4. Sinkronisasi dijalankan setelah login dan secara manual; kegagalan mempertahankan antrean lokal.
5. Server memakai idempotency key agar request ulang tidak menggandakan data.
6. Conflict resolution memakai base version. Konflik dicatat dan tidak menimpa diam-diam; versi perangkat dapat dikirim ulang secara eksplisit.
7. Soft delete dikirim sebagai tombstone dan baru dipurge sesuai kebijakan retensi.
8. Chat Supabase memakai tabel PostgreSQL yang dipublikasikan ke Realtime;
   backend Dart tetap menyediakan WebSocket untuk test lokal.
9. Audit tidak dipercaya dari payload perangkat. Audit dibuat oleh trigger atau
   fungsi server dan hanya dibaca sesuai RLS.

## Pekerjaan produksi lanjutan

- HTTPS dan domain produksi, secret manager/key rotation, rate limiter di reverse proxy.
- Assignment organisasi yang lebih granular, push notification FCM/APNs, audit immutable eksternal.
- Backup pusat, disaster recovery, load test, threat modeling, privacy impact assessment, serta pilot terbatas.
