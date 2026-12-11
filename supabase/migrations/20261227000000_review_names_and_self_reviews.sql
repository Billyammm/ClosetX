-- Low audit items: reviewer names, self-reviews, impersonating names.
--
-- 1. Reviewer names come from the reviewer's profile, never from the client.
--    The app sent sign-up metadata or, failing that, the part of the email
--    before the @, which every visitor could read; anyone could also post as
--    "ClosetX Admin". A name equal to the email prefix (or empty) shows as
--    "ClosetX shopper". Existing reviews are renamed the same way, without
--    touching their updated_at.
-- 2. Designers can no longer review their own designs. Existing self-reviews
--    are kept; to find them:
--      select r.id from design_reviews r join designs d on d.id = r.design_id
--        where r.user_id = d.designer_id;
-- 3. Question names (typed by the asker, guests too) cannot pretend to be
--    ClosetX staff. NOT VALID: existing questions are left alone.

begin;

create or replace function public.set_design_review_author_name()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.author_name := coalesce(
    (
      select case
        when nullif(btrim(p.full_name), '') is null
          or lower(btrim(p.full_name)) = split_part(lower(p.email), '@', 1)
          then null
        else left(btrim(p.full_name), 60)
      end
      from public.profiles p
      where p.id = new.user_id
    ),
    'ClosetX shopper'
  );
  return new;
end;
$$;

create trigger design_reviews_set_author_name
before insert or update on public.design_reviews
for each row execute function public.set_design_review_author_name();

alter table public.design_reviews disable trigger design_reviews_set_updated_at;
update public.design_reviews set author_name = author_name;
alter table public.design_reviews enable trigger design_reviews_set_updated_at;

revoke all on function public.set_design_review_author_name()
  from public, anon, authenticated;

drop policy design_reviews_create_own on public.design_reviews;
create policy design_reviews_create_own
on public.design_reviews for insert to authenticated
with check (
  user_id = (select auth.uid())
  and exists (
    select 1
    from public.designs
    where designs.id = design_reviews.design_id
      and designs.is_published
      and designs.designer_id <> (select auth.uid())
  )
);

alter table public.design_questions
  add constraint design_questions_asker_name_not_staff
  check (asker_name !~* 'closetx|\madmin(istrator)?\M|\mmoderator\M')
  not valid;

commit;
