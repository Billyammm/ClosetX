import { createClient } from 'npm:@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function jsonResponse(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

// The name is kept because released apps call it. It no longer locks accounts
// or limits connections; the app shows a short cooldown instead.
Deno.serve(async (request: Request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (request.method !== 'POST') return jsonResponse(405, { error: 'Method not allowed.' });

  let body: { email?: unknown; password?: unknown };
  try { body = await request.json(); } catch {
    return jsonResponse(400, { error: 'Request body must be valid JSON.' });
  }
  const email = typeof body.email === 'string' ? body.email.trim().toLowerCase() : '';
  const password = typeof body.password === 'string' ? body.password : '';
  if (!email || !password) return jsonResponse(400, { error: 'Invalid email or password' });

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
  if (!supabaseUrl || !anonKey) {
    return jsonResponse(500, { error: 'Login is not configured on the server.' });
  }

  const authClient = createClient(supabaseUrl, anonKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const { data, error } = await authClient.auth.signInWithPassword({ email, password });
  // Auth reports this after checking the password, so the password was right.
  if (error?.code === 'email_not_confirmed') {
    return jsonResponse(403, {
      error: 'Confirm your email first. Open the link we sent you, then log in.',
      emailNotConfirmed: true,
    });
  }
  if (error?.status === 400) {
    // Same reply whether or not the email has an account.
    return jsonResponse(401, { error: 'Invalid email or password' });
  }
  // Not a wrong password, so the app must not count it as one.
  if (error || !data.session) {
    console.error('Supabase Auth could not check the password:', error?.status, error?.code);
    return jsonResponse(503, { error: 'Login is temporarily unavailable. Please try again.' });
  }

  return jsonResponse(200, {
    accessToken: data.session.access_token,
    refreshToken: data.session.refresh_token,
  });
});
