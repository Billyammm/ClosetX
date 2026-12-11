-- Catalog popularity in one RPC, computed in the database. The app used to
-- download every review row to average ratings, which PostgREST caps at 1000
-- rows, so past 1000 reviews the averages were silently wrong. One row per
-- published design; the app pages it. get_published_design_save_counts stays
-- for older app versions.

create function public.get_published_design_stats(p_brand_id uuid default null)
returns table (design_id uuid, save_count bigint, rating_average float8)
language sql
stable
security definer
set search_path = ''
as $$
  select
    d.id,
    (select count(*) from public.saved_designs s where s.design_id = d.id),
    (select avg(r.rating)::float8
       from public.design_reviews r where r.design_id = d.id)
  from public.designs d
  where d.is_published
    and d.review_status = 'approved'
    and (p_brand_id is null or d.brand_id = p_brand_id)
  order by d.id;
$$;

revoke all on function public.get_published_design_stats(uuid) from public;
grant execute on function public.get_published_design_stats(uuid)
  to anon, authenticated;
