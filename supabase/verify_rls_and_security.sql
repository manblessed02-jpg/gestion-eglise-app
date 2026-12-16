-- ============================================================================
-- Script de vérification des règles de sécurité RLS et d'intégrité métier
-- À exécuter dans Supabase SQL Editor pour auditer les 20 contrôles critiques.
-- ============================================================================

-- 1. Vérifier que RLS est activé sur TOUTES les tables métier du schéma public
select
  tablename,
  rowsecurity as rls_active
from pg_tables
where schemaname = 'public'
order by tablename;

-- 2. Lister toutes les politiques RLS configurées
select
  tablename,
  policyname,
  cmd,
  qual
from pg_policies
where schemaname = 'public'
order by tablename, policyname;

-- 3. Vérifier l'unicité des églises et leurs paramètres visuels indépendants
select id, name, code, initials, primary_color, accent_color, cell_term, tithe_mode
from public.churches;

-- 4. Vérifier qu'aucun membre n'est affecté à plus d'une cellule
select membership_id, count(*) as nb_cellules
from public.member_cell
group by membership_id
having count(*) > 1;

-- 5. Vérifier qu'en mode anonyme aucune dîme n'est rattachée à un membre
select ft.id, c.name, ft.tx_date, ft.amount, ft.member_membership_id, ft.is_anonymous_tithe
from public.financial_transactions ft
join public.churches c on c.id = ft.church_id
where ft.category = 'dimes'
  and c.tithe_mode = 'anonyme'
  and ft.member_membership_id is not null;

-- 6. Vérifier qu'aucune absence excusée (E) n'est enregistrée sans motif
select id, attendance_date, status, excuse_reason
from public.attendance_records
where status = 'E'
  and nullif(trim(coalesce(excuse_reason,'')),'') is null;

-- 7. Vérifier la présence des fonctions RPC critiques
select routine_name, security_type
from information_schema.routines
where routine_schema = 'public'
  and routine_name in (
    'find_church_by_code',
    'create_church_with_pastor',
    'register_member_safe',
    'assign_responsibility',
    'set_responsibility_active',
    'assign_member_to_cell',
    'approve_cell_transfer',
    'convert_visitor_to_member',
    'get_regular_visitors',
    'upsert_attendance',
    'get_church_dashboard_stats',
    'next_church_counter'
  )
order by routine_name;
