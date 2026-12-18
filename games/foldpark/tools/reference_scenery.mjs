// Reference fixture for FoldPark's scenery, written by the website's own
// scenery code.
//
//   cd <web> && npm ci            (once: three.js for the website's modules)
//   node tools/reference_scenery.mjs --web <web>
//
// <web> is the Foldpark web app. The
// website's files are read, never changed: scenery.js is imported from a
// temporary copy that exports seededRandom and sceneryBatch, points its
// imports at absolute file URLs, and records every shape its `add` helper
// bakes (kind, colour, position, quaternion, scale) before baking it. The
// panoramas themselves are not read here (tools/panoramas.py does that):
// panorama() needs a browser. Writes tests/fixtures/scenery.json.
// Development only: the plugin never runs Node.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.dirname(here);
const argWeb = process.argv.indexOf('--web');
if (argWeb < 0 || !process.argv[argWeb + 1]) {
  console.error('usage: node tools/reference_scenery.mjs --web <the Foldpark web app>');
  process.exit(2);
}
const web = path.resolve(process.argv[argWeb + 1]);
const threeUrl = pathToFileURL(path.join(web, 'node_modules/three/build/three.module.js')).href;
const THREE = await import(threeUrl);
const srcUrl = file => pathToFileURL(path.join(web, 'src', file)).href;

function patchedModule(file, patches) {
  let text = fs.readFileSync(path.join(web, 'src', file), 'utf8');
  text = text.replace(/from 'three';/g, `from '${threeUrl}';`);
  for (const [from, to] of patches) {
    if (text.split(from).length !== 2) throw new Error(`${file}: patch target not found once: ${from}`);
    text = text.replace(from, to);
  }
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'foldpark-ref-'));
  const copy = path.join(dir, file);
  fs.writeFileSync(copy, text);
  return import(pathToFileURL(copy).href);
}

const addons = pathToFileURL(path.join(web, 'node_modules/three/examples/jsm/utils/BufferGeometryUtils.js')).href;
globalThis.__shapes = [];
const scenery = await patchedModule('scenery.js', [
  ["from 'three/addons/utils/BufferGeometryUtils.js';", `from '${addons}';`],
  ["from './cellularDrift.js';", `from '${srcUrl('cellularDrift.js')}';`],
  ["from './solarEclipse.js';", `from '${srcUrl('solarEclipse.js')}';`],
  ['function seededRandom(seed) {', 'export function seededRandom(seed) {'],
  ['function sceneryBatch(theme) {', 'export function sceneryBatch(theme) {'],
  ['  const add = (geometry, color, position, rotation, scale) => {\n',
   '  const add = (geometry, color, position, rotation, scale) => {\n' +
   '    globalThis.__shapes.push({ kind: geometry.type, color, position: [position.x, position.y, position.z],\n' +
   '      quaternion: [rotation.x, rotation.y, rotation.z, rotation.w], scale: [scale.x, scale.y, scale.z] });\n']
]);
const { seededRandom, sceneryBatch } = scenery;
const { installSolarEclipse } = await import(srcUrl('solarEclipse.js'));
const { installCellularDrift } = await import(srcUrl('cellularDrift.js'));

const made = new Date().toISOString();
const three = THREE.REVISION;
const out = path.join(root, 'tests', 'fixtures', 'scenery.json');
const v3 = v => [v.x, v.y, v.z];

// The website's seeds, and night's (unseeded on the website; seeded here).
const random = {};
for (const seed of [29352, 48253, 9385, 75712, 6385, 50816]) {
  const r = seededRandom(seed);
  random[`seed${seed}`] = Array.from({ length: 8 }, () => r());
}

// The unit shapes, as their triangles' corners.
const corners = g => {
  const p = (g.index ? g.toNonIndexed() : g).getAttribute('position');
  return Array.from({ length: p.count }, (_, i) => [p.getX(i), p.getY(i), p.getZ(i)]);
};
const icosahedron = corners(new THREE.IcosahedronGeometry(1, 0));
const box = corners(new THREE.BoxGeometry(1, 1, 1));

const kinds = { CylinderGeometry: 'rod', IcosahedronGeometry: 'rock', TorusGeometry: 'hoop', BoxGeometry: 'crate' };
const shapes = {};
for (const theme of ['aurora', 'reef', 'nebula']) {
  globalThis.__shapes = [];
  sceneryBatch(theme);
  shapes[theme] = globalThis.__shapes.map(s => {
    if (!kinds[s.kind]) throw new Error(`${theme}: unknown shape ${s.kind}`);
    return { ...s, kind: kinds[s.kind], color: s.color.toLowerCase() };
  });
}

const stubScene = () => ({});
const headlight = () => ({});

// Eclipse: the stars' directions and light, the sun of the wide composition.
const eclipseGroup = new THREE.Group();
installSolarEclipse(stubScene(), eclipseGroup, headlight(), seededRandom(75712));
const starsObj = eclipseGroup.children.find(c => c.isPoints);
const sp = starsObj.geometry.getAttribute('position'), sl = starsObj.geometry.getAttribute('light');
const stars = Array.from({ length: sp.count }, (_, i) =>
  ({ d: [sp.getX(i), sp.getY(i), sp.getZ(i)], light: [sl.getX(i), sl.getY(i)] }));
const sun = v3(new THREE.Vector3().setFromSphericalCoords(1, Math.PI / 2 - .296, Math.PI + .525 + .415));

// Cellular: the 97 cells, then the first 1500 particles.
const cellGroup = new THREE.Group();
installCellularDrift(stubScene(), cellGroup, headlight(), seededRandom(6385));
const suspension = cellGroup.children.find(c => c.geometry && c.geometry.getAttribute('origin'));
const origin = suspension.geometry.getAttribute('origin'), tint = suspension.geometry.getAttribute('tint');
const body = i => ({ d: [origin.getX(i), origin.getY(i), origin.getZ(i)], radius: origin.getW(i),
  tint: [tint.getX(i), tint.getY(i), tint.getZ(i), tint.getW(i)] });
const cells = Array.from({ length: 97 }, (_, i) => body(i));
const particles = Array.from({ length: 1500 }, (_, i) => body(97 + i));

fs.writeFileSync(out, JSON.stringify({
  three, made, random, icosahedron, box, shapes,
  eclipse: { sun, stars }, cellular: { cells, particles }
}) + '\n');
console.log(`scenery: aurora ${shapes.aurora.length}, reef ${shapes.reef.length}, nebula ${shapes.nebula.length} shapes; ` +
  `${stars.length} stars; ${cells.length} cells, ${particles.length} particles; three ${three}`);
