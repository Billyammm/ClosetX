-- Timer-only lockout: wrong passwords never lock an account until an admin
-- steps in. Every 3 failures start a timed lock: 30 seconds, then 1 minute,
-- then 5 minutes, repeating at 5 minutes until a successful sign-in or a
-- password reset (reset_login_lockout) clears it.
--
-- Accounts already admin-locked by the old rule are unlocked here, the same
-- way admin_unlock_account does it. is_admin_locked stays in the schema and
-- is still honoured if an admin sets it, but nothing sets it automatically.

create or replace function public.record_login_failure(p_user_id uuid, p_ip text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  p public.profiles%rowtype;
  new_attempts integer;
  new_stage integer;
  lock_seconds integer;
  remaining integer;
begin
  select * into p from public.profiles where id = p_user_id for update;
  if not found then
    return jsonb_build_object('locked', false, 'failedAttempts', 0);
  end if;
  if p.is_admin_locked then
    return jsonb_build_object('locked', true, 'adminLocked', true);
  end if;
  if p.locked_until is not null and p.locked_until > now() then
    remaining := greatest(1, ceil(extract(epoch from (p.locked_until - now())))::integer);
    return jsonb_build_object('locked', true, 'remainingSeconds', remaining,
      'stage', p.lockout_stage);
  end if;

  new_attempts := p.failed_attempts + 1;
  new_stage := p.lockout_stage;

  if new_attempts >= 3 then
    new_stage := least(p.lockout_stage + 1, 3);
    lock_seconds := case new_stage when 1 then 30 when 2 then 60 else 300 end;
    update public.profiles
      set failed_attempts = 0,
          lockout_stage = new_stage,
          locked_until = now() + make_interval(secs => lock_seconds)
      where id = p_user_id;
    return jsonb_build_object('locked', true, 'remainingSeconds', lock_seconds,
      'stage', new_stage);
  end if;

  update public.profiles set failed_attempts = new_attempts where id = p_user_id;
  return jsonb_build_object(
    'locked', false,
    'failedAttempts', new_attempts,
    'attemptsLeft', 3 - new_attempts,
    'nextLockSeconds', case new_stage when 0 then 30 when 1 then 60 else 300 end,
    'stage', new_stage
  );
end;
$$;

revoke all on function public.record_login_failure(uuid, text)
  from public, anon, authenticated;

update public.admin_notifications
  set status = 'resolved', resolved_at = now()
  where status = 'unread'
    and type = 'account_locked'
    and user_id in (select id from public.profiles where is_admin_locked);

update public.profiles
  set is_admin_locked = false,
      failed_attempts = 0,
      lockout_stage = 0,
      locked_until = null
  where is_admin_locked;
