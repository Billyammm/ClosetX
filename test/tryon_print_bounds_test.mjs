// Try-on page: where artwork can land on each garment. Run: node --test test/tryon_print_bounds_test.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';

const page = fs.readFileSync(new URL('../web/tryon/index.html', import.meta.url), 'utf8').replaceAll('\r\n', '\n');
const cut = (start, end) => {
  const from = page.indexOf(start);
  assert.notEqual(from, -1, start);
  return page.slice(from, page.indexOf(end, from) + end.length);
};
const context = vm.createContext({
  THREE: { Vector4: class { constructor(x0, y0, x1, y1) { Object.assign(this, { x0, y0, x1, y1 }); } } },
});
vm.runInContext(`${cut('const GARMENTS = {', '\n};')}\n${cut('function fitRect(', '\n}')}
this.GARMENTS = GARMENTS; this.fitRect = fitRect;`, context);
const { GARMENTS, fitRect } = context;

test('every default print lies inside its garment’s print zone', () => {
  for (const [name, { front, back, zone }] of Object.entries(GARMENTS)) {
    for (const [side, box, hem, top] of [
      ['front', front, zone.frontHem ?? zone.hem, zone.frontTop], ['back', back, zone.hem, zone.backTop]]) {
      const rect = fitRect(box);
      assert.ok(rect.y0 >= hem - .011 && rect.y1 <= top + .006, `${name} ${side}`);
    }
  }
});

test('button-down prints never reach the buttons, at any size or position', () => {
  const { front } = GARMENTS['button_down_polo.glb'];
  for (const scale of [.2, .5, 1, 2]) {
    for (let offsetX = -1; offsetX <= 1; offsetX += .05) {
      const { x0, x1 } = fitRect(front, { scale, offsetX });
      assert.ok(offsetX < 0 ? x1 <= -.0219 : x0 >= .0219, `${scale} ${offsetX}`);
    }
  }
});

test('a chest logo of at most 9 cm fits both sides of the polos and the hoodie', () => {
  for (const [name, scale, offsetX, offsetY] of [
    ['polo.glb', .24, .25, .6], ['button_down_polo.glb', .6, .1, 0], ['hoodie.glb', .35, .36, .25]]) {
    const { front, zone } = GARMENTS[name];
    for (const side of [1, -1]) {
      const { x0, y0, x1, y1 } = fitRect(front, { scale, offsetX: offsetX * side, offsetY });
      assert.ok(x1 - x0 < .09, name);
      assert.ok(Math.min(Math.abs(x0), Math.abs(x1)) > (zone.placket?.x ?? .019), name);
      assert.ok(Math.max(Math.abs(x0), Math.abs(x1)) <= zone.x, name);
      assert.ok(y0 >= (zone.frontHem ?? zone.hem) && y1 <= zone.frontTop, name);
    }
  }
});

test('the hoodie’s front print stops above the pocket and below the cords', () => {
  const { zone } = GARMENTS['hoodie.glb'];
  assert.ok(zone.frontHem > 1.1181 && zone.frontTop < 1.3539); // pocket top and cord ends in hoodie.glb
});
