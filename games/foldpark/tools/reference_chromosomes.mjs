// Reference fixtures for FoldPark's chromosome rides, written by the website's
// own code for synthetic models made here (no data of anyone's).
//
//   node tools/reference_chromosomes.mjs --web <the Foldpark web app>
//
// Writes tests/fixtures/chrom_*.json and the repository's
// tests/data/synthetic_*.ndb. The website's files are read, never changed:
// coasterMath.js is imported from a temporary copy that also returns ctrlMeta,
// nProteinCtrl and liftUp, as in reference_tracks.mjs. Development only.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.dirname(here);
const argWeb = process.argv.indexOf('--web');
if (argWeb < 0 || !process.argv[argWeb + 1]) {
  console.error('usage: node tools/reference_chromosomes.mjs --web <the Foldpark web app>');
  process.exit(2);
}
const web = path.resolve(process.argv[argWeb + 1]);
const source = file => pathToFileURL(path.join(web, 'src', file)).href;
const threeUrl = pathToFileURL(path.join(web, 'node_modules/three/build/three.module.js')).href;
const THREE = await import(threeUrl);

let text = fs.readFileSync(path.join(web, 'src/coasterMath.js'), 'utf8').replace(/from 'three';/g, `from '${threeUrl}';`);
const target = '    controlPoints,\n    nativeEndU';
if (text.split(target).length !== 2) throw new Error('coasterMath.js: patch target not found once');
text = text.replace(target, '    controlPoints,\n    ctrlMeta, nProteinCtrl, liftUp,\n    nativeEndU');
const copy = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'foldpark-ref-')), 'coasterMath.js');
fs.writeFileSync(copy, text);
const { buildCoasterTrack, sampleTrackAtU, stepCoasterPhysics, WORLD_SCALE } = await import(pathToFileURL(copy).href);
const { parseNDBText } = await import(source('chromosome.js'));
const { buildSeatFrames, sampleSeatFrame } = await import(source('rideCamera.js'));
const { buildTourStops } = await import(source('tourStops.js'));
const { sourceCoordinates, buildContactMap } = await import(source('contactMapMath.js'));

const made = new Date().toISOString();
const fixtures = path.join(root, 'tests', 'fixtures');
const data = path.join(root, '..', '..', 'tests', 'data');
const v3 = v => [v.x, v.y, v.z];
const q4 = q => [q.x, q.y, q.z, q.w];

