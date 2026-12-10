-- Auth hardening (security audit H2, M1). Sign-up (H1) needs no SQL: the app
-- uses Supabase Auth sign-up with "Confirm email" on and custom SMTP.
--
-- 1. closetx_access_token_hook: enforce lockouts on every token, including
--    sign-ins that call Supabase Auth directly and skip login-with-lockout.
--    Inactive until enabled in Dashboard > Authentication > Hooks >
--    "Customize Access Token (JWT) Claims" with this function.
-- 2. revoke_user_sessions: lets password-security end every session of a
--    user after a password reset.

-- An admin lock refuses every token, refreshes included, so a locked account
-- is signed out within one access-token lifetime. A timed lock refuses only
-- new password sign-ins, so failed guesses by someone else cannot end the
-- owner's current session.
create or replace function public.closetx_access_token_hook(event jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  p record;
begin
  select is_admin_locked, locked_until into p
  from public.profiles
  where id = (event ->> 'user_id')::uuid;

  if found and p.is_admin_locked then
    return jsonb_build_object('error', jsonb_build_object(
      'http_code', 403,
      'message', 'Too many failed attempts. Please contact an administrator for assistance.'
    ));
  end if;

  if found
     and event ->> 'authentication_method' = 'password'
     and p.locked_until is not null
     and p.locked_until > now() then
    return jsonb_build_object('error', jsonb_build_object(
      'http_code', 429,
      'message', 'Too many failed attempts. Try again later.'
    ));
  end if;

  return event;
end;
$$;

revoke all on function public.closetx_access_token_hook(jsonb)
  from public, anon, authenticated;
grant execute on function public.closetx_access_token_hook(jsonb)
  to supabase_auth_admin;
grant usage on schema public to supabase_auth_admin;

-- Deleting sessions also deletes their refresh tokens (cascade), so other
-- devices cannot renew; their current access token expires within the hour.
create or replace function public.revoke_user_sessions(p_user_id uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from auth.sessions where user_id = p_user_id;
$$;

revoke all on function public.revoke_user_sessions(uuid)
  from public, anon, authenticated;
grant execute on function public.revoke_user_sessions(uuid) to service_role;
