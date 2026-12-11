-- L5: unique (shopper_id, designer_id, design_id) treats null design ids as
-- distinct, so two requests at once could open two brand-only threads for the
-- same shopper and designer. Merge any such duplicates, then forbid them.
-- (Guest threads are already serialised by guest_open_conversation's lock.)

begin;

-- Keep the thread with the newest message; the others are merged into it.
create temporary table brand_thread_dupes on commit drop as
select id, keeper_id
from (
  select
    id,
    first_value(id) over w as keeper_id,
    row_number() over w as rn
  from public.conversations
  where design_id is null and shopper_id is not null
  window w as (
    partition by shopper_id, designer_id
    order by last_message_at desc nulls last, updated_at desc, id
  )
) ranked
where rn > 1;

update public.messages m
set conversation_id = d.keeper_id
from brand_thread_dupes d
where m.conversation_id = d.id;

delete from public.conversations c
using brand_thread_dupes d
where c.id = d.id;

create unique index conversations_one_brand_thread
  on public.conversations (shopper_id, designer_id)
  where design_id is null and shopper_id is not null;

commit;
