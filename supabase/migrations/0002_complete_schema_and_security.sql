-- ============================================================================
-- Migration 0002 : Schéma complet multi-Églises, sécurité RLS et RPC atomiques
-- À exécuter APRÈS 0001_initial_schema.sql dans Supabase SQL Editor.
-- ============================================================================

-- 1. Extensions utiles
create extension if not exists pgcrypto;
create extension if not exists pg_trgm;

-- 2. Enrichissement de la table churches (identité visuelle + paramètres métier)
alter table public.churches
  add column if not exists button_color text not null default '#0F766E',
  add column if not exists menu_color text not null default '#FFFFFF',
  add column if not exists icon_color text not null default '#0F766E',
  add column if not exists active_color text not null default '#F59E0B',
  add column if not exists regularity_threshold_days int not null default 60 check (regularity_threshold_days >= 14),
  add column if not exists regularity_min_presences int not null default 4 check (regularity_min_presences >= 1),
  add column if not exists regularity_window_meetings int not null default 8 check (regularity_window_meetings >= 1),
  add column if not exists require_report_validation boolean not null default false,
  add column if not exists pastor_user_id uuid references auth.users(id) on delete set null,
  add column if not exists updated_at timestamptz not null default now();

-- 3. Enrichissement de profiles
alter table public.profiles
  add column if not exists first_name text,
  add column if not exists last_name text,
  add column if not exists gender text check (gender in ('H','F') or gender is null),
  add column if not exists birth_date date,
  add column if not exists address_quarter text,
  add column if not exists commune text,
  add column if not exists marital_status text,
  add column if not exists children_count int check (children_count >= 0 or children_count is null),
  add column if not exists profession text,
  add column if not exists additional_info text,
  add column if not exists consent_optional_data boolean not null default false,
  add column if not exists updated_at timestamptz not null default now();

-- 4. Compteurs atomiques par Église (génération sans course critique de matricules et codes session)
create table if not exists public.church_counters (
  church_id uuid not null references public.churches(id) on delete cascade,
  counter_key text not null,
  last_value bigint not null default 0,
  primary key (church_id, counter_key)
);

alter table public.church_counters enable row level security;

create or replace function public.next_church_counter(p_church uuid, p_key text)
returns bigint
language plpgsql
security definer
set search_path = public
as $$
declare
  v_next bigint;
begin
  insert into public.church_counters (church_id, counter_key, last_value)
  values (p_church, p_key, 1)
  on conflict (church_id, counter_key)
  do update set last_value = public.church_counters.last_value + 1
  returning last_value into v_next;
  return v_next;
end;
$$;

-- 5. Enrichissement de church_memberships (fiche membre complète unique par Église)
alter table public.church_memberships
  alter column user_id drop not null;

alter table public.church_memberships
  add column if not exists stable_number bigint,
  add column if not exists first_name text,
  add column if not exists last_name text,
  add column if not exists full_name text,
  add column if not exists photo_url text,
  add column if not exists gender text check (gender in ('H','F') or gender is null),
  add column if not exists birth_date date,
  add column if not exists phone text,
  add column if not exists email text,
  add column if not exists address_quarter text,
  add column if not exists commune text,
  add column if not exists marital_status text,
  add column if not exists children_count int check (children_count >= 0 or children_count is null),
  add column if not exists profession text,
  add column if not exists integration_date date default current_date,
  add column if not exists additional_info text,
  add column if not exists consent_optional_data boolean not null default false,
  add column if not exists origin_visitor_id uuid,
  add column if not exists updated_at timestamptz not null default now();

create index if not exists idx_memberships_church_name
  on public.church_memberships (church_id, lower(coalesce(full_name,'')));
create index if not exists idx_memberships_church_phone
  on public.church_memberships (church_id, phone);

-- Backfill stable_number si absent
update public.church_memberships
set stable_number = member_number
where stable_number is null;

-- 6. Enrichissement departments & cells
alter table public.departments
  add column if not exists meeting_day text,
  add column if not exists meeting_time text,
  add column if not exists location text;

alter table public.cells
  add column if not exists description text,
  add column if not exists meeting_day text,
  add column if not exists meeting_time text,
  add column if not exists location text,
  add column if not exists archived_at timestamptz;

