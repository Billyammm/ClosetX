-- S6: profile photo and brand logo links could point anywhere.
--
-- profiles.avatar_url (any user) and brands.logo_url (designers) accepted any
-- URL, so a tracking pixel or an image that never passed through Storage
-- could be shown on brand pages and in designers' inboxes. A user's write
-- must now point at this project's public Storage, inside the owner's folder:
--   <project>/storage/v1/object/public/{bucket}/{owner_id}/...
-- Photos: bucket avatars, or design-images ({id}/profile/, older app versions).
-- Logos: bucket design-images ({owner_id}/{brand_id}/brand/).
--
-- The project address comes from the caller's token (its iss claim is
-- <project>/auth/v1), so nothing project-specific is hardcoded. Server-side
-- writes (service role, e.g. scripts/move-avatars.mjs) and admins are not
-- checked. Clearing a photo or logo (null or '') is always allowed.
-- Existing values are left as they are; to find any outside Storage:
--   select id, avatar_url from profiles
--     where avatar_url not like '%/storage/v1/object/public/%';
--   select id, logo_url from brands
--     where logo_url not like '%/storage/v1/object/public/%';

begin;

create or replace function public.closetx_is_own_storage_url(
  p_url text,
  p_owner uuid,
  p_buckets text[]
)
returns boolean
language sql
stable
set search_path = ''
as $$
  select p_url is null
    or p_url = ''
    or (
      position('..' in p_url) = 0
      and exists (
        select 1
        from unnest(p_buckets) as buckets(bucket)
        where starts_with(
          p_url,
          regexp_replace(coalesce(auth.jwt() ->> 'iss', ''), '/auth/v1/?$', '')
            || '/storage/v1/object/public/' || buckets.bucket || '/'
            || p_owner::text || '/'
        )
      )
    );
$$;

create or replace function public.protect_profile_avatar_url()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (select auth.uid()) is not null
     and not public.is_closetx_admin()
     and new.avatar_url is distinct from old.avatar_url
     and not public.closetx_is_own_storage_url(
       new.avatar_url, new.id, array['avatars', 'design-images']
     ) then
    raise exception 'Profile photos must be uploaded to ClosetX.';
  end if;
  return new;
end;
$$;

create trigger profiles_protect_avatar_url
before update of avatar_url on public.profiles
for each row execute function public.protect_profile_avatar_url();

create or replace function public.protect_brand_logo_url()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (select auth.uid()) is null or public.is_closetx_admin() then
    return new;
  end if;
  if tg_op = 'UPDATE' and new.logo_url is not distinct from old.logo_url then
    return new;
  end if;
  if not public.closetx_is_own_storage_url(
    new.logo_url, new.owner_id, array['design-images']
  ) then
    raise exception 'Brand logos must be uploaded to ClosetX.';
  end if;
  return new;
end;
$$;

create trigger brands_protect_logo_url
before insert or update of logo_url on public.brands
for each row execute function public.protect_brand_logo_url();

revoke all on function public.protect_profile_avatar_url() from public, anon, authenticated;
revoke all on function public.protect_brand_logo_url() from public, anon, authenticated;

commit;
