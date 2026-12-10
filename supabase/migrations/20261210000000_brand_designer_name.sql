-- A brand's designer name for its public profile; profiles stay private.
-- Names that were only auto-filled from the email address are withheld.
create function public.get_brand_designer_name(p_brand_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select nullif(btrim(p.full_name), '')
  from public.brands b
  join public.profiles p on p.id = b.owner_id
  where b.id = p_brand_id
    and lower(p.full_name) <> split_part(lower(p.email), '@', 1);
$$;

revoke all on function public.get_brand_designer_name(uuid) from public;
grant execute on function public.get_brand_designer_name(uuid)
  to anon, authenticated;
