-- S4: a designer's inbox could reveal part of a shopper's email.
--
-- full_name defaults to the part of the email before the @ at sign-up, so
-- returning it as-is showed designers e.g. "john.smith1990". Such names are now
-- withheld (null, which the app shows as "Shopper"), the same rule
-- get_brand_designer_name uses for designers. Shoppers who only opened a
-- thread and never exchanged a message are no longer returned at all.
-- Same signature, so the app's call does not change.

create or replace function public.get_conversation_shopper_profiles()
returns table (shopper_id uuid, full_name text, avatar_url text)
language sql
stable
security definer
set search_path = ''
as $$
  select distinct
    p.id,
    case
      when lower(btrim(p.full_name)) = split_part(lower(p.email), '@', 1)
        then null
      else nullif(btrim(p.full_name), '')
    end,
    p.avatar_url
  from public.conversations c
  join public.profiles p on p.id = c.shopper_id
  where c.designer_id = (select auth.uid())
    and c.last_message_at is not null;
$$;

revoke all on function public.get_conversation_shopper_profiles() from public;
grant execute on function public.get_conversation_shopper_profiles()
  to authenticated;
