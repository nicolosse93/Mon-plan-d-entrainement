-- Appareils Garmin par athlète (montres + compteurs vélo Edge) : jusqu'à plusieurs appareils par personne.
-- Permet d'identifier automatiquement Nic/Pasc ET le type d'appareil (Montre vs Edge) via GarminDevice.xml.
-- Relançable sans perte.

create table if not exists public.athlete_devices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  athlete_id uuid not null references public.athletes (id) on delete cascade,
  device_id text not null,
  label text not null,
  kind text not null default 'watch' check (kind in ('watch', 'edge')),
  sport_filter text not null default 'all' check (sport_filter in ('all', 'bike', 'non_bike')),
  created_at timestamptz not null default now(),
  unique (user_id, device_id)
);

create index if not exists athlete_devices_user_id_idx on public.athlete_devices (user_id);
create index if not exists athlete_devices_athlete_id_idx on public.athlete_devices (athlete_id);

alter table public.athlete_devices enable row level security;
drop policy if exists "Users manage own athlete devices" on public.athlete_devices;
create policy "Users manage own athlete devices" on public.athlete_devices
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.athletes a where a.id = athlete_id and a.user_id = (select auth.uid()))
  );

-- Reprise éventuelle des montres déjà associées dans athletes
insert into public.athlete_devices (user_id, athlete_id, device_id, label, kind, sport_filter)
select user_id, id, watch_device_id, coalesce(watch_label, 'Montre Garmin'), 'watch', 'all'
from public.athletes
where watch_device_id is not null
on conflict (user_id, device_id) do nothing;
