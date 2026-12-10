-- Per-side unread flags and conversation deletion for 1-to-1 chat.
-- shopper_unread also covers the guest side of a guest thread.

alter table public.conversations
  add column designer_unread boolean not null default false,
  add column shopper_unread boolean not null default false;

-- A new message marks the other side unread and the sender's side read.
-- A guest's sender_id is null, which counts as "not the designer".
create or replace function public.sync_conversation_last_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.conversations
    set last_message = new.message_text,
        updated_at = new.created_at,
        designer_unread = new.sender_id is distinct from designer_id,
        shopper_unread = new.sender_id is not distinct from designer_id
    where id = new.conversation_id;
  return new;
end;
$$;

-- An RPC, not an update grant, so nobody can set the other side's flag.
create function public.set_conversation_unread(
  p_conversation_id uuid,
  p_unread boolean
)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.conversations
    set shopper_unread = case
          when shopper_id = (select auth.uid()) then p_unread
          else shopper_unread
        end,
        designer_unread = case
          when designer_id = (select auth.uid()) then p_unread
          else designer_unread
        end
    where id = p_conversation_id
      and (shopper_id = (select auth.uid())
        or designer_id = (select auth.uid()));
$$;

-- Deleting removes the thread and its messages for both sides.
grant delete on public.conversations to authenticated;
create policy conversations_participant_delete
on public.conversations for delete to authenticated
using (
  shopper_id = (select auth.uid())
  or designer_id = (select auth.uid())
);

create function public.guest_set_conversation_unread(
  p_token text,
  p_conversation_id uuid,
  p_unread boolean
)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.conversations
    set shopper_unread = p_unread
    where id = p_conversation_id
      and guest_token_hash =
          encode(sha256(convert_to(p_token, 'UTF8')), 'hex');
$$;

create function public.guest_delete_conversation(
  p_token text,
  p_conversation_id uuid
)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.conversations
    where id = p_conversation_id
      and guest_token_hash =
          encode(sha256(convert_to(p_token, 'UTF8')), 'hex');
$$;

-- The guest list must also return the flag; a new return type needs a drop.
drop function public.guest_list_conversations(text);
create function public.guest_list_conversations(p_token text)
returns table (
  id uuid,
  designer_id uuid,
  design_id uuid,
  last_message text,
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
  select c.id, c.designer_id, c.design_id, c.last_message, c.updated_at,
         c.guest_display_name, b.name, d.title, c.shopper_unread
  from public.conversations c
  left join public.brands b on b.owner_id = c.designer_id
  left join public.designs d on d.id = c.design_id and d.is_published
  where c.guest_token_hash =
        encode(sha256(convert_to(p_token, 'UTF8')), 'hex')
  order by c.updated_at desc;
$$;

revoke all on function
  public.set_conversation_unread(uuid, boolean),
  public.guest_set_conversation_unread(text, uuid, boolean),
  public.guest_delete_conversation(text, uuid),
  public.guest_list_conversations(text)
from public;
grant execute on function public.set_conversation_unread(uuid, boolean)
  to authenticated;
grant execute on function
  public.guest_set_conversation_unread(text, uuid, boolean),
  public.guest_delete_conversation(text, uuid),
  public.guest_list_conversations(text)
to anon, authenticated;