-- 7. Demandes de transfert de cellule (seul le pasteur valide le transfert)
create table if not exists public.cell_transfer_requests (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  membership_id uuid not null references public.church_memberships(id) on delete cascade,
  from_cell_id uuid references public.cells(id) on delete set null,
  to_cell_id uuid not null references public.cells(id) on delete restrict,
  reason text,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  requested_by uuid not null references auth.users(id),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

-- 8. Enrichissement responsibility_sessions & historique des nominations
alter table public.responsibility_sessions
  add column if not exists title text,
  add column if not exists deactivated_at timestamptz,
  add column if not exists deactivated_by uuid references auth.users(id),
  add column if not exists notes text;

create table if not exists public.responsibility_history (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  session_id uuid not null references public.responsibility_sessions(id) on delete cascade,
  membership_id uuid not null references public.church_memberships(id) on delete cascade,
  action text not null check (action in ('assigned','deactivated','reactivated','replaced')),
  actor_user_id uuid references auth.users(id),
  note text,
  created_at timestamptz not null default now()
);

-- 9. Nouveaux venus / Visiteurs provisoires (Suivi des nouveaux)
create table if not exists public.visitors (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  last_name text not null,
  first_name text not null,
  phone text,
  marital_status text,
  profession text,
  first_visit_date date not null default current_date,
  invited_by text,
  address_quarter text,
  commune text,
  target_cell_id uuid references public.cells(id) on delete set null,
  status text not null default 'provisional' check (status in ('provisional','oriented','converted','archived')),
  converted_membership_id uuid references public.church_memberships(id) on delete set null,
  notes text,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_visitors_church_status on public.visitors(church_id, status);

create table if not exists public.visitor_followups (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  visitor_id uuid not null references public.visitors(id) on delete cascade,
  followup_date date not null default current_date,
  status text not null check (status in ('P','A','E')),
  excuse_reason text,
  comment text,
  recorded_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  check ((status = 'E' and nullif(trim(excuse_reason),'') is not null) or status <> 'E'),
  unique(church_id, visitor_id, followup_date)
);

-- 10. Comptage global des cultes (Ordre & Accueil) — indépendant du pointage nominatif
create table if not exists public.worship_counts (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  service_date date not null default current_date,
  service_title text not null default 'Culte du dimanche',
  men_count int not null default 0 check (men_count >= 0),
  women_count int not null default 0 check (women_count >= 0),
  children_count int not null default 0 check (children_count >= 0),
  visitors_count int not null default 0 check (visitors_count >= 0),
  observations text,
  recorded_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create index if not exists idx_worship_counts_church_date on public.worship_counts(church_id, service_date desc);

-- 11. Activités & réunions
create table if not exists public.activities (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  department_id uuid references public.departments(id) on delete set null,
  cell_id uuid references public.cells(id) on delete set null,
  title text not null,
  activity_date date not null default current_date,
  location text,
  description text,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

-- 12. Enrichissement attendance_records + historique des corrections
alter table public.attendance_records
  add column if not exists updated_at timestamptz not null default now(),
  add column if not exists updated_by uuid references auth.users(id);

create table if not exists public.attendance_audit (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  attendance_id uuid not null references public.attendance_records(id) on delete cascade,
  old_status text,
  new_status text not null,
  old_reason text,
  new_reason text,
  changed_by uuid not null references auth.users(id),
  changed_at timestamptz not null default now()
);

-- 13. Rapports d'activité & validation pastorale
create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  report_type text not null check (report_type in ('department','cell','worship','followup','finance','secretariat','general')),
  department_id uuid references public.departments(id) on delete set null,
  cell_id uuid references public.cells(id) on delete set null,
  report_date date not null default current_date,
  subject text not null,
  location text,
  observations text,
  summary text not null,
  participants_count int not null default 0 check (participants_count >= 0),
  status text not null default 'submitted' check (status in ('submitted','reviewed','validated','archived')),
  submitted_by uuid not null references auth.users(id),
  validated_by uuid references auth.users(id),
  validated_at timestamptz,
  attachment_url text,
  created_at timestamptz not null default now()
);

-- 14. Enrichissement annonces (dates début/expiration + priorité)
alter table public.announcements
  add column if not exists starts_at timestamptz not null default now(),
  add column if not exists priority text not null default 'normal' check (priority in ('normal','important')),
  add column if not exists archived boolean not null default false;

create or replace view public.active_announcements as
select *
from public.announcements
where archived = false
  and starts_at <= now()
  and (expires_at is null or expires_at > now());

-- 15. Planning des cultes et activités (Dirigeant & Prédicateur indépendants des rôles admin)
create table if not exists public.service_plannings (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  service_date date not null,
  service_title text not null default 'Culte principal',
  leader_membership_id uuid references public.church_memberships(id) on delete set null,
  preacher_membership_id uuid references public.church_memberships(id) on delete set null,
  notes text,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_plannings_church_date on public.service_plannings(church_id, service_date desc);

-- 16. Finances & justificatifs (mode dîme nominatif / anonyme strictement appliqué)
create table if not exists public.financial_transactions (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  tx_type text not null check (tx_type in ('income','expense')),
  category text not null check (category in (
    'dimes','offrandes','actions_de_grace','dons','projets',
    'charges','materiel','social','evenements','soutien_levites','autres'
  )),
  amount numeric(14,2) not null check (amount > 0),
  currency text not null default 'XOF',
  tx_date date not null default current_date,
  description text,
  receipt_url text,
  member_membership_id uuid references public.church_memberships(id) on delete set null,
  is_anonymous_tithe boolean not null default false,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create index if not exists idx_finances_church_date on public.financial_transactions(church_id, tx_date desc);

-- Trigger garantissant qu'en mode anonyme aucune dîme ne conserve un member_membership_id
create or replace function public.enforce_tithe_privacy()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_mode text;
begin
  if new.category = 'dimes' then
    select tithe_mode into v_mode from public.churches where id = new.church_id;
    if v_mode = 'anonyme' then
      new.member_membership_id := null;
      new.is_anonymous_tithe := true;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_enforce_tithe_privacy on public.financial_transactions;
create trigger trg_enforce_tithe_privacy
before insert or update on public.financial_transactions
for each row execute function public.enforce_tithe_privacy();

-- 17. Discussions en temps réel & contenus partagés
create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  scope_type text not null check (scope_type in ('church','department','cell','private')),
  department_id uuid references public.departments(id) on delete cascade,
  cell_id uuid references public.cells(id) on delete cascade,
  title text not null,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.conversation_messages (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_user_id uuid not null references auth.users(id) on delete cascade,
  sender_name text not null,
  body text,
  link_url text,
  link_type text check (link_type in ('youtube','drive','video','other') or link_type is null),
  created_at timestamptz not null default now()
);

create index if not exists idx_messages_conversation on public.conversation_messages(conversation_id, created_at desc);

-- 18. Notifications internes (sans notifications d'anniversaire)
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  target_user_id uuid references auth.users(id) on delete cascade,
  target_role text,
  category text not null check (category in (
    'annonce','planning','responsabilite','rapport','absence','relance','message','suivi','bilan'
  )),
  title text not null,
  body text not null,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

-- 19. Journal d'audit centralisé
create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  church_id uuid not null references public.churches(id) on delete cascade,
  actor_user_id uuid references auth.users(id) on delete set null,
  actor_role text,
  scope text,
  action text not null,
  entity_type text,
  entity_id uuid,
  details jsonb default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_audit_church_created on public.audit_logs(church_id, created_at desc);

-- ============================================================================
-- 20. Fonctions de vérification d'autorisations (SECURITY DEFINER)
-- ============================================================================

create or replace function public.has_active_responsibility(p_church uuid, p_type text)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1
    from public.responsibility_sessions rs
    join public.church_memberships m on m.id = rs.responsible_membership_id
    where rs.church_id = p_church
      and m.user_id = auth.uid()
      and m.status = 'active'
      and rs.active = true
      and lower(rs.responsibility_type) = lower(p_type)
  );
$$;

create or replace function public.is_church_secretary(p_church uuid)
returns boolean language sql stable security definer set search_path = public
as $$
  select public.is_church_pastor(p_church)
      or public.has_active_responsibility(p_church, 'secretaire')
      or exists(select 1 from public.church_memberships m where m.church_id=p_church and m.user_id=auth.uid() and m.role_code='02' and m.status='active');
$$;

create or replace function public.is_church_treasurer(p_church uuid)
returns boolean language sql stable security definer set search_path = public
as $$
  select public.is_church_pastor(p_church)
      or public.has_active_responsibility(p_church, 'tresorier')
      or exists(select 1 from public.church_memberships m where m.church_id=p_church and m.user_id=auth.uid() and m.role_code='04' and m.status='active');
$$;

create or replace function public.is_church_usher(p_church uuid)
returns boolean language sql stable security definer set search_path = public
as $$
  select public.is_church_pastor(p_church)
      or public.has_active_responsibility(p_church, 'ordre_accueil');
$$;

create or replace function public.is_church_followup(p_church uuid)
returns boolean language sql stable security definer set search_path = public
as $$
  select public.is_church_pastor(p_church)
      or public.has_active_responsibility(p_church, 'suivi_nouveaux');
$$;

create or replace function public.is_department_leader(p_church uuid, p_dept uuid)
returns boolean language sql stable security definer set search_path = public
as $$
  select public.is_church_pastor(p_church) or exists (
    select 1
    from public.responsibility_sessions rs
    join public.church_memberships m on m.id = rs.responsible_membership_id
    where rs.church_id = p_church
      and rs.department_id = p_dept
      and m.user_id = auth.uid()
      and rs.active = true
  );
$$;

create or replace function public.is_cell_leader(p_church uuid, p_cell uuid)
returns boolean language sql stable security definer set search_path = public
as $$
  select public.is_church_pastor(p_church) or exists (
    select 1
    from public.responsibility_sessions rs
    join public.church_memberships m on m.id = rs.responsible_membership_id
    where rs.church_id = p_church
      and rs.cell_id = p_cell
      and m.user_id = auth.uid()
      and rs.active = true
  );
$$;

-- Mise à jour du rôle d'un membre en gardant son stable_number inchangé
create or replace function public.recompute_member_role_code(p_membership uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_m record;
  v_initials text;
  v_new_role text := '05';
  v_has_any boolean := false;
begin
  select m.*, c.initials into v_m
  from public.church_memberships m
  join public.churches c on c.id = m.church_id
  where m.id = p_membership;

  if not found then return; end if;

  if v_m.role_code = '01' then
    return; -- Le pasteur reste 01
  end if;

  select exists(
    select 1 from public.responsibility_sessions
    where responsible_membership_id = p_membership and active = true
  ) into v_has_any;

  if exists(
    select 1 from public.responsibility_sessions
    where responsible_membership_id = p_membership and active = true and lower(responsibility_type) = 'secretaire'
  ) then
    v_new_role := '02';
  elsif exists(
    select 1 from public.responsibility_sessions
    where responsible_membership_id = p_membership and active = true and lower(responsibility_type) = 'tresorier'
  ) then
    v_new_role := '04';
  elsif v_has_any then
    v_new_role := '03';
  else
    v_new_role := '05';
  end if;

  v_initials := upper(v_m.initials);
  update public.church_memberships
  set role_code = v_new_role,
      member_code = v_initials || '-' || v_new_role || '-' || lpad(coalesce(stable_number, member_number)::text, 4, '0'),
      updated_at = now()
  where id = p_membership;
end;
$$;

-- ============================================================================
-- 21. RPC métier (création Église, membre anti-doublon, sessions, transferts, etc.)
-- ============================================================================

-- Recherche d'Église par code OU nom (renvoie uniquement les données publiques d'identité visuelle)
create or replace function public.find_church_by_code(p_code text)
returns jsonb
language sql stable security definer set search_path = public
as $$
  select jsonb_build_object(
    'id', id,
    'name', name,
    'code', code,
    'initials', initials,
    'logo_url', logo_url,
    'primary_color', primary_color,
    'accent_color', accent_color,
    'background_color', background_color,
    'button_color', button_color,
    'menu_color', menu_color,
    'icon_color', icon_color,
    'active_color', active_color,
    'cell_term', cell_term,
    'tithe_mode', tithe_mode
  )
  from public.churches
  where upper(code) = upper(trim(p_code))
     or lower(name) like '%' || lower(trim(p_code)) || '%'
  order by case when upper(code) = upper(trim(p_code)) then 0 else 1 end
  limit 1;
$$;

-- Création autonome d'une nouvelle Église par un pasteur connecté
create or replace function public.create_church_with_pastor(
  p_name text,
  p_code text,
  p_initials text,
  p_cell_term text default 'Cellule',
  p_tithe_mode text default 'nominatif',
  p_pastor_full_name text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_church_id uuid;
  v_num bigint;
  v_member_code text;
  v_name text;
begin
  if v_uid is null then
    raise exception 'Authentification requise pour créer une Église.';
  end if;

  v_name := coalesce(nullif(trim(p_pastor_full_name), ''), 'Pasteur');

  insert into public.profiles (id, full_name, email)
  values (v_uid, v_name, (select email from auth.users where id = v_uid))
  on conflict (id) do update set full_name = coalesce(public.profiles.full_name, excluded.full_name);

  insert into public.churches (name, code, initials, cell_term, tithe_mode, pastor_user_id)
  values (trim(p_name), upper(trim(p_code)), upper(trim(p_initials)), coalesce(nullif(trim(p_cell_term),''),'Cellule'), p_tithe_mode, v_uid)
  returning id into v_church_id;

  v_num := public.next_church_counter(v_church_id, 'member_number');
  v_member_code := upper(trim(p_initials)) || '-01-' || lpad(v_num::text, 4, '0');

  insert into public.church_memberships (church_id, user_id, stable_number, member_code, role_code, full_name, email, status)
  values (v_church_id, v_uid, v_num, v_member_code, '01', v_name, (select email from auth.users where id = v_uid), 'active');

  -- Créer le canal général de discussion de l'Église
  insert into public.conversations (church_id, scope_type, title, created_by)
  values (v_church_id, 'church', 'Général — ' || trim(p_name), v_uid);

  insert into public.audit_logs (church_id, actor_user_id, actor_role, scope, action, entity_type, entity_id, details)
  values (v_church_id, v_uid, '01', 'church', 'create_church', 'churches', v_church_id, jsonb_build_object('name', trim(p_name), 'code', upper(trim(p_code))));

  return jsonb_build_object('church_id', v_church_id, 'member_code', v_member_code, 'code', upper(trim(p_code)));
end;
$$;

-- Enregistrement sécurisé d'un membre avec détection anti-doublon et matricule atomique
create or replace function public.register_member_safe(
  p_church uuid,
  p_first_name text,
  p_last_name text,
  p_phone text default null,
  p_gender text default null,
  p_birth_date date default null,
  p_address_quarter text default null,
  p_commune text default null,
  p_marital_status text default null,
  p_children_count int default null,
  p_profession text default null,
  p_consent boolean default false,
  p_cell_id uuid default null,
  p_department_id uuid default null,
  p_origin_visitor_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_existing uuid;
  v_initials text;
  v_num bigint;
  v_code text;
  v_full_name text;
  v_membership_id uuid;
begin
  if not (public.is_church_pastor(p_church)
          or public.is_church_secretary(p_church)
          or (p_cell_id is not null and public.is_cell_leader(p_church, p_cell_id))
          or (p_department_id is not null and public.is_department_leader(p_church, p_department_id))) then
    raise exception 'Autorisation insuffisante pour enregistrer un membre.';
  end if;

  v_full_name := trim(coalesce(p_first_name,'') || ' ' || coalesce(p_last_name,''));
  if v_full_name = '' then
    raise exception 'Le nom et le prénom sont obligatoires.';
  end if;

  -- Vérification anti-doublon dans la même Église
  select id into v_existing
  from public.church_memberships
  where church_id = p_church
    and lower(trim(coalesce(full_name,''))) = lower(v_full_name)
    and (nullif(trim(p_phone),'') is null or phone = trim(p_phone))
  limit 1;

  if v_existing is not null then
    return jsonb_build_object('status', 'duplicate', 'membership_id', v_existing, 'message', 'Une fiche existe déjà pour cette personne.');
  end if;

  select upper(initials) into v_initials from public.churches where id = p_church;
  v_num := public.next_church_counter(p_church, 'member_number');
  v_code := v_initials || '-05-' || lpad(v_num::text, 4, '0');

  insert into public.church_memberships (
    church_id, user_id, stable_number, member_code, role_code,
    first_name, last_name, full_name, phone, gender, birth_date,
    address_quarter, commune, marital_status, children_count, profession,
    consent_optional_data, origin_visitor_id, status
  )
  values (
    p_church, null, v_num, v_code, '05',
    trim(p_first_name), trim(p_last_name), v_full_name, nullif(trim(p_phone),''), p_gender, p_birth_date,
    nullif(trim(p_address_quarter),''), nullif(trim(p_commune),''), nullif(trim(p_marital_status),''), p_children_count, nullif(trim(p_profession),''),
    p_consent, p_origin_visitor_id, 'active'
  )
  returning id into v_membership_id;

  if p_cell_id is not null then
    insert into public.member_cell (church_id, membership_id, cell_id)
    values (p_church, v_membership_id, p_cell_id)
    on conflict (membership_id) do nothing;
  end if;

  if p_department_id is not null then
    insert into public.member_departments (church_id, membership_id, department_id)
    values (p_church, v_membership_id, p_department_id)
    on conflict do nothing;
  end if;

  insert into public.audit_logs (church_id, actor_user_id, scope, action, entity_type, entity_id, details)
  values (p_church, v_uid, 'members', 'register_member', 'church_memberships', v_membership_id, jsonb_build_object('member_code', v_code, 'full_name', v_full_name));

  return jsonb_build_object('status', 'created', 'membership_id', v_membership_id, 'member_code', v_code);
end;
$$;

-- Attribution d'une responsabilité (pasteur uniquement) générant un code de session unique
create or replace function public.assign_responsibility(
  p_church uuid,
  p_membership_id uuid,
  p_type text,
  p_title text default null,
  p_department_id uuid default null,
  p_cell_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_initials text;
  v_prefix text;
  v_num bigint;
  v_session_code text;
  v_session_id uuid;
  v_member_code text;
begin
  if not public.is_church_pastor(p_church) then
    raise exception 'Seul le pasteur peut attribuer une responsabilité.';
  end if;

  select upper(initials) into v_initials from public.churches where id = p_church;
  v_prefix := case lower(trim(p_type))
    when 'secretaire' then 'SEC'
    when 'tresorier' then 'TRE'
    when 'departement' then 'DEP'
    when 'cellule' then 'CEL'
    when 'ordre_accueil' then 'ORD'
    when 'suivi_nouveaux' then 'SUI'
    else 'RSP'
  end;

  v_num := public.next_church_counter(p_church, 'session_' || v_prefix);
  v_session_code := v_initials || '-' || v_prefix || '-' || lpad(v_num::text, 3, '0');

  insert into public.responsibility_sessions (
    church_id, session_code, responsibility_type, title,
    department_id, cell_id, responsible_membership_id, active, created_by
  )
  values (
    p_church, v_session_code, lower(trim(p_type)), coalesce(nullif(trim(p_title),''), p_type),
    p_department_id, p_cell_id, p_membership_id, true, auth.uid()
  )
  returning id into v_session_id;

  perform public.recompute_member_role_code(p_membership_id);

  select member_code into v_member_code from public.church_memberships where id = p_membership_id;

  insert into public.responsibility_history (church_id, session_id, membership_id, action, actor_user_id, note)
  values (p_church, v_session_id, p_membership_id, 'assigned', auth.uid(), 'Code session : ' || v_session_code);

  insert into public.audit_logs (church_id, actor_user_id, actor_role, scope, action, entity_type, entity_id, details)
  values (p_church, auth.uid(), '01', 'responsibilities', 'assign', 'responsibility_sessions', v_session_id, jsonb_build_object('session_code', v_session_code, 'member_code', v_member_code, 'type', p_type));

  return jsonb_build_object('session_id', v_session_id, 'session_code', v_session_code, 'member_code', v_member_code);
end;
$$;

-- Fin ou réactivation d'une responsabilité (pasteur uniquement)
create or replace function public.set_responsibility_active(
  p_session_id uuid,
  p_active boolean,
  p_note text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rs record;
begin
  select * into v_rs from public.responsibility_sessions where id = p_session_id;
  if not found then raise exception 'Session introuvable.'; end if;
  if not public.is_church_pastor(v_rs.church_id) then
    raise exception 'Seul le pasteur peut modifier une responsabilité.';
  end if;

  update public.responsibility_sessions
  set active = p_active,
      deactivated_at = case when p_active then null else now() end,
      deactivated_by = case when p_active then null else auth.uid() end,
      notes = coalesce(p_note, notes)
  where id = p_session_id;

  perform public.recompute_member_role_code(v_rs.responsible_membership_id);

  insert into public.responsibility_history (church_id, session_id, membership_id, action, actor_user_id, note)
  values (v_rs.church_id, p_session_id, v_rs.responsible_membership_id, case when p_active then 'reactivated' else 'deactivated' end, auth.uid(), p_note);
end;
$$;

-- Affectation stricte à une seule cellule (bloque si déjà dans une autre cellule)
create or replace function public.assign_member_to_cell(p_church uuid, p_membership_id uuid, p_cell_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_existing_cell uuid;
  v_existing_name text;
begin
  if not (public.is_church_pastor(p_church) or public.is_cell_leader(p_church, p_cell_id)) then
    raise exception 'Autorisation insuffisante.';
  end if;

  select mc.cell_id, c.name into v_existing_cell, v_existing_name
  from public.member_cell mc
  join public.cells c on c.id = mc.cell_id
  where mc.membership_id = p_membership_id;

  if v_existing_cell is not null and v_existing_cell <> p_cell_id then
    raise exception 'Ce membre appartient déjà à la cellule « % ». Un transfert doit être autorisé par le pasteur.', v_existing_name;
  end if;

  insert into public.member_cell (church_id, membership_id, cell_id)
  values (p_church, p_membership_id, p_cell_id)
  on conflict (membership_id) do nothing;

  return jsonb_build_object('status', 'ok');
end;
$$;

-- Approbation d'un transfert de cellule (pasteur uniquement)
create or replace function public.approve_cell_transfer(p_request_id uuid, p_approve boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_req record;
begin
  select * into v_req from public.cell_transfer_requests where id = p_request_id;
  if not found then raise exception 'Demande introuvable.'; end if;
  if not public.is_church_pastor(v_req.church_id) then
    raise exception 'Seul le pasteur peut autoriser un transfert de cellule.';
  end if;

  update public.cell_transfer_requests
  set status = case when p_approve then 'approved' else 'rejected' end,
      reviewed_by = auth.uid(),
      reviewed_at = now()
  where id = p_request_id;

  if p_approve then
    insert into public.member_cell (church_id, membership_id, cell_id, assigned_at)
    values (v_req.church_id, v_req.membership_id, v_req.to_cell_id, now())
    on conflict (membership_id) do update set cell_id = excluded.cell_id, assigned_at = now();
  end if;

  insert into public.audit_logs (church_id, actor_user_id, actor_role, scope, action, entity_type, entity_id, details)
  values (v_req.church_id, auth.uid(), '01', 'cells', case when p_approve then 'transfer_approved' else 'transfer_rejected' end, 'cell_transfer_requests', p_request_id, jsonb_build_object('to_cell_id', v_req.to_cell_id));
end;
$$;

-- Conversion d'un nouveau venu provisoire en membre officiel sans doublon
create or replace function public.convert_visitor_to_member(p_visitor_id uuid, p_cell_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_vis record;
  v_res jsonb;
  v_member_id uuid;
begin
  select * into v_vis from public.visitors where id = p_visitor_id;
  if not found then raise exception 'Fiche provisoire introuvable.'; end if;
  if not (public.is_church_pastor(v_vis.church_id) or public.is_cell_leader(v_vis.church_id, p_cell_id)) then
    raise exception 'Seul le responsable de cellule ou le pasteur peut officialiser cette inscription.';
  end if;

  if v_vis.status = 'converted' and v_vis.converted_membership_id is not null then
    return jsonb_build_object('status', 'already_converted', 'membership_id', v_vis.converted_membership_id);
  end if;

  v_res := public.register_member_safe(
    p_church => v_vis.church_id,
    p_first_name => v_vis.first_name,
    p_last_name => v_vis.last_name,
    p_phone => v_vis.phone,
    p_address_quarter => v_vis.address_quarter,
    p_commune => v_vis.commune,
    p_marital_status => v_vis.marital_status,
    p_profession => v_vis.profession,
    p_cell_id => p_cell_id,
    p_origin_visitor_id => v_vis.id
  );

  v_member_id := (v_res->>'membership_id')::uuid;

  update public.visitors
  set status = 'converted',
      target_cell_id = p_cell_id,
      converted_membership_id = v_member_id,
      updated_at = now()
  where id = p_visitor_id;

  return jsonb_build_object('status', 'converted', 'membership_id', v_member_id, 'member_code', v_res->>'member_code');
end;
$$;

-- Détection automatique des nouveaux venus réguliers (seuil configurable par le pasteur)
create or replace function public.get_regular_visitors(p_church uuid)
returns table (
  visitor_id uuid,
  full_name text,
  phone text,
  first_visit_date date,
  recent_presences bigint,
  recent_meetings bigint
)
language sql stable security definer set search_path = public
as $$
  with cfg as (
    select regularity_threshold_days, regularity_min_presences, regularity_window_meetings
    from public.churches where id = p_church
  ),
  ranked as (
    select vf.visitor_id,
           vf.status,
           row_number() over (partition by vf.visitor_id order by vf.followup_date desc) as rn
    from public.visitor_followups vf
    where vf.church_id = p_church
  )
  select v.id,
         v.first_name || ' ' || v.last_name,
         v.phone,
         v.first_visit_date,
         count(*) filter (where r.status = 'P') as recent_presences,
         count(*) as recent_meetings
  from public.visitors v
  cross join cfg
  join ranked r on r.visitor_id = v.id and r.rn <= cfg.regularity_window_meetings
  where v.church_id = p_church
    and v.status in ('provisional','oriented')
    and (current_date - v.first_visit_date) >= cfg.regularity_threshold_days
  group by v.id, v.first_name, v.last_name, v.phone, v.first_visit_date, cfg.regularity_min_presences
  having count(*) filter (where r.status = 'P') >= cfg.regularity_min_presences;
$$;

-- Pointage P/A/E avec historique des corrections et motif obligatoire si 'E'
create or replace function public.upsert_attendance(
  p_church uuid,
  p_membership_id uuid,
  p_activity_type text,
  p_activity_id uuid,
  p_date date,
  p_status text,
  p_excuse_reason text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_existing record;
  v_id uuid;
begin
  if p_status not in ('P','A','E') then
    raise exception 'Statut invalide (P, A ou E attendu).';
  end if;
  if p_status = 'E' and nullif(trim(coalesce(p_excuse_reason,'')),'') is null then
    raise exception 'Le motif est obligatoire pour une absence excusée (E).';
  end if;

  if not (public.is_church_pastor(p_church)
          or public.is_church_secretary(p_church)
          or (p_activity_type = 'cell' and p_activity_id is not null and public.is_cell_leader(p_church, p_activity_id))
          or (p_activity_type = 'department' and p_activity_id is not null and public.is_department_leader(p_church, p_activity_id))) then
    raise exception 'Autorisation insuffisante pour effectuer ce pointage.';
  end if;

  select * into v_existing
  from public.attendance_records
  where church_id = p_church
    and membership_id = p_membership_id
    and activity_type = p_activity_type
    and activity_id is not distinct from p_activity_id
    and attendance_date = p_date;

  if found then
    update public.attendance_records
    set status = p_status,
        excuse_reason = case when p_status = 'E' then trim(p_excuse_reason) else null end,
        updated_at = now(),
        updated_by = auth.uid()
    where id = v_existing.id
    returning id into v_id;

    insert into public.attendance_audit (church_id, attendance_id, old_status, new_status, old_reason, new_reason, changed_by)
    values (p_church, v_id, v_existing.status, p_status, v_existing.excuse_reason, p_excuse_reason, auth.uid());
  else
    insert into public.attendance_records (church_id, membership_id, activity_type, activity_id, attendance_date, status, excuse_reason, recorded_by)
    values (p_church, p_membership_id, p_activity_type, p_activity_id, p_date, p_status, case when p_status = 'E' then trim(p_excuse_reason) else null end, auth.uid())
    returning id into v_id;
  end if;

  return v_id;
end;
$$;

-- Statistiques globales réelles pour le tableau de bord
create or replace function public.get_church_dashboard_stats(p_church uuid)
returns jsonb
language plpgsql
stable security definer set search_path = public
as $$
declare
  v_members bigint;
  v_depts bigint;
  v_cells bigint;
  v_visitors bigint;
  v_income numeric;
  v_expense numeric;
  v_worship_total bigint;
  v_pending_reports bigint;
begin
  if not public.is_church_member(p_church) then
    raise exception 'Accès refusé à cette Église.';
  end if;

  select count(*) into v_members from public.church_memberships where church_id = p_church and status = 'active';
  select count(*) into v_depts from public.departments where church_id = p_church and archived_at is null;
  select count(*) into v_cells from public.cells where church_id = p_church and archived_at is null;
  select count(*) into v_visitors from public.visitors where church_id = p_church and status in ('provisional','oriented');
  select count(*) into v_pending_reports from public.reports where church_id = p_church and status = 'submitted';
  select coalesce(sum(men_count + women_count + children_count + visitors_count),0) into v_worship_total
    from public.worship_counts where church_id = p_church and service_date >= (current_date - 30);

  if public.is_church_pastor(p_church) or public.is_church_treasurer(p_church) then
    select coalesce(sum(amount),0) into v_income from public.financial_transactions where church_id = p_church and tx_type = 'income';
    select coalesce(sum(amount),0) into v_expense from public.financial_transactions where church_id = p_church and tx_type = 'expense';
  else
    v_income := null;
    v_expense := null;
  end if;

  return jsonb_build_object(
    'members_count', v_members,
    'departments_count', v_depts,
    'cells_count', v_cells,
    'visitors_count', v_visitors,
    'pending_reports_count', v_pending_reports,
    'worship_last_30_days', v_worship_total,
    'total_income', v_income,
    'total_expense', v_expense,
    'balance', case when v_income is not null then (v_income - v_expense) else null end
  );
end;
$$;

-- ============================================================================
-- 22. Politiques Row Level Security (RLS) complètes par Église et par rôle
-- ============================================================================

alter table public.cell_transfer_requests enable row level security;
alter table public.responsibility_history enable row level security;
alter table public.visitors enable row level security;
alter table public.visitor_followups enable row level security;
alter table public.worship_counts enable row level security;
alter table public.activities enable row level security;
alter table public.attendance_audit enable row level security;
alter table public.reports enable row level security;
alter table public.service_plannings enable row level security;
alter table public.financial_transactions enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_messages enable row level security;
alter table public.notifications enable row level security;
alter table public.audit_logs enable row level security;

-- Churches : pasteur modifie identité visuelle & paramètres
drop policy if exists "pastor updates own church" on public.churches;
create policy "pastor updates own church" on public.churches
  for update using (public.is_church_pastor(id)) with check (public.is_church_pastor(id));

-- Church memberships : lecture large dans son Église pour les rôles autorisés, édition restreinte
drop policy if exists "membership visible in own church" on public.church_memberships;
create policy "membership visible in own church" on public.church_memberships
  for select using (
    user_id = auth.uid()
    or public.is_church_pastor(church_id)
    or public.is_church_secretary(church_id)
    or public.is_church_member(church_id)
  );

drop policy if exists "pastor manages memberships" on public.church_memberships;
create policy "pastor manages memberships" on public.church_memberships
  for all using (public.is_church_pastor(church_id)) with check (public.is_church_pastor(church_id));

-- Member departments & member cell
drop policy if exists "members read member_departments" on public.member_departments;
create policy "members read member_departments" on public.member_departments
  for select using (public.is_church_member(church_id));

drop policy if exists "leaders manage member_departments" on public.member_departments;
create policy "leaders manage member_departments" on public.member_departments
  for all using (public.is_church_pastor(church_id) or public.is_department_leader(church_id, department_id))
  with check (public.is_church_pastor(church_id) or public.is_department_leader(church_id, department_id));

drop policy if exists "members read member_cell" on public.member_cell;
create policy "members read member_cell" on public.member_cell
  for select using (public.is_church_member(church_id));

drop policy if exists "pastor manages member_cell" on public.member_cell;
create policy "pastor manages member_cell" on public.member_cell
  for all using (public.is_church_pastor(church_id)) with check (public.is_church_pastor(church_id));

-- Cell transfer requests
drop policy if exists "cell transfers visible" on public.cell_transfer_requests;
create policy "cell transfers visible" on public.cell_transfer_requests
  for select using (public.is_church_pastor(church_id) or requested_by = auth.uid());

drop policy if exists "leaders create cell transfer" on public.cell_transfer_requests;
create policy "leaders create cell transfer" on public.cell_transfer_requests
  for insert with check (public.is_church_member(church_id) and requested_by = auth.uid());

-- Responsibility history
drop policy if exists "pastor reads resp history" on public.responsibility_history;
create policy "pastor reads resp history" on public.responsibility_history
  for select using (public.is_church_pastor(church_id));

-- Visitors & followups (Suivi des nouveaux, Pasteur, Responsables de cellule)
drop policy if exists "followup visitors read" on public.visitors;
create policy "followup visitors read" on public.visitors
  for select using (
    public.is_church_pastor(church_id)
    or public.is_church_followup(church_id)
    or (target_cell_id is not null and public.is_cell_leader(church_id, target_cell_id))
    or public.is_church_usher(church_id)
  );

drop policy if exists "followup visitors write" on public.visitors;
create policy "followup visitors write" on public.visitors
  for all using (public.is_church_pastor(church_id) or public.is_church_followup(church_id) or public.is_church_usher(church_id))
  with check (public.is_church_pastor(church_id) or public.is_church_followup(church_id) or public.is_church_usher(church_id));

drop policy if exists "followup logs access" on public.visitor_followups;
create policy "followup logs access" on public.visitor_followups
  for all using (public.is_church_pastor(church_id) or public.is_church_followup(church_id))
  with check (public.is_church_pastor(church_id) or public.is_church_followup(church_id));

-- Worship counts (Ordre & Accueil, Pasteur, Secrétaire lecture)
drop policy if exists "worship counts read" on public.worship_counts;
create policy "worship counts read" on public.worship_counts
  for select using (public.is_church_pastor(church_id) or public.is_church_usher(church_id) or public.is_church_secretary(church_id));

drop policy if exists "worship counts write" on public.worship_counts;
create policy "worship counts write" on public.worship_counts
  for all using (public.is_church_pastor(church_id) or public.is_church_usher(church_id))
  with check (public.is_church_pastor(church_id) or public.is_church_usher(church_id));

-- Activities
drop policy if exists "activities read" on public.activities;
create policy "activities read" on public.activities
  for select using (public.is_church_member(church_id));

drop policy if exists "activities write" on public.activities;
create policy "activities write" on public.activities
  for all using (
    public.is_church_pastor(church_id)
    or public.is_church_secretary(church_id)
    or (department_id is not null and public.is_department_leader(church_id, department_id))
    or (cell_id is not null and public.is_cell_leader(church_id, cell_id))
  )
  with check (
    public.is_church_pastor(church_id)
    or public.is_church_secretary(church_id)
    or (department_id is not null and public.is_department_leader(church_id, department_id))
    or (cell_id is not null and public.is_cell_leader(church_id, cell_id))
  );

-- Attendance audit
drop policy if exists "attendance audit read" on public.attendance_audit;
create policy "attendance audit read" on public.attendance_audit
  for select using (public.is_church_pastor(church_id));

-- Reports
drop policy if exists "reports read" on public.reports;
create policy "reports read" on public.reports
  for select using (public.is_church_pastor(church_id) or submitted_by = auth.uid() or public.is_church_secretary(church_id));

drop policy if exists "reports insert" on public.reports;
create policy "reports insert" on public.reports
  for insert with check (public.is_church_member(church_id) and submitted_by = auth.uid());

drop policy if exists "reports update pastor" on public.reports;
create policy "reports update pastor" on public.reports
  for update using (public.is_church_pastor(church_id)) with check (public.is_church_pastor(church_id));

-- Announcements : secrétaire & pasteur gèrent
drop policy if exists "secretary manages announcements" on public.announcements;
create policy "secretary manages announcements" on public.announcements
  for all using (public.is_church_pastor(church_id) or public.is_church_secretary(church_id))
  with check (public.is_church_pastor(church_id) or public.is_church_secretary(church_id));

-- Service plannings
drop policy if exists "plannings read" on public.service_plannings;
create policy "plannings read" on public.service_plannings
  for select using (public.is_church_member(church_id));

drop policy if exists "plannings write" on public.service_plannings;
create policy "plannings write" on public.service_plannings
  for all using (public.is_church_pastor(church_id) or public.is_church_secretary(church_id))
  with check (public.is_church_pastor(church_id) or public.is_church_secretary(church_id));

-- Financial transactions (STRICT: Trésorier + Pasteur; membre voit UNIQUEMENT ses propres dîmes nominatives)
drop policy if exists "finances read" on public.financial_transactions;
create policy "finances read" on public.financial_transactions
  for select using (
    public.is_church_pastor(church_id)
    or public.is_church_treasurer(church_id)
    or (
      category = 'dimes'
      and is_anonymous_tithe = false
      and exists(
        select 1 from public.church_memberships m
        where m.id = member_membership_id and m.user_id = auth.uid()
      )
    )
  );

drop policy if exists "finances write" on public.financial_transactions;
create policy "finances write" on public.financial_transactions
  for all using (public.is_church_pastor(church_id) or public.is_church_treasurer(church_id))
  with check (public.is_church_pastor(church_id) or public.is_church_treasurer(church_id));

-- Conversations & messages (isolement strict par Église / département / cellule)
drop policy if exists "conversations read" on public.conversations;
create policy "conversations read" on public.conversations
  for select using (
    public.is_church_pastor(church_id)
    or (scope_type = 'church' and public.is_church_member(church_id))
    or (scope_type = 'department' and exists(
      select 1 from public.member_departments md
      join public.church_memberships m on m.id = md.membership_id
      where md.department_id = conversations.department_id and m.user_id = auth.uid()
    ))
    or (scope_type = 'cell' and exists(
      select 1 from public.member_cell mc
      join public.church_memberships m on m.id = mc.membership_id
      where mc.cell_id = conversations.cell_id and m.user_id = auth.uid()
    ))
  );

drop policy if exists "conversations insert" on public.conversations;
create policy "conversations insert" on public.conversations
  for insert with check (public.is_church_member(church_id));

drop policy if exists "messages read" on public.conversation_messages;
create policy "messages read" on public.conversation_messages
  for select using (
    exists(select 1 from public.conversations c where c.id = conversation_id)
  );

drop policy if exists "messages insert" on public.conversation_messages;
create policy "messages insert" on public.conversation_messages
  for insert with check (
    sender_user_id = auth.uid()
    and exists(select 1 from public.conversations c where c.id = conversation_id and c.church_id = conversation_messages.church_id)
  );

-- Notifications
drop policy if exists "notifications read" on public.notifications;
create policy "notifications read" on public.notifications
  for select using (
    public.is_church_member(church_id)
    and (target_user_id is null or target_user_id = auth.uid())
  );

drop policy if exists "notifications update read" on public.notifications;
create policy "notifications update read" on public.notifications
  for update using (target_user_id = auth.uid() or public.is_church_pastor(church_id));

drop policy if exists "notifications insert" on public.notifications;
create policy "notifications insert" on public.notifications
  for insert with check (public.is_church_member(church_id));

-- Audit logs (lecture pasteur uniquement, écriture via RPC/fonctions)
drop policy if exists "audit logs pastor read" on public.audit_logs;
create policy "audit logs pastor read" on public.audit_logs
  for select using (public.is_church_pastor(church_id));

-- Activation Realtime pour les messages et notifications
alter publication supabase_realtime add table public.conversation_messages;
alter publication supabase_realtime add table public.notifications;
