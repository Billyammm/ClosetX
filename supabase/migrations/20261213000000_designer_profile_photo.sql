-- Profile photo for designers.
--
-- The image lives in the existing public `design-images` bucket under the
-- owner's folder ({user_id}/profile/...); its insert policy already limits
-- uploads to approved designers. profiles_update_own limits these columns to
-- the caller's own row, and profiles stay readable only by their owner and
-- admins, so the photo is not shown publicly.

alter table public.profiles
  add column avatar_url text,
  add column avatar_path text;

grant update (avatar_url, avatar_path) on public.profiles to authenticated;
