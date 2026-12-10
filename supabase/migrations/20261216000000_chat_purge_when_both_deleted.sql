-- Free storage once both sides have deleted a chat.
--
-- Delete stays "only me" (hide_conversation / guest_delete_conversation set
-- the caller's *_deleted_at). Messages at or before BOTH cutoffs are hidden
-- from everyone, so they are removed for good. If nothing newer is left, the
-- conversation row goes too (its messages cascade). A later "Message" starts
-- a fresh thread.

create function public.purge_conversation_deleted_by_both()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_cutoff timestamptz;
begin
  -- least() skips nulls, so check both explicitly: one side alone keeps all.
  if new.designer_deleted_at is null or new.shopper_deleted_at is null then
    return null;
  end if;
  v_cutoff := least(new.designer_deleted_at, new.shopper_deleted_at);

  if new.last_message_at is null or new.last_message_at <= v_cutoff then
    delete from public.conversations where id = new.id;
  else
    delete from public.messages
      where conversation_id = new.id
        and created_at <= v_cutoff;
  end if;
  return null;
end;
$$;

revoke all on function public.purge_conversation_deleted_by_both()
  from public, anon, authenticated;

create trigger conversations_purge_deleted_by_both
after update of designer_deleted_at, shopper_deleted_at
on public.conversations
for each row
execute function public.purge_conversation_deleted_by_both();

-- One-time cleanup of chats both sides already deleted.
delete from public.conversations
  where designer_deleted_at is not null
    and shopper_deleted_at is not null
    and (last_message_at is null
      or last_message_at <= least(designer_deleted_at, shopper_deleted_at));

delete from public.messages m
  using public.conversations c
  where c.id = m.conversation_id
    and c.designer_deleted_at is not null
    and c.shopper_deleted_at is not null
    and m.created_at <= least(c.designer_deleted_at, c.shopper_deleted_at);
