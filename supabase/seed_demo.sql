-- ============================================================================
-- DONNÉES DE DÉMONSTRATION (FICTIVES) — 2 Églises indépendantes
-- À exécuter UNIQUEMENT en environnement de test / développement.
-- Ne contient aucun mot de passe ni clé secrète.
-- ============================================================================

-- Église A : Mission Évangélique de la Victoire (Pasteur Guy)
insert into public.churches (
  id, name, code, initials, primary_color, accent_color, background_color,
  button_color, icon_color, active_color, cell_term, tithe_mode
)
values (
  '11111111-1111-1111-1111-111111111111',
  'Église A — Mission Évangélique de la Victoire',
  'MEV2026',
  'MEV',
  '#0F766E',
  '#F59E0B',
  '#F8FAFC',
  '#0F766E',
  '#0F766E',
  '#F59E0B',
  'Cellule',
  'nominatif'
)
on conflict (code) do nothing;

-- Église B : Assemblée Source de Grâce (Pasteur Éli)
insert into public.churches (
  id, name, code, initials, primary_color, accent_color, background_color,
  button_color, icon_color, active_color, cell_term, tithe_mode
)
values (
  '22222222-2222-2222-2222-222222222222',
  'Église B — Assemblée Source de Grâce',
  'ASG2026',
  'ASG',
  '#1E3A8A',
  '#10B981',
  '#F1F5F9',
  '#1E3A8A',
  '#1E3A8A',
  '#10B981',
  'Groupe de maison',
  'anonyme'
)
on conflict (code) do nothing;

-- Départements Église A
insert into public.departments (church_id, name, description, meeting_day, meeting_time)
values
  ('11111111-1111-1111-1111-111111111111', 'Louange & Adoration', 'Équipe musicale et chantre', 'Samedi', '16:00'),
  ('11111111-1111-1111-1111-111111111111', 'Intercession', 'Groupe de prière matinale', 'Mercredi', '05:30'),
  ('11111111-1111-1111-1111-111111111111', 'Jeunesse', 'Activités et enseignement des jeunes', 'Samedi', '14:30')
on conflict (church_id, name) do nothing;

-- Cellules Église A
insert into public.cells (church_id, name, location, meeting_day, meeting_time)
values
  ('11111111-1111-1111-1111-111111111111', 'Cellule Shalom', 'Quartier Adjouffou', 'Mardi', '19:00'),
  ('11111111-1111-1111-1111-111111111111', 'Cellule Béthel', 'Quartier Gonzagueville', 'Jeudi', '19:00')
on conflict (church_id, name) do nothing;

-- Départements Église B
insert into public.departments (church_id, name, description, meeting_day, meeting_time)
values
  ('22222222-2222-2222-2222-222222222222', 'Chorale Grâce', 'Direction de la louange', 'Vendredi', '18:30'),
  ('22222222-2222-2222-2222-222222222222', 'Action Sociale', 'Soutien aux familles', 'Samedi', '10:00')
on conflict (church_id, name) do nothing;

-- Groupes de maison Église B
insert into public.cells (church_id, name, location, meeting_day, meeting_time)
values
  ('22222222-2222-2222-2222-222222222222', 'Maison Espérance', 'Cocody Angré', 'Mercredi', '19:00'),
  ('22222222-2222-2222-2222-222222222222', 'Maison Lumière', 'Marcory Résidentiel', 'Vendredi', '19:30')
on conflict (church_id, name) do nothing;

-- Note : Pour créer le compte du pasteur de chaque Église, créez d'abord l'utilisateur
-- dans Supabase Auth → Users, puis reliez-le via la fonction RPC :
--   select public.create_church_with_pastor(...)
-- ou utilisez l'onglet "Créer mon Église (Pasteur)" directement dans l'application !
