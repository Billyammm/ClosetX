// Runs the real login-with-lockout and password-security files with a fake
// Supabase, so this needs no network and no Deno.
import assert from 'node:assert/strict';
import { registerHooks } from 'node:module';
import { beforeEach, test } from 'node:test';

registerHooks({
  resolve: (specifier, context, next) =>
    specifier.startsWith('npm:@supabase/supabase-js')
      ? {
        url: 'data:text/javascript,export const createClient = (...args) => globalThis.fakeClient(...args);',
        shortCircuit: true,
      }
      : next(specifier, context),
});

const handlers = [];
globalThis.Deno = {
  serve: (handler) => handlers.push(handler),
  // Every other setting, EmailJS included, just needs a value.
  env: { get: (name) => (name === 'PASSWORD_RESET_URL' ? 'https://x.test/reset' : name) },
};
await import('../supabase/functions/login-with-lockout/index.ts');
await import('../supabase/functions/password-security/index.ts');
const [login, passwordSecurity] = handlers;

let databaseCalls, signInError, emails, resetCounts;

beforeEach(() => {
  databaseCalls = [];
  signInError = null;
  emails = [];
  resetCounts = {};
});

console.error = () => {};
globalThis.fetch = async (_url, { body }) => {
  emails.push(JSON.parse(body).template_params.to_email);
  return new Response('OK');
};
globalThis.fakeClient = () => ({
  // Like claim_password_reset_request: three per key.
  rpc: async (name, { p_ip: key }) => {
    databaseCalls.push(name);
    resetCounts[key] = (resetCounts[key] ?? 0) + 1;
    return { data: resetCounts[key] <= 3, error: null };
  },
  from: (table) => {
    databaseCalls.push(table);
    let email;
    const query = {
      select: () => query,
      update: () => query,
      insert: () => query,
      is: () => query,
      eq: (column, value) => {
        if (column === 'email') email = value;
        return query;
      },
      maybeSingle: async () => ({
        data: email.startsWith('nobody') ? null : { id: `id-${email}`, email, full_name: '' },
      }),
      then: (resolve) => resolve({ data: null, error: null }),
    };
    return query;
  },
  auth: {
    signInWithPassword: async ({ password }) => {
      if (signInError) return { data: {}, error: signInError };
      return password === 'right'
        ? { data: { session: { access_token: 'a', refresh_token: 'r' } }, error: null }
        : { data: {}, error: { status: 400, code: 'invalid_credentials' } };
    },
    admin: {
      generateLink: async () => ({ data: { properties: { hashed_token: 'token' } } }),
    },
  },
});

// Every request comes from the same Wi-Fi.
const post = (handler, body) => handler(new Request('https://x.test', {
  method: 'POST',
  headers: { 'cf-connecting-ip': '203.0.113.9', 'x-forwarded-for': '203.0.113.9' },
  body: JSON.stringify(body),
}));
const logIn = (email, password) => post(login, { email, password });
const forgot = (email) => post(passwordSecurity, { action: 'forgot', email });

test('repeated wrong passwords never lock the account or the Wi-Fi', async () => {
  for (let i = 0; i < 60; i++) {
    const response = await logIn('ana@example.com', 'wrong');
    assert.equal(response.status, 401);
    assert.deepEqual(await response.json(), { error: 'Invalid email or password' });
  }
  for (const email of ['ana@example.com', 'ben@example.com']) {
    const response = await logIn(email, 'right');
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), { accessToken: 'a', refreshToken: 'r' });
  }
  assert.deepEqual(databaseCalls, [], 'login must not count anything');
});

test('an unconfirmed email is asked to confirm', async () => {
  signInError = { status: 400, code: 'email_not_confirmed' };
  const response = await logIn('ana@example.com', 'right');
  assert.equal(response.status, 403);
  assert.equal((await response.json()).emailNotConfirmed, true);
});

test('a server problem is not reported as a wrong password', async () => {
  for (const status of [undefined, 0, 429, 500, 503]) {
    signInError = { status };
    const response = await logIn('ana@example.com', 'right');
    assert.equal(response.status, 503);
    assert.match((await response.json()).error, /temporarily unavailable/);
  }
});

test('a missing password is rejected without calling Auth', async () => {
  assert.equal((await logIn('ana@example.com', '')).status, 400);
});

test('password reset sends three emails per account, even all at once', async () => {
  await Promise.all(Array.from({ length: 10 }, () => forgot('ana@example.com')));
  assert.equal(emails.length, 3);
});

test('people on one Wi-Fi do not use up each other\'s password resets', async () => {
  for (let i = 0; i < 20; i++) await forgot(`student${i}@example.com`);
  assert.equal(emails.length, 20);
});

test('password reset gives the same reply for every email', async () => {
  const replies = [];
  for (const email of ['nobody@example.com', ...Array(4).fill('ana@example.com')]) {
    const response = await forgot(email);
    replies.push(`${response.status} ${await response.text()}`);
  }
  assert.equal(new Set(replies).size, 1);
  assert.equal(emails.length, 3);
});
