-- Passage en multi-athlètes (Nic & Pasc) sur un seul compte Supabase.
-- Toutes les données existantes sont rattachées à Nic ; Pasc démarre avec un espace vierge.
-- Relançable sans perte de données.

-- 1. Table des athlètes du compte
create table if not exists public.athletes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  slug text not null,
  name text not null,
  color_palette text not null default 'gars' check (color_palette in ('gars', 'filles')),
  accent_hex text not null default '#007cc3',
  watch_device_id text,
  watch_label text,
  sort_order smallint not null default 0,
  created_at timestamptz not null default now(),
  unique (user_id, slug),
  unique (user_id, watch_device_id)
);
create index if not exists athletes_user_id_idx on public.athletes (user_id);

alter table public.athletes enable row level security;
drop policy if exists "Users manage own athletes" on public.athletes;
create policy "Users manage own athletes" on public.athletes
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- 2. Création de Nic et Pasc pour chaque compte existant
insert into public.athletes (user_id, slug, name, color_palette, accent_hex, sort_order)
select u.user_id, 'nic', 'Nic', 'gars', '#007cc3', 1
from (
  select user_id from public.workouts
  union select user_id from public.activities
  union select user_id from public.user_profiles
  union select user_id from public.garmin_profile
  union select user_id from public.garmin_daily
  union select user_id from public.garmin_daily_detail
  union select user_id from public.garmin_credentials
) u
on conflict (user_id, slug) do nothing;

insert into public.athletes (user_id, slug, name, color_palette, accent_hex, sort_order)
select user_id, 'pasc', 'Pasc', 'filles', '#db2777', 2
from public.athletes
where slug = 'nic'
on conflict (user_id, slug) do nothing;

-- 3. Colonne athlete_id sur toutes les tables personnelles
alter table public.workouts add column if not exists athlete_id uuid references public.athletes (id) on delete cascade;
alter table public.activities add column if not exists athlete_id uuid references public.athletes (id) on delete cascade;
alter table public.user_profiles add column if not exists athlete_id uuid references public.athletes (id) on delete cascade;
alter table public.garmin_profile add column if not exists athlete_id uuid references public.athletes (id) on delete cascade;
alter table public.garmin_daily add column if not exists athlete_id uuid references public.athletes (id) on delete cascade;
alter table public.garmin_daily_detail add column if not exists athlete_id uuid references public.athletes (id) on delete cascade;
alter table public.garmin_credentials add column if not exists athlete_id uuid references public.athletes (id) on delete cascade;

-- 4. Backfill : 100 % des lignes existantes vont à Nic
update public.workouts t set athlete_id = a.id
from public.athletes a
where t.athlete_id is null and a.user_id = t.user_id and a.slug = 'nic';

update public.activities t set athlete_id = a.id
from public.athletes a
where t.athlete_id is null and a.user_id = t.user_id and a.slug = 'nic';

update public.user_profiles t set athlete_id = a.id
from public.athletes a
where t.athlete_id is null and a.user_id = t.user_id and a.slug = 'nic';

update public.garmin_profile t set athlete_id = a.id
from public.athletes a
where t.athlete_id is null and a.user_id = t.user_id and a.slug = 'nic';

update public.garmin_daily t set athlete_id = a.id
from public.athletes a
where t.athlete_id is null and a.user_id = t.user_id and a.slug = 'nic';

update public.garmin_daily_detail t set athlete_id = a.id
from public.athletes a
where t.athlete_id is null and a.user_id = t.user_id and a.slug = 'nic';

update public.garmin_credentials t set athlete_id = a.id
from public.athletes a
where t.athlete_id is null and a.user_id = t.user_id and a.slug = 'nic';

-- 5. Contraintes NOT NULL
alter table public.workouts alter column athlete_id set not null;
alter table public.activities alter column athlete_id set not null;
alter table public.user_profiles alter column athlete_id set not null;
alter table public.garmin_profile alter column athlete_id set not null;
alter table public.garmin_daily alter column athlete_id set not null;
alter table public.garmin_daily_detail alter column athlete_id set not null;
alter table public.garmin_credentials alter column athlete_id set not null;

-- 6. Clés primaires & index uniques par athlète
alter table public.user_profiles drop constraint if exists user_profiles_pkey;
alter table public.user_profiles add constraint user_profiles_pkey primary key (athlete_id);

alter table public.garmin_profile drop constraint if exists garmin_profile_pkey;
alter table public.garmin_profile add constraint garmin_profile_pkey primary key (athlete_id);

alter table public.garmin_credentials drop constraint if exists garmin_credentials_pkey;
alter table public.garmin_credentials add constraint garmin_credentials_pkey primary key (athlete_id);

alter table public.garmin_daily drop constraint if exists garmin_daily_pkey;
alter table public.garmin_daily add constraint garmin_daily_pkey primary key (athlete_id, date);

