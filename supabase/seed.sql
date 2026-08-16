begin;

insert into public.app_settings (id, key, value, value_type)
values
  ('00000000-0000-4000-8000-000000000001', 'session_timeout_minutes', '30', 'INTEGER'),
  ('00000000-0000-4000-8000-000000000002', 'sync_interval_seconds', '30', 'INTEGER'),
  ('00000000-0000-4000-8000-000000000003', 'village_name', 'Desa Wabula', 'STRING')
on conflict (key) do update
set value = excluded.value,
    value_type = excluded.value_type;

insert into public.education_articles (
  id, title, summary, content, trimester, author, published_at, is_active
)
values
  (
    '10000000-0000-4000-8000-000000000001',
    'Persiapan Kunjungan ANC',
    'Daftar sederhana untuk membantu ibu menyiapkan kunjungan pemeriksaan.',
    'Catat keluhan dan pertanyaan, bawa dokumen pemeriksaan, serta ikuti jadwal yang diberikan tenaga kesehatan.',
    'SEMUA',
    'Puskesmas Wabula',
    timezone('utc', now()),
    true
  )
on conflict (id) do update
set title = excluded.title,
    summary = excluded.summary,
    content = excluded.content,
    trimester = excluded.trimester,
    author = excluded.author,
    published_at = excluded.published_at,
    is_active = excluded.is_active;

commit;
