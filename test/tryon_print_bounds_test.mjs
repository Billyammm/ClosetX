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
${cut('const FABRIC_TILE', ';')}
${cut('function fabricTile(', '\n}')}
${cut('const HEM_FOLLOW', ';')}
${cut('const HEM_MAX_LAG', ';')}
${cut('function followHem(', '\n}')}
this.GARMENTS = GARMENTS; this.fitRect = fitRect; this.fabricTile = fabricTile; this.followHem = followHem;`, context);
const { GARMENTS, fitRect, fabricTile, followHem } = context;
const near = (a, b) => assert.ok(Math.abs(a - b) < 1e-9, `${a} is not ${b}`);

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

test('sleeveless dress prints stop before the armhole bands', () => {
  assert.ok(GARMENTS['dress_sleeveless.glb'].zone.x < .135); // nearest the bands come to the centre, size M
});

test('the hoodie’s front print stops above the pocket and below the cords', () => {
  const { zone } = GARMENTS['hoodie.glb'];
  assert.ok(zone.frontHem > 1.1181 && zone.frontTop < 1.3539); // pocket top and cord ends in hoodie.glb
});

test('fabric swatches repeat every 4 to 40 cm, undistorted', () => {
  for (const [scale, metres] of [[.2, .04], [1, .2], [2, .4], [undefined, .2]]) {
    const tile = fabricTile(scale, { width: 512, height: 512 });
    near(tile.x, metres);
    near(tile.y, metres);
  }
  const wide = fabricTile(1, { width: 800, height: 400 });
  near(wide.y, wide.x / 2);
});

test('the dresses and gowns use the fabric print', () => {
  const fabric = Object.keys(GARMENTS).filter((name) => GARMENTS[name].fabric);
  assert.deepEqual(fabric, ['dress.glb', 'dress_sleeveless.glb', 'gown_slim.glb', 'gown_flared.glb']);
});

test('gowns print like the dress and only their hems follow slowly', () => {
  for (const name of ['gown_slim.glb', 'gown_flared.glb']) {
    const { front, back, zone, hemFollow } = GARMENTS[name];
    const dress = GARMENTS['dress_sleeveless.glb'];
    assert.deepEqual({ front, back, zone: { ...zone, hem: 0 } },
      { front: dress.front, back: dress.back, zone: { ...dress.zone, hem: 0 } });
    assert.equal(hemFollow, 0.07);
    assert.match(page, new RegExp(`validModels = new Set\\(\\[[^\\]]*'${name}'`));
  }
  const slow = Object.keys(GARMENTS).filter((name) => 'hemFollow' in GARMENTS[name]);
  assert.deepEqual(slow, ['gown_slim.glb', 'gown_flared.glb']);
  assert.match(page, /const HEM_FOLLOW = 0\.25;/); // every other garment
  assert.match(page, /current\.slerp\(target, activeGarment\.hemFollow \?\? HEM_FOLLOW\)/);
});

test('a hem never trails the hips by more than 15 degrees, and still catches up slowly', () => {
  // One axis is enough here: an angle with three.js's Quaternion method names.
  const turn = (degrees) => ({
    degrees,
    slerp(to, share) { this.degrees += (to.degrees - this.degrees) * share; return this; },
    angleTo(to) { return Math.abs(to.degrees - this.degrees) * Math.PI / 180; },
    rotateTowards(to, step) {
      const angle = this.angleTo(to);
      return angle === 0 ? this : this.slerp(to, Math.min(1, step / angle));
    },
  });
  for (const [name, share] of [['gown_slim.glb', .07], ['gown_flared.glb', .07], ['dress_sleeveless.glb', .25]]) {
    context.activeGarment = GARMENTS[name];
    near(followHem(turn(0), turn(120)).degrees, 105); // a quick turn, either way
    near(followHem(turn(0), turn(-120)).degrees, -105);
    near(followHem(turn(0), turn(10)).degrees, 10 * share); // a small one is left alone
    near(followHem(turn(10), turn(10)).degrees, 10);
  }
  assert.match(page, /tracking\.hem\[name\] = followHem\(current, target\)/);
});

test('only garments with a second UV set use the fabric print', () => {
  for (const [name, garment] of Object.entries(GARMENTS)) {
    const glb = fs.readFileSync(new URL(`../web/tryon/${name}`, import.meta.url));
    const { meshes } = JSON.parse(glb.subarray(20, 20 + glb.readUInt32LE(12)));
    const cloth = meshes.find((mesh) => mesh.name.startsWith('Shirt'));
    assert.equal('TEXCOORD_1' in cloth.primitives[0].attributes, Boolean(garment.fabric), name);
  }
});

test('fabric prints right-side up on every dress and gown, front and back', () => {
  assert.match(page, /texture2D\(uFront, vFabricUv \/ uFabricTile\)/); // no flip in the shader
  assert.match(page, /texture\.flipY = false/); // so image rows run top to bottom, as v must
  for (const name of Object.keys(GARMENTS).filter((key) => GARMENTS[key].fabric)) {
    const glb = fs.readFileSync(new URL(`../web/tryon/${name}`, import.meta.url));
    const jsonLength = glb.readUInt32LE(12);
    const { accessors, bufferViews, meshes } = JSON.parse(glb.subarray(20, 20 + jsonLength));
    const { attributes, indices } = meshes.find((mesh) => mesh.name.startsWith('Shirt')).primitives[0];
    const read = (index, size) => {
      const { bufferView, byteOffset = 0, componentType, count } = accessors[index];
      const view = bufferViews[bufferView];
      const start = 28 + jsonLength + (view.byteOffset ?? 0) + byteOffset;
      const [method, bytes] = { 5123: ['readUInt16LE', 2], 5125: ['readUInt32LE', 4], 5126: ['readFloatLE', 4] }[componentType];
      const stride = view.byteStride ?? size * bytes;
      return Array.from({ length: count }, (_, row) => Array.from(
        { length: size }, (_, column) => glb[method](start + row * stride + column * bytes)));
    };
    const positions = read(attributes.POSITION, 3);
    const uvs = read(attributes.TEXCOORD_1, 2);
    const triangles = read(indices, 1).flat();
    const down = { front: 0, back: 0 };
    const total = { front: 0, back: 0 };
    for (let i = 0; i < triangles.length; i += 3) {
      const [a, b, c] = triangles.slice(i, i + 3);
      const [du1, dv1] = [uvs[b][0] - uvs[a][0], uvs[b][1] - uvs[a][1]];
      const [du2, dv2] = [uvs[c][0] - uvs[a][0], uvs[c][1] - uvs[a][1]];
      const area = du1 * dv2 - du2 * dv1;
      if (Math.abs(area) < 1e-12) continue;
      // How height changes as v grows: negative means v runs down the cloth.
      const rise = (du1 * (positions[c][1] - positions[a][1]) - du2 * (positions[b][1] - positions[a][1])) / area;
      const side = positions[a][2] > 0 ? 'front' : 'back';
      total[side] += Math.abs(area);
      if (rise < 0) down[side] += Math.abs(area);
    }
    for (const side of ['front', 'back']) assert.ok(down[side] / total[side] > .97, `${name} ${side}`);
  }
});