// --- the models ------------------------------------------------------------------------
let seed = 20261219;
const rand = () => ((seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648);
const gauss = () => Math.sqrt(-2 * Math.log(1 - rand())) * Math.cos(2 * Math.PI * rand());

// A walk of about 1 nm a step that keeps some of its direction and is drawn back to the middle.
function walk(n) {
  const p = [0, 0, 0], d = [1, 0, 0], out = [];
  const size = 1.1 * Math.cbrt(n);
  for (let i = 0; i < n; i++) {
    out.push([...p]);
    for (let k = 0; k < 3; k++) d[k] = 0.55 * d[k] + 0.6 * gauss() - 0.35 * p[k] / size;
    const l = Math.hypot(...d), step = 0.85 + 0.3 * rand();
    for (let k = 0; k < 3; k++) { d[k] /= l; p[k] += d[k] * step; }
  }
  return out;
}
const bead = (serial, type, chain, seq, p, bp) => ['CHROM', String(serial).padStart(9), type.padEnd(2), chain.padEnd(5),
  String(seq).padStart(7), ...p.map(x => x.toFixed(6).padStart(14)), ...(bp ? bp.map(b => String(b).padStart(12)) : [])].join(' ');
const file = (title, lines) => ['HEADER    Synthetic chromosome model', `TITLE     ${title}`, 'MODEL     1', ...lines, 'ENDMDL', 'END', ''].join('\n');

const cycle = ['A1', 'B1', 'A2', 'B3', 'NA', 'B2', 'B4'];
const types = [];
for (let k = 0; types.length < 320; k++) {
  for (let left = 11 + Math.floor(30 * rand()); left > 0; left--) types.push(cycle[k % cycle.length]);
}
const models = {
  walk: file('FoldPark test walk', walk(320).map((p, i) => [p, i + 1]).filter(([, s]) => s < 201 || s > 210)
    .map(([p, s], i) => bead(i + 1, types[s - 1], '1', s, p, [(s - 1) * 50000 + 1, s * 50000]))),
  short: file('FoldPark test short', walk(6).map((p, i) => bead(i + 1, String(i), 'chr2', i + 1, p))),
  loop: file('FoldPark test loop', Array.from({ length: 40 }, (_, i) => {
    const a = 2 * Math.PI * (i % 39) / 39;
    return bead(i + 1, i < 20 ? 'A' : 'B', 'chr3', i + 1, [6 * Math.cos(a), 6 * Math.sin(a), 1.5 * Math.sin(3 * a)], [i * 5000, (i + 1) * 5000]);
  })),
  // OpenMiChroM's writer: fixed columns, the chain split as "A   1"
  split: file('FoldPark test split', walk(60).map((p, i) => 'CHROM  ' + String(i + 1).padStart(8) + ' ' + (i < 30 ? 'A1' : 'B1') +
    '      ' + 'A' + '   1' + ' ' + String(i + 1).padStart(8) + p.map(x => x.toFixed(3).padStart(8)).join('') +
    String(i * 50000 + 1).padStart(10) + String((i + 1) * 50000).padStart(10)))
};

// --- the cases -------------------------------------------------------------------------
const cases = [];
for (const m of ['walk', 'loop']) for (const s of [0, 0.62, 0.9]) for (const closed of [true, false]) cases.push([m, s, closed]);
cases.push(['short', 0.9, true], ['split', 0.9, true]);

// the rides' space in the website's scaled Å, the model's centre at the origin
const toScaled = (track, p) => [p.x / WORLD_SCALE, (p.y - track.yShift) / WORLD_SCALE, p.z / WORLD_SCALE];
const basis = q => ({
  right: v3(new THREE.Vector3(1, 0, 0).applyQuaternion(q)),
  up: v3(new THREE.Vector3(0, 1, 0).applyQuaternion(q)),
  back: v3(new THREE.Vector3(0, 0, 1).applyQuaternion(q))
});
const SEAT_OFFSET = new THREE.Vector3(0, 1.12, -0.10);
const COCKPIT_PITCH = new THREE.Quaternion().setFromEuler(new THREE.Euler(-0.10, 0, 0, 'YXZ'));
const CHASE_PITCH = new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(1, 0, 0), -0.32);

function medianSpacing(ndb, pieces) {
  // from the file's own numbers, over the pieces the website kept
  const at = new Map();
  for (const line of ndb.split('\n').filter(l => l.startsWith('CHROM'))) {
    const split = line[24] === 'A' && /^\s*\d+$/.test(line.slice(25, 29)) && line[29] === ' ';
    const f = line.trim().split(/\s+/);
    const [s, ...p] = split ? [30, 38, 46, 54].map(c => Number(line.slice(c, c + 8))) : [f[4], f[5], f[6], f[7]].map(Number);
    at.set(s, p);
  }
  const d = [];
  for (const c of pieces) for (let i = 1; i < c.residues.length; i++) {
    const a = at.get(c.residues[i - 1].resSeq), b = at.get(c.residues[i].resSeq);
    const l = Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
    if (l > 0) d.push(l);
  }
  d.sort((a, b) => a - b);
  const mid = Math.floor(d.length / 2);
  return d.length % 2 ? d[mid] : (d[mid - 1] + d[mid]) / 2;
}

for (const [m, ndb] of Object.entries(models)) fs.writeFileSync(path.join(data, `synthetic_${m}.ndb`), ndb);

