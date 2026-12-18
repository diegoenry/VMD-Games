// Reference fixture for FoldPark's cars, written by the website's own
// rideVehicles.js (createCartMesh).
//
//   cd <web> && npm ci            (once: three.js for the website's modules)
//   node tools/reference_carts.mjs --web <web>
//
// <web> is the Foldpark web app. The
// website's files are read, never changed: rideVehicles.js is imported from a
// temporary copy whose imports point at absolute file URLs, whose `add`
// helper records each part's finish and final vertices, and which exports
// `shell`. Writes tests/fixtures/carts.json: for each car, lead and second,
// per finish the bounding box and the vertex count; and the raw vertices of
// one rounded box and of Comet's hood shell. Development only: the plugin
// never runs Node.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.dirname(here);
const argWeb = process.argv.indexOf('--web');
if (argWeb < 0 || !process.argv[argWeb + 1]) {
  console.error('usage: node tools/reference_carts.mjs --web <the Foldpark web app>');
  process.exit(2);
}
const web = path.resolve(process.argv[argWeb + 1]);
const three = path.join(web, 'node_modules/three');
const threeUrl = pathToFileURL(path.join(three, 'build/three.module.js')).href;
const addonUrl = file => pathToFileURL(path.join(three, 'examples/jsm', file)).href;

let text = fs.readFileSync(path.join(web, 'src/rideVehicles.js'), 'utf8');
const patches = [
  ["from 'three';", `from '${threeUrl}';`],
  ["from 'three/addons/geometries/RoundedBoxGeometry.js';", `from '${addonUrl('geometries/RoundedBoxGeometry.js')}';`],
  ["from 'three/addons/utils/BufferGeometryUtils.js';", `from '${addonUrl('utils/BufferGeometryUtils.js')}';`],
  ['const parts = new Map();',
   "const parts = new Map(); const __names = new Map([[paint, 'paint'], [graphite, 'graphite'], [rubber, 'rubber'], [metal, 'metal'], [accent, 'accent'], [headlamp, 'headlamp'], [taillamp, 'taillamp']]);"],
  ['part.rotateX(rx).rotateY(ry).rotateZ(rz).translate(x, y, z);',
   'part.rotateX(rx).rotateY(ry).rotateZ(rz).translate(x, y, z); globalThis.__parts.push({ f: __names.get(material), p: Array.from(part.attributes.position.array) });']
];
for (const [from, to] of patches) {
  if (text.split(from).length !== 2) throw new Error(`rideVehicles.js: patch target not found once: ${from}`);
  text = text.replace(from, to);
}
text += '\nexport { shell };\n';
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'foldpark-ref-'));
fs.writeFileSync(path.join(dir, 'rideVehicles.js'), text);
const vehicles = await import(pathToFileURL(path.join(dir, 'rideVehicles.js')).href);
const { RoundedBoxGeometry } = await import(addonUrl('geometries/RoundedBoxGeometry.js'));

const round = v => Number(v.toPrecision(9));
const cars = {};
for (const { id } of vehicles.CARTS) {
  cars[id] = {};
  for (const lead of [true, false]) {
    globalThis.__parts = [];
    vehicles.createCartMesh(id, lead, 0.48);
    const finishes = {};
    for (const { f, p } of globalThis.__parts) {
      const b = (finishes[f] ??= { min: [Infinity, Infinity, Infinity], max: [-Infinity, -Infinity, -Infinity], vertices: 0 });
      for (let i = 0; i < p.length; i += 3) {
        const v = [p[i], p[i + 1], lead ? p[i + 2] : p[i + 2] * 0.865];
        for (let k = 0; k < 3; k++) { b.min[k] = Math.min(b.min[k], v[k]); b.max[k] = Math.max(b.max[k], v[k]); }
        b.vertices++;
      }
    }
    for (const b of Object.values(finishes)) { b.min = b.min.map(round); b.max = b.max.map(round); }
    cars[id][lead ? 'lead' : 'second'] = finishes;
  }
}
const hood = [[-1.49, 0.175, 0.257, 0.34], [-1.35, 0.26, 0.22, 0.431], [-0.79, 0.35, 0.25, 0.606], [-0.49, 0.53, 0.26, 0.64], [-0.35, 0.55, 0.27, 0.51]];
const out = {
  source: 'Foldpark src/rideVehicles.js createCartMesh(id, isLead, 0.48), three ' + JSON.parse(fs.readFileSync(path.join(three, 'package.json'))).version,
  cars,
  roundedBox: { args: [1.14, 0.15, 2.12, 1, 0.07], positions: Array.from(new RoundedBoxGeometry(1.14, 0.15, 2.12, 1, 0.07).attributes.position.array).map(round) },
  hood: { sections: hood, positions: Array.from(vehicles.shell(hood).attributes.position.array).map(round), index: Array.from(vehicles.shell(hood).index.array) }
};
fs.writeFileSync(path.join(root, 'tests/fixtures/carts.json'), JSON.stringify(out) + '\n');
console.log('wrote tests/fixtures/carts.json:', Object.keys(cars).join(' '));
