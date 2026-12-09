-- ตารางงาน QC — Supabase project bonchon-manager-game (gwzsjlxvvpuslevlfqdt)
-- Tables are RLS-on with no policies; every read/write goes through the
-- SECURITY DEFINER functions below, which check a login session token.

create table public.qcs_users(
  username text primary key,
  salt text not null default encode(extensions.gen_random_bytes(16),'hex'),
  pw_hash text,                      -- null until the user sets it at first login
  created_at timestamptz not null default now()
);
create table public.qcs_sessions(
  token uuid primary key default gen_random_uuid(),
  username text not null references public.qcs_users(username) on delete cascade,
  expires_at timestamptz not null default now() + interval '30 days'
);
create table public.qcs_staff(
  id text primary key, nick text not null, name text not null default '',
  sort int not null default 0, active boolean not null default true
);
create table public.qcs_entries(
  d date not null, s text not null, slot text not null check (slot in ('AM','PM')),
  type text not null, place text not null default '', brand text not null default '', note text not null default '',
  updated_by text, updated_at timestamptz not null default now(),
  primary key (d,s,slot)
);
create table public.qcs_followups(
  id uuid primary key default gen_random_uuid(),
  branch text not null, area text default '', visit date, by_staff text,
  issue text not null, cat text default '', sev text default '', status text not null default 'open',
  follow date, result text default '', updated_by text, updated_at timestamptz not null default now()
);
alter table public.qcs_users enable row level security;
alter table public.qcs_sessions enable row level security;
alter table public.qcs_staff enable row level security;
alter table public.qcs_entries enable row level security;
alter table public.qcs_followups enable row level security;

-- Migration qcs_stores_program_year adds:
--   qcs_entries.program ('' / 'ปกติ' / 'Bonchon EX')
--   qcs_stores(code = Oracle Code, full_name, abbr, name, type EQ/FR, ac, om, region, province, active)
--   qcs_year(token, year), qcs_stores_list(token), qcs_save_stores(token, rows, mark_missing)
-- Functions: qcs_auth (internal), qcs_login, qcs_set_first_password, qcs_logout,
-- qcs_load(token, from, to), qcs_save_entries(token, rows), qcs_save_staff(token, list),
-- qcs_save_followup(token, row), qcs_delete_followup(token, id).
-- Full bodies: see migration "qcs_schedule_init" in Supabase (supabase_migrations.schema_migrations).

-- Add a user (no password; they set it themselves at first login):
--   insert into public.qcs_users(username) values ('newname');
-- Reset a user's password (they set a new one at next login):
--   update public.qcs_users set pw_hash = null where username = 'newname';
--   delete from public.qcs_sessions where username = 'newname';

-- ---------------------------------------------------------------------------
-- Migrations qcs_v5_sync_put_config + qcs_put_rename_vars (9 Dec 2026), used by the v5 page:
--   qcs_followups.owner                 who at the store is responsible for the fix
--   qcs_config(k, v jsonb, updated_by, updated_at)   k = 'brands' | 'holidays'  (v = list)
--   qcs_ts(timestamptz) -> text         same text as JavaScript toISOString(), so the page can compare versions
--   qcs_cells(token, from, to)          entries with at/by
--   qcs_sync(token, from, to)           {user, staff, entries, followups, config} in one call
--   qcs_put(token, ops)                 atomic batch write. ops: [{c:'cells'|'followups'|'config', id, data|null, check, expect}]
--                                       with check=true an op only goes ahead if the row's timestamp is still `expect`
--                                       (null = row absent); any mismatch -> nothing written, {ok:false, conflicts:[ids]}
--                                       cells id = 'YYYY-MM-DD_<staff id>_AM|PM'; config id = 'team' | 'brands' | 'holidays'
--   qcs_notify() + statement triggers on qcs_entries / qcs_followups / qcs_staff / qcs_config:
--                                       realtime.send({t: table}, 'changed', 'qcs-sync', false) — a ping only, no data
-- Full bodies: see those migrations in Supabase (supabase_migrations.schema_migrations).
