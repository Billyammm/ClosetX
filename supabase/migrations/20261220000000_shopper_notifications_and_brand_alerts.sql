-- Shopper notifications: brand release alerts, app-update and inactivity
-- notices.
--
-- Reuses public.designer_application_notifications as the per-user feed.
-- Despite the name, designer_id is just the recipient's profile id, and its
-- RLS (read/mark own rows) and Realtime publication already fit shoppers.

begin;

-- 1. Release alerts are a flag on the follow. Unfollowing deletes the row,
--    so alerts stop with it.
alter table public.brand_follows
  add column notify_releases boolean not null default false;

grant insert (notify_releases) on public.brand_follows to authenticated;
grant update (notify_releases) on public.brand_follows to authenticated;

create policy brand_follows_owner_update
on public.brand_follows for update to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

-- 2. New notification kinds.
alter table public.designer_application_notifications
  add column brand_id uuid references public.brands (id) on delete cascade,
  add column brand_name text,
  add column dedupe_key text;

-- One row per recipient and key: a release per design, an update per version.
create unique index designer_application_notifications_dedupe_idx
  on public.designer_application_notifications (designer_id, dedupe_key)
  where dedupe_key is not null;

alter table public.designer_application_notifications
  drop constraint designer_application_notifications_notification_type_check,
  add constraint designer_application_notifications_notification_type_check
    check (
      notification_type in (
        'application_decision',
        'design_saved',
        'design_review_decision',
        'new_release',
        'app_update',
        'inactivity_nudge'
      )
    ),
  drop constraint designer_notifications_type_content_check,
  add constraint designer_notifications_type_content_check
    check (
      (notification_type = 'application_decision' and status is not null)
      or (notification_type = 'design_saved' and status is null)
      or (
        notification_type = 'design_review_decision'
        and status is not null
        and status in ('approved', 'rejected')
      )
      or (
        notification_type = 'new_release'
        and status is null
        and brand_id is not null
        and dedupe_key is not null
      )
      or (
        notification_type in ('app_update', 'inactivity_nudge')
        and status is null
        and dedupe_key is not null
      )
    );

-- 3. A design going live notifies everyone with alerts on for its brand.
--    Keyed by design, so a re-approval after an edit does not notify again.
create or replace function public.notify_brand_release_followers()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.is_published
     and new.review_status = 'approved'
     and (tg_op = 'INSERT' or not old.is_published) then
    insert into public.designer_application_notifications (
      designer_id,
      notification_type,
      design_id,
      design_title,
      brand_id,
      brand_name,
      dedupe_key
    )
    select
      follows.user_id,
      'new_release',
      new.id,
      new.title,
      brands.id,
      brands.name,
      'release:' || new.id::text
    from public.brand_follows as follows
    join public.brands on brands.id = follows.brand_id
    where follows.brand_id = new.brand_id
      and follows.notify_releases
      and follows.user_id <> new.designer_id
    on conflict (designer_id, dedupe_key) where dedupe_key is not null
      do nothing;
  end if;
  return new;
end;
$$;

revoke all on function public.notify_brand_release_followers() from public;
revoke all on function public.notify_brand_release_followers()
  from anon, authenticated;

create trigger designs_notify_brand_release_followers
after insert or update of is_published on public.designs
for each row execute function public.notify_brand_release_followers();

-- 4. The app adds its own system notices. Only these two kinds, only for the
--    caller, deduplicated: an update once per version, a nudge at most once
--    every three days. Returns whether a row was added.
create or replace function public.add_system_notification(
  p_type text,
  p_version text default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  key text;
  added integer;
begin
  if uid is null then
    raise exception 'Sign in first.';
  end if;

  if p_type = 'app_update' then
    if p_version is null or p_version !~ '^\d{1,4}\.\d{1,4}\.\d{1,4}$' then
      raise exception 'Invalid version.';
    end if;
    key := 'app_update:' || p_version;
  elsif p_type = 'inactivity_nudge' then
    if exists (
      select 1 from public.designer_application_notifications
      where designer_id = uid
        and notification_type = 'inactivity_nudge'
        and created_at > now() - interval '3 days'
    ) then
      return false;
    end if;
    key := 'inactivity:' || to_char(now() at time zone 'utc', 'YYYY-MM-DD');
  else
    raise exception 'Unsupported notification type.';
  end if;

  insert into public.designer_application_notifications (
    designer_id, notification_type, dedupe_key
  )
  values (uid, p_type, key)
  on conflict (designer_id, dedupe_key) where dedupe_key is not null
    do nothing;
  get diagnostics added = row_count;
  return added > 0;
end;
$$;

revoke all on function public.add_system_notification(text, text) from public;
grant execute on function public.add_system_notification(text, text)
  to authenticated;

commit;
