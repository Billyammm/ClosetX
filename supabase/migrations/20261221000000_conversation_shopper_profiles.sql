-- A designer's inbox shows each shopper's name and photo.
--
-- profiles stay readable only by their owner and admins; this returns just
-- the name and photo, and only for shoppers who have a conversation with the
-- calling designer.

create or replace function public.get_conversation_shopper_profiles()
returns table (shopper_id uuid, full_name text, avatar_url text)
language sql
stable
security definer
set search_path = ''
as $$
  select distinct p.id, p.full_name, p.avatar_url
  from public.conversations c
  join public.profiles p on p.id = c.shopper_id
  where c.designer_id = (select auth.uid());
$$;

revoke all on function public.get_conversation_shopper_profiles() from public;
grant execute on function public.get_conversation_shopper_profiles()
  to authenticated;
