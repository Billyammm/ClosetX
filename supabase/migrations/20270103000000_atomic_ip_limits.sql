-- Atomic per-IP limits for login and password reset.
--
-- The Edge Functions used to read a count and then write count + 1, so
-- attempts arriving together were counted as one. Each claim below counts
-- and checks in a single statement; the row lock makes them queue up.
--
-- Only adds functions, so the Edge Functions already deployed keep working.
-- Apply this BEFORE deploying the new login-with-lockout and
-- password-security: they refuse every request without these functions.

-- Counts one login attempt, before the password is checked. Returns the start
-- of the window it was counted in, or null when the IP already has 20 in the
-- last 15 minutes. Pass that value to refund_login_attempt if the attempt
-- turns out not to be a wrong password.
create or replace function public.claim_login_attempt(p_ip text)
returns timestamptz
language plpgsql
security definer
set search_path = ''
as $$
declare
  claimed timestamptz;
begin
  -- clock_timestamp(), not now(): a claim that waited for the row must not
  -- compare against the time before it started waiting.
  insert into public.login_ip_attempts as a
    (ip_address, failed_attempts, window_started_at)
  values (p_ip, 1, clock_timestamp())
  on conflict (ip_address) do update
    set failed_attempts = case
          when a.window_started_at <= clock_timestamp() - interval '15 minutes'
          then 1 else a.failed_attempts + 1 end,
        window_started_at = case
          when a.window_started_at <= clock_timestamp() - interval '15 minutes'
          then clock_timestamp() else a.window_started_at end
    where a.failed_attempts < 20
       or a.window_started_at <= clock_timestamp() - interval '15 minutes'
  returning a.window_started_at into claimed;

  -- A successful login no longer deletes the row, so drop old IPs here.
  -- After the claim and with skip locked, so two logins cannot deadlock.
  delete from public.login_ip_attempts
  where ip_address in (
    select o.ip_address from public.login_ip_attempts o
    where o.window_started_at < clock_timestamp() - interval '1 day'
    limit 100
    for update skip locked
  );

  return claimed;
end;
$$;

-- Takes back one claimed attempt. Does nothing if a new window has started.
create or replace function public.refund_login_attempt(
  p_ip text,
  p_window timestamptz
)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.login_ip_attempts
    set failed_attempts = greatest(failed_attempts - 1, 0)
    where ip_address = p_ip and window_started_at = p_window;
$$;

-- Counts one reset request. False when the IP already has 3 in the last hour.
create or replace function public.claim_password_reset_request(p_ip text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  allowed boolean;
begin
  insert into public.password_reset_requests as r
    (ip_address, request_count, window_started_at)
  values (p_ip, 1, clock_timestamp())
  on conflict (ip_address) do update
    set request_count = case
          when r.window_started_at <= clock_timestamp() - interval '1 hour'
          then 1 else r.request_count + 1 end,
        window_started_at = case
          when r.window_started_at <= clock_timestamp() - interval '1 hour'
          then clock_timestamp() else r.window_started_at end
    where r.request_count < 3
       or r.window_started_at <= clock_timestamp() - interval '1 hour'
  returning true into allowed;

  delete from public.password_reset_requests
  where ip_address in (
    select o.ip_address from public.password_reset_requests o
    where o.window_started_at < clock_timestamp() - interval '1 day'
    limit 100
    for update skip locked
  );

  return coalesce(allowed, false);
end;
$$;

-- Server only: a client that could call these could block someone else's IP
-- or refund its own attempts.
revoke all on function public.claim_login_attempt(text)
  from public, anon, authenticated;
revoke all on function public.refund_login_attempt(text, timestamptz)
  from public, anon, authenticated;
revoke all on function public.claim_password_reset_request(text)
  from public, anon, authenticated;
grant execute on function public.claim_login_attempt(text) to service_role;
grant execute on function public.refund_login_attempt(text, timestamptz)
  to service_role;
grant execute on function public.claim_password_reset_request(text)
  to service_role;
