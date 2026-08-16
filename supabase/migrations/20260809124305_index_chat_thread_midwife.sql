-- The unique (mother_id, midwife_id) index cannot serve lookups that start
-- with midwife_id. Bidan dashboards and FK maintenance filter by this column.
create index if not exists idx_chat_threads_midwife_id_fk
on public.chat_threads(midwife_id);
