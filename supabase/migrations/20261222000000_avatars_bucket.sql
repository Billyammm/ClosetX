-- Profile photos get their own public `avatars` bucket, separate from design
-- artwork in `design-images`. Path: {user_id}/avatar-{stamp}.{ext}.
-- Anyone can view; every signed-in account (shopper or designer) can write
-- only inside its own folder. 2 MB, PNG/JPEG/WebP.
--
-- Existing photos stay in design-images until scripts/move-avatars.mjs copies
-- them here and repoints profiles.avatar_url / avatar_path. The
-- design_images_insert_own_profile_photo policy is kept so installs still on
-- an older app version can keep uploading; drop it once everyone has updated.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 2097152, array['image/png', 'image/jpeg', 'image/webp'])
on conflict (id) do nothing;

create policy avatars_insert_own_folder
on storage.objects for insert to authenticated
with check (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

create policy avatars_update_own_folder
on storage.objects for update to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

create policy avatars_delete_own_folder
on storage.objects for delete to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);
