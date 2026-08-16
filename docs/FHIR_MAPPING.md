# Pemetaan Konseptual FHIR

Pemetaan ini adalah rancangan interoperabilitas lokal dan **bukan integrasi atau transaksi resmi SATUSEHAT**.

| Data lokal | Resource FHIR konseptual | Elemen utama |
|---|---|---|
| `users` role ibu | `Patient` | identifier lokal, name, active, address |
| `users` role bidan | `Practitioner` | identifier lokal, name, active, qualification konseptual |
| Desa/Puskesmas tujuan | `Organization` | identifier, name, active |
| Lokasi pelayanan | `Location` | name, address, managingOrganization |
| `appointments` | `Appointment` | status, start, end, reason, participant |
| `checkups` | `Encounter` | status, period, subject, participant |
| Input pemeriksaan terstruktur masa depan | `Observation` | status, code, subject, effectiveDateTime, performer, value |
| `anc_schedules`, `follow_up_tasks` | `CarePlan` | status, intent, subject, activity |
| `referrals` | `ServiceRequest` secara konseptual | status, intent, subject, requester, reason, performer tujuan |

Identifier lokal tidak boleh dianggap sebagai IHS Number. Sebelum integrasi resmi diperlukan terminology binding, profile validation, consent/legal basis, master patient index, OAuth2 SATUSEHAT, audit server-side, dan pengujian conformance.

Jika ekspor FHIR JSON ditambahkan kelak, hasil harus berlabel `local-draft`, tidak dikirim otomatis, dan divalidasi sebelum digunakan di luar aplikasi.
