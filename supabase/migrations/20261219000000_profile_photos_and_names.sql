-- Every signed-in account can set its own profile photo and name.
--
-- The photo lives in the public `design-images` bucket under
-- {user_id}/profile/. The original insert policy only lets approved
-- designers upload; this one also lets shoppers and pending designers
-- upload into their own profile folder. Update/delete already allow the
-- owner's folder. Brand pages still show only approved designers' photos
-- (get_brand_designer_photo), and profiles stay readable only by their
-- owner and admins.

create policy design_images_insert_own_profile_photo
on storage.objects for insert to authenticated
with check (
  bucket_id = 'design-images'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and (storage.foldername(name))[2] = 'profile'
);

-- full_name is already updatable by its owner; cap its length on the server.
-- NOT VALID leaves existing rows alone and checks every new write.
alter table public.profiles
  add constraint profiles_full_name_length
  check (char_length(full_name) <= 100) not valid;
