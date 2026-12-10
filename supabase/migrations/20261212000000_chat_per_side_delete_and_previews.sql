-- Per-side chat delete, and no empty threads in inboxes.
--
-- Deleting now hides a thread from the caller only: their *_deleted_at is
-- set, messages up to then stay hidden from them, and the thread returns to
-- their inbox when a newer message arrives. The other side keeps everything.
-- last_message (already kept by the trigger) is the inbox preview;
-- last_message_at is null until the first message, so inboxes can skip
-- threads opened from "Message Designer" but never written in.
-- shopper_deleted_at also covers the guest side of a guest thread.

alter table public.conversations
  add column last_message_at timestamptz,
  add column designer_deleted_at timestamptz,
  add column shopper_deleted_at timestamptz;

update public.conversations c
  set last_message_at = (
    select max(m.created_at) from public.messages m
    where m.conversation_id = c.id
  );

create or replace function public.sync_conversation_last_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.conversations
    set last_message = new.message_text,
        last_message_at = new.created_at,
        updated_at = new.created_at,
        designer_unread = new.sender_id is distinct from designer_id,
        shopper_unread = new.sender_id is not distinct from designer_id
    where id = new.conversation_id;
  return new;
end;
$$;

-- No more hard deletes from the app.
drop policy conversations_participant_delete on public.conversations;
revoke delete on public.conversations from authenticated;

-- Each side reads only the messages after its own cutoff (Realtime too).
drop policy messages_participant_read on public.messages;
create policy messages_participant_read
on public.messages for select to authenticated
using (
  exists (
    select 1
    from public.conversations
    where conversations.id = messages.conversation_id
      and (
        (conversations.shopper_id = (select auth.uid())
          and messages.created_at
            > coalesce(conversations.shopper_deleted_at, '-infinity'))
        or (conversations.designer_id = (select auth.uid())
          and messages.created_at
            > coalesce(conversations.designer_deleted_at, '-infinity'))
      )
  )
);

-- An RPC, not an update grant, so nobody can hide the other side's copy.
create function public.hide_conversation(p_conversation_id uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.conversations
    set shopper_deleted_at = case
          when shopper_id = (select auth.uid()) then now()
          else shopper_deleted_at
        end,
        shopper_unread = case
          when shopper_id = (select auth.uid()) then false
          else shopper_unread
        end,
        designer_deleted_at = case
          when designer_id = (select auth.uid()) then now()
          else designer_deleted_at
        end,
        designer_unread = case
          when designer_id = (select auth.uid()) then false
          else designer_unread
        end
    where id = p_conversation_id
      and (shopper_id = (select auth.uid())
        or designer_id = (select auth.uid()));
$$;

-- Same signature as before, so installed app builds keep working.
create or replace function public.guest_delete_conversation(
  p_token text,
  p_conversation_id uuid
)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.conversations
    set shopper_deleted_at = now(),
        shopper_unread = false
    where id = p_conversation_id
      and guest_token_hash =
          encode(sha256(convert_to(p_token, 'UTF8')), 'hex');
$$;

create or replace function public.guest_load_messages(
  p_token text,
  p_conversation_id uuid
)
returns setof public.messages
language sql
stable
security definer
set search_path = ''
as $$
  select m.*
  from public.messages m
  join public.conversations c on c.id = m.conversation_id
  where c.id = p_conversation_id
    and c.guest_token_hash =
        encode(sha256(convert_to(p_token, 'UTF8')), 'hex')
    and m.created_at > coalesce(c.shopper_deleted_at, '-infinity')
  order by m.created_at;
$$;

-- A new return column needs a drop.
drop function public.guest_list_conversations(text);
create function public.guest_list_conversations(p_token text)
returns table (
  id uuid,
  designer_id uuid,
  design_id uuid,
  last_message text,
  last_message_at timestamptz,
  updated_at timestamptz,
  guest_display_name text,
  designer_name text,
  design_title text,
  shopper_unread boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select c.id, c.designer_id, c.design_id, c.last_message, c.last_message_at,
         c.updated_at, c.guest_display_name, b.name, d.title, c.shopper_unread
  from public.conversations c
  left join public.brands b on b.owner_id = c.designer_id
  left join public.designs d on d.id = c.design_id and d.is_published
  where c.guest_token_hash =
        encode(sha256(convert_to(p_token, 'UTF8')), 'hex')
    -- Null last_message_at (no messages yet) fails this too.
    and c.last_message_at
        > coalesce(c.shopper_deleted_at, '-infinity')
  order by c.last_message_at desc;
$$;

revoke all on function
  public.hide_conversation(uuid),
  public.guest_list_conversations(text)
from public;
grant execute on function public.hide_conversation(uuid) to authenticated;
grant execute on function public.guest_list_conversations(text)
  to anon, authenticated;
