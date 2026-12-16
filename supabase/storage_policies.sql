-- ============================================================================
-- Politiques Supabase Storage — Bucket privé "church-assets"
-- Convention de chemin obligatoire :
--   <church_id>/logos/<fichier>
--   <church_id>/members/<fichier>
--   <church_id>/pastors/<fichier>
--   <church_id>/receipts/<fichier>
--   <church_id>/reports/<fichier>
-- ============================================================================

-- 1. Créer le bucket privé si inexistant
insert into storage.buckets (id, name, public)
values ('church-assets', 'church-assets', false)
on conflict (id) do nothing;

-- 2. Lecture : uniquement les membres actifs de l'Église concernée (dossier racine = church_id)
drop policy if exists "church assets read own church" on storage.objects;
create policy "church assets read own church"
on storage.objects for select
to authenticated
using (
  bucket_id = 'church-assets'
  and (
    -- Les justificatifs financiers ne sont lisibles que par le pasteur ou le trésorier
    (
      (storage.foldername(name))[2] = 'receipts'
      and (
        public.is_church_pastor(((storage.foldername(name))[1])::uuid)
        or public.is_church_treasurer(((storage.foldername(name))[1])::uuid)
      )
    )
    or (
      (storage.foldername(name))[2] <> 'receipts'
      and public.is_church_member(((storage.foldername(name))[1])::uuid)
    )
  )
);

-- 3. Écriture logo : pasteur uniquement
drop policy if exists "church assets upload logo" on storage.objects;
create policy "church assets upload logo"
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'church-assets'
  and (storage.foldername(name))[2] = 'logos'
  and public.is_church_pastor(((storage.foldername(name))[1])::uuid)
);

-- 4. Écriture justificatifs : pasteur ou trésorier
drop policy if exists "church assets upload receipts" on storage.objects;
create policy "church assets upload receipts"
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'church-assets'
  and (storage.foldername(name))[2] = 'receipts'
  and (
    public.is_church_pastor(((storage.foldername(name))[1])::uuid)
    or public.is_church_treasurer(((storage.foldername(name))[1])::uuid)
  )
);

-- 5. Écriture photos membres & rapports : membres autorisés de l'Église
drop policy if exists "church assets upload member files" on storage.objects;
create policy "church assets upload member files"
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'church-assets'
  and (storage.foldername(name))[2] in ('members','pastors','reports')
  and public.is_church_member(((storage.foldername(name))[1])::uuid)
);

-- 6. Suppression / remplacement logo ou fichiers : pasteur uniquement
drop policy if exists "church assets delete pastor" on storage.objects;
create policy "church assets delete pastor"
on storage.objects for delete
to authenticated
using (
  bucket_id = 'church-assets'
  and public.is_church_pastor(((storage.foldername(name))[1])::uuid)
);
