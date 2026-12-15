-- Storage remove() only deletes files the caller can also SELECT. Without these
-- policies it deleted nothing and raised no error, so deleted designs, replaced
-- brand logos and replaced profile photos stayed online. Owners can read only
-- their own folder; public image links do not use these policies.
begin;

create policy design_images_select_own_folder
on storage.objects for select to authenticated
using (
  bucket_id = 'design-images'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

create policy avatars_select_own_folder
on storage.objects for select to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

commit;

-- Files left behind before this migration. Read-only: run it on its own in the
-- SQL Editor, then delete the listed files in Storage, never with SQL (that
-- leaves the files themselves behind). Files under an hour old are skipped,
-- because an upload may still be saving its row.
--
-- select o.bucket_id, o.name, o.created_at,
--        pg_size_pretty((o.metadata ->> 'size')::bigint) as size
-- from storage.objects o
-- where o.bucket_id in ('design-images', 'avatars')
--   and o.created_at < now() - interval '1 hour'
--   and not exists (
--     select 1 from public.designs d
--     where o.name in (d.thumbnail_path, d.front_image_path, d.back_image_path)
--        or strpos(concat_ws(' ', d.thumbnail_url, d.front_image_url, d.back_image_url), o.name) > 0
--   )
--   and not exists (
--     select 1 from public.brands b
--     where o.name = b.logo_path or strpos(b.logo_url, o.name) > 0
--   )
--   and not exists (
--     select 1 from public.profiles p
--     where o.name = p.avatar_path or strpos(p.avatar_url, o.name) > 0
--   )
-- order by o.bucket_id, o.name;
