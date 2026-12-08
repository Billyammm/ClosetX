begin;

alter table public.designs
  add column gender_target text not null default 'unisex'
    check (gender_target in ('women', 'men', 'unisex')),
  add column garment_template text not null default 'tshirt'
    check (garment_template in ('tshirt', 'crop_top', 'blouse', 'dress', 'skirt', 'hoodie')),
  add column pattern_mode text not null default 'chest_graphic'
    check (pattern_mode in ('chest_graphic', 'all_over_pattern', 'solid')),
  add column fit_cut text not null default 'Regular'
    check (fit_cut in ('Fitted', 'Regular', 'Relaxed', 'Oversized')),
  add column impact_tag text not null default 'Local small-batch piece',
  add column is_made_to_order boolean not null default false,
  add column size_chart jsonb not null default '{}'::jsonb
    check (jsonb_typeof(size_chart) = 'object');

grant insert (
  gender_target, garment_template, pattern_mode, fit_cut, impact_tag,
  is_made_to_order, size_chart
) on public.designs to authenticated;
grant update (
  gender_target, garment_template, pattern_mode, fit_cut, impact_tag,
  is_made_to_order, size_chart
) on public.designs to authenticated;

alter table public.brands
  add column instagram_url text not null default '',
  add column facebook_url text not null default '',
  add column external_shop_url text not null default '';

grant insert (instagram_url, facebook_url, external_shop_url)
  on public.brands to authenticated;
grant update (instagram_url, facebook_url, external_shop_url)
  on public.brands to authenticated;

alter table public.profiles
  add column fit_profile jsonb not null default '{}'::jsonb;

grant update (fit_profile) on public.profiles to authenticated;

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  shopper_id uuid not null references public.profiles (id) on delete cascade,
  designer_id uuid not null references public.profiles (id) on delete cascade,
  design_id uuid references public.designs (id) on delete set null,
  last_message text not null default '',
  updated_at timestamptz not null default now(),
  unique (shopper_id, designer_id, design_id)
);

create index conversations_shopper_idx
  on public.conversations (shopper_id, updated_at desc);
create index conversations_designer_idx
  on public.conversations (designer_id, updated_at desc);

alter table public.conversations enable row level security;
revoke all on table public.conversations from anon, authenticated;
grant select on public.conversations to authenticated;
grant insert (shopper_id, designer_id, design_id)
  on public.conversations to authenticated;

create policy conversations_participant_read
on public.conversations for select to authenticated
using (
  shopper_id = (select auth.uid())
  or designer_id = (select auth.uid())
);

create policy conversations_shopper_create
on public.conversations for insert to authenticated
with check (
  shopper_id = (select auth.uid())
  and exists (
    select 1
    from public.designs
    where designs.id = conversations.design_id
      and designs.designer_id = conversations.designer_id
      and designs.is_published
  )
);

create policy conversations_participant_update
on public.conversations for update to authenticated
using (
  shopper_id = (select auth.uid())
  or designer_id = (select auth.uid())
)
with check (
  shopper_id = (select auth.uid())
  or designer_id = (select auth.uid())
);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  message_text text not null
    check (char_length(btrim(message_text)) between 1 and 1500),
  selected_size text,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index messages_conversation_created_idx
  on public.messages (conversation_id, created_at asc);

alter table public.messages enable row level security;
revoke all on table public.messages from anon, authenticated;
grant select on public.messages to authenticated;
grant insert (conversation_id, sender_id, message_text, selected_size)
  on public.messages to authenticated;
grant update (is_read) on public.messages to authenticated;

create policy messages_participant_read
on public.messages for select to authenticated
using (
  exists (
    select 1
    from public.conversations
    where conversations.id = messages.conversation_id
      and (
        conversations.shopper_id = (select auth.uid())
        or conversations.designer_id = (select auth.uid())
      )
  )
);

