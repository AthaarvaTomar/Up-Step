-- FocusMeme Supabase Schema, RLS, Realtime & Storage Setup
-- Paste this entire file into Supabase Dashboard -> SQL Editor -> New query -> Run.

-- 1. App Limits table (`public.limits`)
create table if not exists public.limits (
  user_id uuid not null references auth.users (id) on delete cascade,
  package_name text not null,
  limit_minutes integer not null default 0,
  focus_only boolean not null default false,
  pending_minutes integer,
  pending_remove boolean,
  pending_from text,
  updated_at timestamptz not null default now(),
  primary key (user_id, package_name)
);

alter table public.limits enable row level security;

drop policy if exists "Users manage own limits" on public.limits;
create policy "Users manage own limits"
  on public.limits
  for all
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- 2. Focus / Pomodoro Sessions table (`public.sessions`)
create table if not exists public.sessions (
  user_id uuid not null references auth.users (id) on delete cascade,
  id text not null,
  subject text not null default 'Study',
  focus_min integer not null default 25,
  break_min integer not null default 5,
  cycles integer not null default 4,
  started_at timestamptz not null,
  status text not null check (status in ('completed', 'broken')),
  focus_minutes_done integer not null default 0,
  primary key (user_id, id)
);

create index if not exists sessions_user_started_idx
  on public.sessions (user_id, started_at desc);

alter table public.sessions enable row level security;

drop policy if exists "Users manage own sessions" on public.sessions;
create policy "Users manage own sessions"
  on public.sessions
  for all
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- 3. Remote Meme Manifest table (`public.meme_manifest`)
create table if not exists public.meme_manifest (
  id text primary key default 'manifest',
  version integer not null default 1,
  sections jsonb not null default '{
    "limit_hit": [],
    "strict_session": [],
    "late_night": [],
    "uninstall_attempt": [],
    "repeat_offender": [],
    "general": []
  }'::jsonb
);

alter table public.meme_manifest enable row level security;

drop policy if exists "Authenticated users can read meme manifest" on public.meme_manifest;
create policy "Authenticated users can read meme manifest"
  on public.meme_manifest
  for select
  to authenticated
  using (auth.uid() is not null);

insert into public.meme_manifest (id, version, sections)
values (
  'manifest',
  1,
  '{
    "limit_hit": [],
    "strict_session": [],
    "late_night": [],
    "uninstall_attempt": [],
    "repeat_offender": [],
    "general": []
  }'::jsonb
)
on conflict (id) do nothing;

-- 4. Enable Realtime streaming on `limits` and `sessions`
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'limits'
  ) then
    alter publication supabase_realtime add table public.limits;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'sessions'
  ) then
    alter publication supabase_realtime add table public.sessions;
  end if;
end $$;

-- 5. Create private `memes` Storage bucket (1 GB free plan) & read policy
insert into storage.buckets (id, name, public)
values ('memes', 'memes', false)
on conflict (id) do nothing;

drop policy if exists "Authenticated users can download memes" on storage.objects;
create policy "Authenticated users can download memes"
  on storage.objects
  for select
  to authenticated
  using (bucket_id = 'memes');
