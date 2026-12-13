// Admin dashboard: which 3D model a design opens. Run: node --test test/admin_dashboard_model_test.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';

const source = fs.readFileSync(new URL('../admin-dashboard/js/dashboard.js', import.meta.url), 'utf8');
const page = vm.createContext({
  URL, document: { addEventListener() {} }, window: { location: { href: 'http://localhost/dashboard.html' } },
});
vm.runInContext(source, page);
const modelFor = (garment_template, gender_target) =>
  new URL(page.design3dPreviewUrl({ garment_template, gender_target })).searchParams.get('model');

test("only women's crop tops open the women's cut", () => {
  assert.equal(modelFor('crop_top', 'women'), 'crop_top_women.glb');
  assert.equal(modelFor('crop_top', 'men'), 'crop_top.glb');
  assert.equal(modelFor('crop_top', 'unisex'), 'crop_top.glb');
  assert.equal(modelFor('crop_top', undefined), 'crop_top.glb');
  assert.equal(modelFor('tshirt', 'women'), 'shirt.glb');
});

test('the design list loads the gender target', () => {
  assert.match(source, /\.select\('id, designer_id[^']*\bgender_target\b/);
});
