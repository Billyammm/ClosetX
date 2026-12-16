// Admin dashboard: which 3D model a design opens, and login errors. Run: node --test test/admin_dashboard_model_test.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';

const source = fs.readFileSync(new URL('../admin-dashboard/js/dashboard.js', import.meta.url), 'utf8');
const page = vm.createContext({
  URL, document: { addEventListener() {} }, window: { location: { href: 'http://localhost/dashboard.html' } },
});
vm.runInContext(source, page);
const modelFor = (garment_template, gender_target, category) =>
  new URL(page.design3dPreviewUrl({ garment_template, gender_target, category })).searchParams.get('model');

test("every crop top opens the women's cut", () => {
  for (const gender of ['women', 'men', 'unisex', undefined]) {
    assert.equal(modelFor('crop_top', gender), 'crop_top_women.glb');
    assert.equal(modelFor('tshirt', gender), 'shirt.glb');
  }
});

test('both polos, the hoodie and the dresses open their own model', () => {
  for (const template of ['polo', 'button_down_polo', 'hoodie', 'dress', 'dress_sleeveless']) {
    assert.equal(modelFor(template), `${template}.glb`);
  }
});

test('gowns are sleeveless dresses told apart by their category', () => {
  assert.equal(modelFor('dress_sleeveless', 'women', 'Slim Gowns'), 'gown_slim.glb');
  assert.equal(modelFor('dress_sleeveless', 'women', 'Flared Gowns'), 'gown_flared.glb');
  for (const category of ['Dresses', 'Skirts', undefined]) {
    assert.equal(modelFor('dress_sleeveless', 'women', category), 'dress_sleeveless.glb');
  }
  assert.equal(modelFor('dress', 'women', 'Slim Gowns'), 'dress.glb');
  // The design list has to ask for both columns.
  assert.match(source, /price, category, shirt_color, garment_template,/);
});

test('a failed login shows the server message, not a technical one', async () => {
  const config = fs.readFileSync(new URL('../admin-dashboard/js/config.js', import.meta.url), 'utf8');
  const login = vm.createContext({ Response, console, fetch: () => new Promise(() => {}) });
  vm.runInContext(config, login);
  const failure = (status, body) => Object.assign(
    new Error('Edge Function returned a non-2xx status code'),
    { context: new Response(body, { status }) },
  );
  for (const [status, message] of [[401, 'Invalid email or password'], [423, 'Try again in 30 seconds']]) {
    assert.equal(await login.edgeFunctionErrorMessage(failure(status, JSON.stringify({ error: message }))), message);
  }
  assert.equal(await login.edgeFunctionErrorMessage(new Error('Access denied.')), 'Access denied.');

  // The login page needs the helper, so config.js has to load before auth.js.
  const page = fs.readFileSync(new URL('../admin-dashboard/login.html', import.meta.url), 'utf8');
  assert.ok(page.indexOf('js/config.js') > 0 && page.indexOf('js/config.js') < page.indexOf('js/auth.js'));
  const auth = fs.readFileSync(new URL('../admin-dashboard/js/auth.js', import.meta.url), 'utf8');
  assert.match(auth, /edgeFunctionErrorMessage\(error\) \|\| 'Unable to sign in\.'/);
});