for (const [model, smoothing, closeLoop] of cases) {
  const structure = parseNDBText(models[model], model + '.ndb');
  const options = { smoothing, helixLoopScale: 1.45, closeLoop, bankingStrength: 1.15 };
  const chainId = structure.chains[0].id;
  const track = buildCoasterTrack(structure, chainId, options);
  const { M, nRes } = track;
  const stride = Math.ceil(M / 400);
  const idx = [];
  for (let i = 0; i < M; i += stride) idx.push(i);
  const frames = buildSeatFrames(track);

  const run = (speed, steps, physicsMode) => {
    const state = { u: 0 }, trace = [];
    let reachedEnd = false, taken = 0;
    for (let k = 1; k <= steps; k++) {
      const r = stepCoasterPhysics(track, state, 1 / 60, { speedMultiplier: speed, physicsMode });
      taken = k;
      if (k % 30 === 0) trace.push([state.u, state.speed]);
      if (r.reachedEnd) { reachedEnd = true; break; }
    }
    return { speed, dt: 1 / 60, steps, taken, u: state.u, v: state.speed, reachedEnd, trace };
  };
  const physics = [run(0.65, 600, 'physics'), run(1.0, 600, 'physics')];
  if (!closeLoop) physics.push(run(3.5, 20000, 'physics'));

  const poses = [0.05, 0.3, 0.55, 0.8, 0.97].map(u => {
    const lead = sampleTrackAtU(track, u);
    const seat = sampleSeatFrame(track, frames, u, new THREE.Quaternion());
    const eye = lead.position.clone().add(SEAT_OFFSET.clone().applyQuaternion(seat));
    let uTrail = u - 2.85 / Math.max(10, track.totalLength);
    if (!closeLoop) uTrail = Math.max(0, uTrail);
    const chaseSeat = sampleSeatFrame(track, frames, uTrail, new THREE.Quaternion(), 0);
    const chasePos = new THREE.Vector3(0, 3.1, 5.8).applyQuaternion(chaseSeat).add(lead.position);
    return {
      u,
      cockpit: { eye: toScaled(track, eye), ...basis(seat.clone().multiply(COCKPIT_PITCH)) },
      chase: { eye: toScaled(track, chasePos), ...basis(chaseSeat.clone().multiply(CHASE_PITCH)) }
    };
  });

  const map = buildContactMap(sourceCoordinates(track.chain), true);
  const rows = [];
  for (let r = 0; r < map.bins; r++) rows.push(Array.from(map.occupied.subarray(r * map.bins, (r + 1) * map.bins)).join(''));
  const stops = buildTourStops(track);
  const name = `${model}_s${Math.round(smoothing * 100)}_${closeLoop ? 'c' : 'o'}`;
  fs.writeFileSync(path.join(fixtures, `chrom_${name}.json`), JSON.stringify({
    name, three: THREE.REVISION, made, file: `synthetic_${model}.ndb`, title: structure.title,
    input: { chainId, options },
    parsed: structure.chains.map(c => ({ id: c.id, beads: c.residues.map(r => [r.resSeq, r.compartment, r.startBp, r.endBp]) })),
    scale: 3.8 / medianSpacing(models[model], structure.chains),
    nativeEndU: track.nativeEndU,
    control: {
      count: track.controlPoints.length, nProtein: track.nProteinCtrl, liftUp: track.liftUp,
      points: track.controlPoints.map(v3), meta: track.ctrlMeta.map(c => [c.resFloat, c.loopWeight || 0, c.isLift ? 1 : 0])
    },
    track: {
      M, ds: track.ds, totalLength: track.totalLength, yShift: track.yShift, stride,
      points: idx.map(i => v3(track.points[i])), tangents: idx.map(i => v3(track.tangents[i])),
      normals: idx.map(i => v3(track.normals[i])), bendSpeeds: idx.map(i => track.bendSpeeds[i]),
      meta: idx.map(i => { const s = track.sampleMeta[i]; return [s.u, s.resFloat, s.resIdx, s.isLift ? 1 : 0, s.loopWeight, s.ss]; })
    },
    probes: Array.from({ length: 20 }, (_, k) => {
      const p = sampleTrackAtU(track, k / 20);
      return { u: k / 20, position: v3(p.position), tangent: v3(p.tangent), normal: v3(p.normal), resFloat: p.resFloat,
        resIdx: p.meta.resIdx, isLift: p.meta.isLift ? 1 : 0, ss: p.meta.ss };
    }),
    seat: {
      stride, quats: idx.map(i => q4(frames[i])),
      probes: [0, 0.1, 0.2, 0.33, 0.5, 0.61, 0.75, 0.9, 0.99, 0.999].map(progress =>
        ({ progress, quat: q4(sampleSeatFrame(track, frames, progress, new THREE.Quaternion())) }))
    },
    poses, physics, cruise: run(1.0, 600, 'constant'),
    colors: {
      rainbow: idx.map(i => track.sampleMeta[i].isLift ? null : track.sampleMeta[i].resFloat / Math.max(1, nRes - 1)),
      compartment: idx.map(i => track.sampleMeta[i].isLift ? null : track.sampleMeta[i].residue.compartment)
    },
    contacts: { cutoff: map.cutoff, bins: map.bins, pairs: map.pairs, rows },
    stops: stops.map(s => ({ u: s.u, label: s.label, kind: s.kind, title: s.title, text: s.text,
      partnerU: s.partnerU ?? null, partnerLabel: s.partnerLabel ?? null }))
  }) + '\n');
  console.log(`${name}: M ${M}, control ${track.controlPoints.length}, stops ${stops.length}`);
}
