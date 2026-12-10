-- A brand's designer photo for its public profile; profiles stay private.
-- Only approved designers can upload one, and only theirs is returned.
create function public.get_brand_designer_photo(p_brand_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select nullif(btrim(p.avatar_url), '')
  from public.brands b
  join public.profiles p on p.id = b.owner_id
  where b.id = p_brand_id
    and p.role = 'designer'
    and p.designer_status = 'approved';
$$;

revoke all on function public.get_brand_designer_photo(uuid) from public;
grant execute on function public.get_brand_designer_photo(uuid)
  to anon, authenticated;
