-- Public brand follows, and 1-to-1 chat for guests as well as shoppers.

create table public.brand_follows (
  brand_id uuid not null references public.brands (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (brand_id, user_id)
);

alter table public.brand_follows enable row level security;
revoke all on table public.brand_follows from anon, authenticated;
grant select, delete on public.brand_follows to authenticated;
grant insert (brand_id, user_id) on public.brand_follows to authenticated;

create policy brand_follows_owner_read
on public.brand_follows for select to authenticated
using (user_id = (select auth.uid()));

create policy brand_follows_owner_insert
on public.brand_follows for insert to authenticated
with check (user_id = (select auth.uid()));

create policy brand_follows_owner_delete
on public.brand_follows for delete to authenticated
using (user_id = (select auth.uid()));

-- The count is public; who follows is not.
create function public.get_brand_follower_count(p_brand_id uuid)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select count(*) from public.brand_follows where brand_id = p_brand_id;
$$;

revoke all on function public.get_brand_follower_count(uuid) from public;
grant execute on function public.get_brand_follower_count(uuid)
  to anon, authenticated;

-- A thread belongs to a signed-in shopper or to a guest, never both.
-- design_id (already nullable) is the optional garment context.
alter table public.conversations
  alter column shopper_id drop not null,
  add column guest_token_hash text,
  add column guest_display_name text
    check (char_length(btrim(guest_display_name)) between 1 and 60),
  add constraint conversations_one_owner check (
    (shopper_id is not null
      and guest_token_hash is null and guest_display_name is null)
    or (shopper_id is null
      and guest_token_hash is not null and guest_display_name is not null)
  );

create index conversations_guest_idx
  on public.conversations (guest_token_hash, designer_id)
  where guest_token_hash is not null;

-- Shoppers may now also start a thread from a brand, with no design.
drop policy conversations_shopper_create on public.conversations;
create policy conversations_shopper_create
on public.conversations for insert to authenticated
with check (
  shopper_id = (select auth.uid())
  and (
    (design_id is null and exists (
      select 1 from public.brands
      where brands.owner_id = conversations.designer_id
    ))
    or exists (
      select 1 from public.designs
      where designs.id = conversations.design_id
        and designs.designer_id = conversations.designer_id
        and designs.is_published
    )
  )
);

-- A null sender is the guest. Signed-in users still cannot insert one:
-- messages_participant_insert requires sender_id = auth.uid().
alter table public.messages alter column sender_id drop not null;

drop policy messages_recipient_mark_read on public.messages;
create policy messages_recipient_mark_read
on public.messages for update to authenticated
using (
  sender_id is distinct from (select auth.uid())
  and exists (
    select 1
    from public.conversations
    where conversations.id = messages.conversation_id
      and (
        conversations.shopper_id = (select auth.uid())
        or conversations.designer_id = (select auth.uid())
      )
  )
);

-- Guests have no auth.uid(), so they get no table access at all. These
-- functions are their only path, and each checks the secret device token
-- (stored hashed).

create function public.guest_open_conversation(
  p_token text,
  p_name text,
  p_designer_id uuid,
  p_design_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  token_hash text;
  conversation uuid;
begin
  if p_token is null or char_length(p_token) < 32 then
    raise exception 'Invalid guest session.';
  end if;
  if p_design_id is null then
    if not exists (
      select 1 from public.brands where owner_id = p_designer_id
    ) then
      raise exception 'Designer contact is not available.';
    end if;
  elsif not exists (
    select 1 from public.designs
    where id = p_design_id
      and designer_id = p_designer_id
      and is_published
  ) then
    raise exception 'This design is no longer available.';
  end if;

  token_hash := encode(sha256(convert_to(p_token, 'UTF8')), 'hex');
  perform pg_advisory_xact_lock(hashtext(token_hash));

  select id into conversation
  from public.conversations
  where guest_token_hash = token_hash
    and designer_id = p_designer_id
    and design_id is not distinct from p_design_id
  order by updated_at desc
  limit 1;

  if conversation is null then
    if (select count(*) from public.conversations
        where guest_token_hash = token_hash) >= 30 then
      raise exception 'Sign in to start more conversations.';
    end if;
    insert into public.conversations
      (designer_id, design_id, guest_token_hash, guest_display_name)
    values (p_designer_id, p_design_id, token_hash, btrim(p_name))
    returning id into conversation;
  end if;
  return conversation;
end;
$$;

create function public.guest_list_conversations(p_token text)
returns table (
  id uuid,
  designer_id uuid,
  design_id uuid,
  last_message text,
  updated_at timestamptz,
  guest_display_name text,
  designer_name text,
  design_title text
)
language sql
stable
security definer
set search_path = ''
as $$
  select c.id, c.designer_id, c.design_id, c.last_message, c.updated_at,
         c.guest_display_name, b.name, d.title
  from public.conversations c
  left join public.brands b on b.owner_id = c.designer_id
  left join public.designs d on d.id = c.design_id and d.is_published
  where c.guest_token_hash =
        encode(sha256(convert_to(p_token, 'UTF8')), 'hex')
  order by c.updated_at desc;
$$;

create function public.guest_load_messages(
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
  order by m.created_at;
$$;

create function public.guest_send_message(
  p_token text,
  p_name text,
  p_conversation_id uuid,
  p_message text,
  p_selected_size text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  token_hash text := encode(sha256(convert_to(p_token, 'UTF8')), 'hex');
begin
  perform 1 from public.conversations
  where id = p_conversation_id and guest_token_hash = token_hash
  for update;
  if not found then
    raise exception 'Conversation not found.';
  end if;
  -- shortcut: per-thread throttle only; add an IP limit if guests spam.
  if (select count(*) from public.messages
      where conversation_id = p_conversation_id
        and sender_id is null
        and created_at > now() - interval '1 minute') >= 20 then
    raise exception 'Too many messages. Please wait a minute.';
  end if;

  -- A rename applies to all of this guest's threads.
  update public.conversations
    set guest_display_name = btrim(p_name)
    where guest_token_hash = token_hash
      and guest_display_name is distinct from btrim(p_name);

  insert into public.messages
    (conversation_id, message_text, selected_size)
  values (p_conversation_id, btrim(p_message), left(p_selected_size, 20));
end;
$$;

revoke all on function
  public.guest_open_conversation(text, text, uuid, uuid),
  public.guest_list_conversations(text),
  public.guest_load_messages(text, uuid),
  public.guest_send_message(text, text, uuid, text, text)
from public;
grant execute on function
  public.guest_open_conversation(text, text, uuid, uuid),
  public.guest_list_conversations(text),
  public.guest_load_messages(text, uuid),
  public.guest_send_message(text, text, uuid, text, text)
to anon, authenticated;
