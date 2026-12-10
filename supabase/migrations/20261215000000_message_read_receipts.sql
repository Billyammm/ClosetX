-- Read receipts for 1-to-1 chat: messages.read_at is when the recipient
-- read it (null = sent, not read yet).
--
-- It is stamped when the recipient marks the thread read, which the app does
-- on opening it, and when the recipient replies. Marking a thread unread
-- again leaves read_at as it was. is_read (never used by the app) is kept in
-- step. read_at has no update grant, so only these functions set it.

alter table public.messages add column read_at timestamptz;

update public.messages set read_at = created_at where is_read;

-- Same signatures as before, so the app's calls do not change.
create or replace function public.set_conversation_unread(
  p_conversation_id uuid,
  p_unread boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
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
  if not p_unread then
    update public.messages m
      set read_at = now(), is_read = true
      from public.conversations c
      where c.id = p_conversation_id
        and m.conversation_id = c.id
        and m.read_at is null
        and m.sender_id is distinct from (select auth.uid())
        and (c.shopper_id = (select auth.uid())
          or c.designer_id = (select auth.uid()));
  end if;
end;
$$;

create or replace function public.guest_set_conversation_unread(
  p_token text,
  p_conversation_id uuid,
  p_unread boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  token_hash text := encode(sha256(convert_to(p_token, 'UTF8')), 'hex');
begin
  update public.conversations
    set shopper_unread = p_unread
    where id = p_conversation_id and guest_token_hash = token_hash;
  if not p_unread then
    -- The guest's own messages have a null sender.
    update public.messages m
      set read_at = now(), is_read = true
      from public.conversations c
      where c.id = p_conversation_id
        and c.guest_token_hash = token_hash
        and m.conversation_id = c.id
        and m.read_at is null
        and m.sender_id is not null;
  end if;
end;
$$;

-- Replying means the sender has read what came before.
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
  update public.messages
    set read_at = new.created_at, is_read = true
    where conversation_id = new.conversation_id
      and id <> new.id
      and read_at is null
      and sender_id is distinct from new.sender_id;
  return new;
end;
$$;
