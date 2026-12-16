-- Schéma initial multi-Églises. À exécuter dans Supabase SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.churches (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  code text not null unique,
  initials text not null,
  logo_url text,
  primary_color text not null default '#0F766E',
  accent_color text not null default '#F59E0B',
  background_color text not null default '#F8FAFC',
  cell_term text not null default 'Cellule',
  tithe_mode text not null default 'nominatif' check (tithe_mode in ('nominatif','anonyme')),
  created_at timestamptz not null default now()
);

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  email text,
  phone text,
  photo_url text,
  created_at timestamptz not null default now()
);

create table if not exists public.church_memberships (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  member_number bigint generated always as identity,
  member_code text not null,
  role_code text not null default '05' check (role_code in ('01','02','03','04','05')),
  status text not null default 'active' check (status in ('active','inactive','archived')),
  created_at timestamptz not null default now(),
  unique(church_id, user_id),
  unique(church_id, member_code)
);

create table if not exists public.departments (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  name text not null,
  description text,
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  unique(church_id, name)
);

create table if not exists public.cells (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now(),
  unique(church_id, name)
);

create table if not exists public.member_departments (
  church_id uuid not null references public.churches(id) on delete cascade,
  membership_id uuid not null references public.church_memberships(id) on delete cascade,
  department_id uuid not null references public.departments(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(membership_id, department_id)
);

create table if not exists public.member_cell (
  church_id uuid not null references public.churches(id) on delete cascade,
  membership_id uuid primary key references public.church_memberships(id) on delete cascade,
  cell_id uuid not null references public.cells(id) on delete restrict,
  assigned_at timestamptz not null default now()
);

create table if not exists public.responsibility_sessions (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  session_code text not null,
  responsibility_type text not null,
  department_id uuid references public.departments(id) on delete set null,
  cell_id uuid references public.cells(id) on delete set null,
  responsible_membership_id uuid not null references public.church_memberships(id) on delete restrict,
  active boolean not null default true,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  unique(church_id, session_code)
);

create table if not exists public.attendance_records (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  membership_id uuid not null references public.church_memberships(id) on delete cascade,
  activity_type text not null,
  activity_id uuid,
  attendance_date date not null,
  status text not null check (status in ('P','A','E')),
  excuse_reason text,
  recorded_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  check ((status = 'E' and nullif(trim(excuse_reason),'') is not null) or status <> 'E'),
  unique(church_id, membership_id, activity_type, activity_id, attendance_date)
);

create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  title text not null,
  body text not null,
  published_at timestamptz not null default now(),
  expires_at timestamptz,
  created_by uuid not null references auth.users(id)
);

create table if not exists public.pastoral_notes (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  membership_id uuid not null references public.church_memberships(id) on delete cascade,
  note text not null,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create or replace function public.is_church_member(p_church uuid)
returns boolean language sql stable security definer set search_path = public
as $$ select exists(select 1 from church_memberships m where m.church_id=p_church and m.user_id=auth.uid() and m.status='active') $$;

create or replace function public.is_church_pastor(p_church uuid)
returns boolean language sql stable security definer set search_path = public
as $$ select exists(select 1 from church_memberships m where m.church_id=p_church and m.user_id=auth.uid() and m.role_code='01' and m.status='active') $$;

create or replace function public.find_church_by_code(p_code text)
returns jsonb language sql stable security definer set search_path = public
as $$ select jsonb_build_object('id',id,'name',name,'code',code,'logo_url',logo_url,'primary_color',primary_color,'accent_color',accent_color) from churches where upper(code)=upper(trim(p_code)) limit 1 $$;

alter table public.churches enable row level security;
alter table public.profiles enable row level security;
alter table public.church_memberships enable row level security;
alter table public.departments enable row level security;
alter table public.cells enable row level security;
alter table public.member_departments enable row level security;
alter table public.member_cell enable row level security;
alter table public.responsibility_sessions enable row level security;
alter table public.attendance_records enable row level security;
alter table public.announcements enable row level security;
alter table public.pastoral_notes enable row level security;

create policy "church visible to its members" on public.churches for select using (public.is_church_member(id));
create policy "profile self read" on public.profiles for select using (id=auth.uid());
create policy "profile self update" on public.profiles for update using (id=auth.uid()) with check (id=auth.uid());
create policy "membership visible in own church" on public.church_memberships for select using (user_id=auth.uid() or public.is_church_pastor(church_id));
create policy "pastor manages departments" on public.departments for all using (public.is_church_pastor(church_id)) with check (public.is_church_pastor(church_id));
create policy "church members read departments" on public.departments for select using (public.is_church_member(church_id));
create policy "pastor manages cells" on public.cells for all using (public.is_church_pastor(church_id)) with check (public.is_church_pastor(church_id));
create policy "church members read cells" on public.cells for select using (public.is_church_member(church_id));
create policy "pastor reads responsibility sessions" on public.responsibility_sessions for select using (public.is_church_pastor(church_id) or exists(select 1 from church_memberships m where m.id=responsible_membership_id and m.user_id=auth.uid()));
create policy "pastor manages responsibility sessions" on public.responsibility_sessions for all using (public.is_church_pastor(church_id)) with check (public.is_church_pastor(church_id));
create policy "members read announcements" on public.announcements for select using (public.is_church_member(church_id));
create policy "pastor manages announcements" on public.announcements for all using (public.is_church_pastor(church_id)) with check (public.is_church_pastor(church_id));
create policy "pastor only pastoral notes" on public.pastoral_notes for all using (public.is_church_pastor(church_id)) with check (public.is_church_pastor(church_id));
create policy "members read own attendance" on public.attendance_records for select using (exists(select 1 from church_memberships m where m.id=membership_id and m.user_id=auth.uid()));
create policy "pastor reads attendance" on public.attendance_records for select using (public.is_church_pastor(church_id));

-- Important: les insertions/éditions de données opérationnelles doivent passer par des RPC
-- contrôlées par rôle/périmètre. Les politiques ci-dessus constituent une base, pas une
-- validation de sécurité finale pour un déploiement public.
