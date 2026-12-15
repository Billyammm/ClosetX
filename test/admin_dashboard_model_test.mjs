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