alter table public.garmin_daily_detail drop constraint if exists garmin_daily_detail_pkey;
alter table public.garmin_daily_detail add constraint garmin_daily_detail_pkey primary key (athlete_id, date, kind);

alter table public.activities drop constraint if exists activities_user_id_start_time_key;
drop index if exists public.activities_athlete_start_time_key;
alter table public.activities drop constraint if exists activities_athlete_start_time_key;
alter table public.activities add constraint activities_athlete_start_time_key unique (athlete_id, start_time);

drop index if exists public.activities_garmin_id;
create unique index activities_garmin_id on public.activities (athlete_id, garmin_activity_id);

-- Index de performance (filtres par athlète + clés étrangères user_id)
create index if not exists workouts_athlete_date_idx on public.workouts (athlete_id, date);
create index if not exists workouts_user_id_idx on public.workouts (user_id);
create index if not exists activities_athlete_date_idx on public.activities (athlete_id, start_date_local);
create index if not exists activities_user_id_idx on public.activities (user_id);
create index if not exists user_profiles_user_id_idx on public.user_profiles (user_id);
create index if not exists garmin_profile_user_id_idx on public.garmin_profile (user_id);
create index if not exists garmin_daily_user_id_idx on public.garmin_daily (user_id);
create index if not exists garmin_daily_detail_user_id_idx on public.garmin_daily_detail (user_id);
create index if not exists garmin_credentials_user_id_idx on public.garmin_credentials (user_id);

-- Profil vide initial pour Pasc
insert into public.user_profiles (user_id, athlete_id)
select user_id, id
from public.athletes
where slug = 'pasc'
on conflict (athlete_id) do nothing;

-- 7. Politiques RLS durcies (to authenticated + select auth.uid() + contrôle de propriété athlete_id)
drop policy if exists "Utilisateurs can select own workouts" on public.workouts;
drop policy if exists "Utilisateurs can insert own workouts" on public.workouts;
drop policy if exists "Utilisateurs can update own workouts" on public.workouts;
drop policy if exists "Utilisateurs can delete own workouts" on public.workouts;
create policy "Users select own workouts" on public.workouts
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Users insert own workouts" on public.workouts
  for insert to authenticated with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.athletes a where a.id = athlete_id and a.user_id = (select auth.uid()))
  );
create policy "Users update own workouts" on public.workouts
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.athletes a where a.id = athlete_id and a.user_id = (select auth.uid()))
  );
create policy "Users delete own workouts" on public.workouts
  for delete to authenticated using ((select auth.uid()) = user_id);

drop policy if exists "Users can view own activities" on public.activities;
drop policy if exists "Users can insert own activities" on public.activities;
drop policy if exists "Users can update own activities" on public.activities;
drop policy if exists "Users can delete own activities" on public.activities;
create policy "Users select own activities" on public.activities
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Users insert own activities" on public.activities
  for insert to authenticated with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.athletes a where a.id = athlete_id and a.user_id = (select auth.uid()))
  );
create policy "Users update own activities" on public.activities
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.athletes a where a.id = athlete_id and a.user_id = (select auth.uid()))
  );
create policy "Users delete own activities" on public.activities
  for delete to authenticated using ((select auth.uid()) = user_id);

drop policy if exists "Users can view their own profile" on public.user_profiles;
drop policy if exists "Users can insert their own profile" on public.user_profiles;
drop policy if exists "Users can update their own profile" on public.user_profiles;
create policy "Users select own profiles" on public.user_profiles
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Users insert own profiles" on public.user_profiles
  for insert to authenticated with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.athletes a where a.id = athlete_id and a.user_id = (select auth.uid()))
  );
create policy "Users update own profiles" on public.user_profiles
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.athletes a where a.id = athlete_id and a.user_id = (select auth.uid()))
  );

drop policy if exists "Users manage own garmin profile" on public.garmin_profile;
create policy "Users manage own garmin profile" on public.garmin_profile
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.athletes a where a.id = athlete_id and a.user_id = (select auth.uid()))
  );

drop policy if exists "Users manage own garmin daily" on public.garmin_daily;
create policy "Users manage own garmin daily" on public.garmin_daily
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.athletes a where a.id = athlete_id and a.user_id = (select auth.uid()))
  );

drop policy if exists "Users manage own garmin detail" on public.garmin_daily_detail;
create policy "Users manage own garmin detail" on public.garmin_daily_detail
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.athletes a where a.id = athlete_id and a.user_id = (select auth.uid()))
  );

drop policy if exists "Users manage own garmin credentials" on public.garmin_credentials;
create policy "Users manage own garmin credentials" on public.garmin_credentials
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.athletes a where a.id = athlete_id and a.user_id = (select auth.uid()))
  );