create policy messages_participant_insert
on public.messages for insert to authenticated
with check (
  sender_id = (select auth.uid())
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

create policy messages_recipient_mark_read
on public.messages for update to authenticated
using (
  sender_id <> (select auth.uid())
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

create or replace function public.sync_conversation_last_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.conversations
    set last_message = new.message_text,
        updated_at = new.created_at
    where id = new.conversation_id;
  return new;
end;
$$;

revoke all on function public.sync_conversation_last_message() from public;

create trigger messages_sync_conversation
after insert on public.messages
for each row execute function public.sync_conversation_last_message();

create table public.design_questions (
  id uuid primary key default gen_random_uuid(),
  design_id uuid not null references public.designs (id) on delete cascade,
  user_id uuid references public.profiles (id) on delete set null,
  asker_name text not null default 'Guest'
    check (char_length(btrim(asker_name)) between 1 and 60),
  question_text text not null
    check (char_length(btrim(question_text)) between 2 and 600),
  designer_reply text,
  replied_at timestamptz,
  created_at timestamptz not null default now()
);

create index design_questions_design_idx
  on public.design_questions (design_id, created_at desc);

alter table public.design_questions enable row level security;
revoke all on table public.design_questions from anon, authenticated;
grant select on public.design_questions to anon, authenticated;
grant insert (design_id, user_id, asker_name, question_text)
  on public.design_questions to anon, authenticated;
grant update (designer_reply, replied_at)
  on public.design_questions to authenticated;

create policy design_questions_public_read
on public.design_questions for select to anon, authenticated
using (
  exists (
    select 1
    from public.designs
    where designs.id = design_questions.design_id
      and designs.is_published
  )
);

create policy design_questions_public_insert
on public.design_questions for insert to anon, authenticated
with check (
  (user_id is null or user_id = (select auth.uid()))
  and exists (
    select 1
    from public.designs
    where designs.id = design_questions.design_id
      and designs.is_published
  )
);

create policy design_questions_designer_reply
on public.design_questions for update to authenticated
using (
  exists (
    select 1
    from public.designs
    where designs.id = design_questions.design_id
      and designs.designer_id = (select auth.uid())
  )
)
with check (
  exists (
    select 1
    from public.designs
    where designs.id = design_questions.design_id
      and designs.designer_id = (select auth.uid())
  )
);

create table public.guest_inquiries (
  id uuid primary key default gen_random_uuid(),
  design_id uuid not null references public.designs (id) on delete cascade,
  designer_id uuid not null references public.profiles (id) on delete cascade,
  guest_name text not null
    check (char_length(btrim(guest_name)) between 1 and 80),
  contact_info text not null
    check (char_length(btrim(contact_info)) between 3 and 120),
  selected_size text,
  message text not null
    check (char_length(btrim(message)) between 2 and 1000),
  is_resolved boolean not null default false,
  created_at timestamptz not null default now()
);

create index guest_inquiries_designer_idx
  on public.guest_inquiries (designer_id, created_at desc);

alter table public.guest_inquiries enable row level security;
revoke all on table public.guest_inquiries from anon, authenticated;
grant insert (
  design_id, designer_id, guest_name, contact_info, selected_size, message
) on public.guest_inquiries to anon, authenticated;
grant select on public.guest_inquiries to authenticated;
grant update (is_resolved) on public.guest_inquiries to authenticated;

create policy guest_inquiries_public_insert
on public.guest_inquiries for insert to anon, authenticated
with check (
  exists (
    select 1
    from public.designs
    where designs.id = guest_inquiries.design_id
      and designs.designer_id = guest_inquiries.designer_id
      and designs.is_published
  )
);

create policy guest_inquiries_designer_read
on public.guest_inquiries for select to authenticated
using (designer_id = (select auth.uid()));

create policy guest_inquiries_designer_update
on public.guest_inquiries for update to authenticated
using (designer_id = (select auth.uid()))
with check (designer_id = (select auth.uid()));

do $$
declare
  table_name text;
begin
  foreach table_name in array array[
    'messages', 'conversations', 'design_questions'
  ]
  loop
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = table_name
    ) then
      execute format(
        'alter publication supabase_realtime add table public.%I',
        table_name
      );
    end if;
  end loop;
end;
$$;

commit;
