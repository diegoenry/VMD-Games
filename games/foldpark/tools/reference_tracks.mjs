// Reference fixtures for FoldPark's Tcl port, written by the website's own code.
//
//   cd <web> && npm ci            (once: three.js for the website's modules)
//   node tools/reference_tracks.mjs --web <web>
//
// <web> is the Foldpark web app. The
// website's files are read, never changed: coasterMath.js is imported from a
// temporary copy whose return value also carries ctrlMeta, nProteinCtrl and
// liftUp (values it computes and drops), with 'three' pointed at the same
// three.module.js the original resolves to. Writes tests/fixtures/*.json and
// tests/data/*.pdb. Development only: the plugin never runs Node.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.dirname(here);
const argWeb = process.argv.indexOf('--web');
if (argWeb < 0 || !process.argv[argWeb + 1]) {
  console.error('usage: node tools/reference_tracks.mjs --web <the Foldpark web app>');
  process.exit(2);
}
const web = path.resolve(process.argv[argWeb + 1]);
const threeUrl = pathToFileURL(path.join(web, 'node_modules/three/build/three.module.js')).href;
const THREE = await import(threeUrl);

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

const coaster = await patchedModule('coasterMath.js', [
  ['    controlPoints,\n    nativeEndU', '    controlPoints,\n    ctrlMeta, nProteinCtrl, liftUp,\n    nativeEndU']
]);
const { parseStructureText, getHydrophobicityNormalized } = await import(pathToFileURL(path.join(web, 'src/pdbParser.js')).href);
const { buildSeatFrames, sampleSeatFrame } = await import(pathToFileURL(path.join(web, 'src/rideCamera.js')).href);
const { buildTourStops } = await import(pathToFileURL(path.join(web, 'src/tourStops.js')).href);
const { sourceCoordinates, buildContactMap } = await import(pathToFileURL(path.join(web, 'src/contactMapMath.js')).href);
const { buildCoasterTrack, sampleTrackAtU, stepCoasterPhysics, WORLD_SCALE } = coaster;

const made = new Date().toISOString();
const three = THREE.REVISION;
const fixtures = path.join(root, 'tests', 'fixtures');
const data = path.join(root, '..', '..', 'tests', 'data');
fs.mkdirSync(fixtures, { recursive: true });
fs.mkdirSync(data, { recursive: true });

const v3 = v => [v.x, v.y, v.z];
const q4 = q => [q.x, q.y, q.z, q.w];
const write = (name, value) => fs.writeFileSync(path.join(fixtures, name), JSON.stringify(value) + '\n');

// --- the test structures ---------------------------------------------------------------
const pdbs = ['1MBN', '1UBQ', '1EMA', '1AOI', '1CLL'];
for (const id of pdbs) fs.copyFileSync(path.join(web, 'public/pdbs', id + '.pdb'), path.join(data, id + '.pdb'));
const ubq = fs.readFileSync(path.join(data, '1UBQ.pdb'), 'utf8').split(/\r?\n/);
fs.writeFileSync(path.join(data, '1UBQ_CA.pdb'),
  ubq.filter(l => l.startsWith('ATOM') && l.slice(12, 16) === ' CA ').join('\n') + '\nEND\n');
const texts = Object.fromEntries([...pdbs, '1UBQ_CA'].map(id => [id, fs.readFileSync(path.join(data, id + '.pdb'), 'utf8')]));
const structures = Object.fromEntries(Object.entries(texts).map(([id, t]) => [id, parseStructureText(t, id + '.pdb')]));

const residueOut = (r, withSS) => {
  const o = { resName: r.resName, resSeq: r.resSeq, iCode: r.iCode || '', x: r.x, y: r.y, z: r.z, bFactor: r.bFactor };
  if (withSS) o.ss = r.ss;
  return o;
};
const chainsOut = (s, withSS) => s.chains.map(c => ({ id: c.id, isNucleic: !!c.isNucleic, residues: c.residues.map(r => residueOut(r, withSS)) }));

write('parsed.json', Object.fromEntries(Object.entries(structures).map(([id, s]) =>
  [id, { center: v3(s.center), chains: chainsOut(s, false) }])));

const noSS = texts['1MBN'].split(/\r?\n/).filter(l => !/^(HELIX|SHEET)/.test(l)).join('\n');
const geometric = { '1UBQ_CA': structures['1UBQ_CA'], '1MBN_noSS': parseStructureText(noSS, '1MBN.pdb') };
write('geometric_ss.json', Object.fromEntries(Object.entries(geometric).map(([id, s]) => {
  const c = s.chains[0];
  return [id, { isNucleic: !!c.isNucleic, residues: c.residues.map(r => [r.x, r.y, r.z]), ss: c.residues.map(r => r.ss) }];
})));

// --- the cases -----------------------------------------------------------------------
const cases = [];
for (const s of [0, 0.62, 1]) for (const closed of [true, false]) cases.push(['1MBN', 'A', s, closed]);
for (const id of [['1UBQ', 'A'], ['1EMA', 'A'], ['1AOI', 'I']]) for (const closed of [true, false]) cases.push([...id, 0.62, closed]);

const toAngstrom = (track, center, p) => [p.x / WORLD_SCALE + center.x, (p.y - track.yShift) / WORLD_SCALE + center.y, p.z / WORLD_SCALE + center.z];
const basis = q => ({
  right: v3(new THREE.Vector3(1, 0, 0).applyQuaternion(q)),
  up: v3(new THREE.Vector3(0, 1, 0).applyQuaternion(q)),
  back: v3(new THREE.Vector3(0, 0, 1).applyQuaternion(q))
});
const SEAT_OFFSET = new THREE.Vector3(0, 1.12, -0.10);
const COCKPIT_PITCH = new THREE.Quaternion().setFromEuler(new THREE.Euler(-0.10, 0, 0, 'YXZ'));
const CHASE_PITCH = new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(1, 0, 0), -0.32);

for (const [id, chainId, smoothing, closeLoop] of cases) {
  const structure = structures[id];
  const options = { smoothing, helixLoopScale: 1.45, closeLoop, bankingStrength: 1.15 };
  const track = buildCoasterTrack(structure, chainId, options);
  const name = `${id}_${chainId}_s${Math.round(smoothing * 100)}_${closeLoop ? 'c' : 'o'}`;
  const { M } = track;
  const stride = Math.ceil(M / 400);
  const idx = [];
  for (let i = 0; i < M; i += stride) idx.push(i);

  const probesU = Array.from({ length: 20 }, (_, k) => k / 20);
  const frames = buildSeatFrames(track);
  const nRes = track.nRes;
  let bMin = Infinity, bMax = -Infinity;
  for (const r of track.residues) { bMin = Math.min(bMin, r.bFactor); bMax = Math.max(bMax, r.bFactor); }
  const bSpan = Math.max(1e-3, bMax - bMin);

  const physics = [];
  const runs = [[0.65, 600], [1.0, 600]];
  if (!closeLoop) runs.push([3.5, 20000]);
  for (const [speed, steps] of runs) {
    const state = { u: 0 };
    const trace = [];
    let reachedEnd = false, taken = 0;
    for (let k = 1; k <= steps; k++) {
      const r = stepCoasterPhysics(track, state, 1 / 60, { speedMultiplier: speed, physicsMode: 'physics' });
      taken = k;
      if (k % 30 === 0) trace.push([state.u, state.speed]);
      if (r.reachedEnd) { reachedEnd = true; break; }
    }
    physics.push({ speed, dt: 1 / 60, steps, taken, u: state.u, v: state.speed, reachedEnd, trace });
  }

  // The website's constant-speed ride ("Cruise").
  const cruise = (() => {
    const state = { u: 0 };
    const trace = [];
    let reachedEnd = false, taken = 0;
    for (let k = 1; k <= 600; k++) {
      const r = stepCoasterPhysics(track, state, 1 / 60, { speedMultiplier: 1.0, physicsMode: 'constant' });
      taken = k;
      if (k % 30 === 0) trace.push([state.u, state.speed]);
      if (r.reachedEnd) { reachedEnd = true; break; }
    }
    return { speed: 1.0, dt: 1 / 60, steps: 600, taken, u: state.u, v: state.speed, reachedEnd, trace };
  })();

  const poses = [0.05, 0.3, 0.55, 0.8, 0.97].map(u => {
    const lead = sampleTrackAtU(track, u);
    const seat = sampleSeatFrame(track, frames, u, new THREE.Quaternion());
    const eye = lead.position.clone().add(SEAT_OFFSET.clone().applyQuaternion(seat));
    const cockpitQ = seat.clone().multiply(COCKPIT_PITCH);
    const duTrail = 2.85 / Math.max(10, track.totalLength);
    let uTrail = u - duTrail;
    if (!track.closeLoop) uTrail = Math.max(0, uTrail);
    const chaseSeat = sampleSeatFrame(track, frames, uTrail, new THREE.Quaternion(), 0);
    const chasePos = new THREE.Vector3(0, 3.1, 5.8).applyQuaternion(chaseSeat).add(lead.position);
    const chaseQ = chaseSeat.clone().multiply(CHASE_PITCH);
    return {
      u,
      cockpit: { eye: toAngstrom(track, structure.center, eye), ...basis(cockpitQ) },
      chase: { eye: toAngstrom(track, structure.center, chasePos), ...basis(chaseQ) }
    };
  });

  const map = buildContactMap(sourceCoordinates(track.chain), false);
  const rows = [];
  for (let r = 0; r < map.bins; r++) rows.push(Array.from(map.occupied.subarray(r * map.bins, (r + 1) * map.bins)).join(''));

  write(`case_${name}.json`, {
    name, three, made,
    input: { center: v3(structure.center), chainId, options, chains: chainsOut(structure, true) },
    control: {
      count: track.controlPoints.length, nProtein: track.nProteinCtrl, liftUp: track.liftUp,
      points: track.controlPoints.map(v3),
      meta: track.ctrlMeta.map(m => [m.resFloat, m.loopWeight || 0, m.isLift ? 1 : 0])
    },
    track: {
      M, ds: track.ds, totalLength: track.totalLength, yShift: track.yShift, stride,
      points: idx.map(i => v3(track.points[i])), tangents: idx.map(i => v3(track.tangents[i])),
      normals: idx.map(i => v3(track.normals[i])), bendSpeeds: idx.map(i => track.bendSpeeds[i]),
      meta: idx.map(i => { const m = track.sampleMeta[i]; return [m.u, m.resFloat, m.resIdx, m.isLift ? 1 : 0, m.loopWeight, m.ss]; })
    },
    probes: probesU.map(u => {
      const p = sampleTrackAtU(track, u);
      return { u, position: v3(p.position), tangent: v3(p.tangent), normal: v3(p.normal), resFloat: p.resFloat, resIdx: p.meta.resIdx };
    }),
    seat: {
      stride, quats: idx.map(i => q4(frames[i])),
      probes: [0, 0.1, 0.2, 0.33, 0.5, 0.61, 0.75, 0.9, 0.99, 0.999].map(progress =>
        ({ progress, quat: q4(sampleSeatFrame(track, frames, progress, new THREE.Quaternion())) }))
    },
    poses,
    physics,
    cruise,
    colors: {
      rainbow: idx.map(i => track.sampleMeta[i].isLift ? null : track.sampleMeta[i].resFloat / Math.max(1, nRes - 1)),
      hydro: idx.map(i => track.sampleMeta[i].isLift ? null : getHydrophobicityNormalized(track.sampleMeta[i].residue.resName)),
      bfactor: idx.map(i => track.sampleMeta[i].isLift ? null : (track.sampleMeta[i].residue.bFactor - bMin) / bSpan)
    },
    contacts: { cutoff: map.cutoff, bins: map.bins, pairs: map.pairs, rows },
    stops: buildTourStops(track).map(s => ({
      u: s.u, label: s.label, kind: s.kind, title: s.title, text: s.text,
      partnerU: s.partnerU ?? null, partnerLabel: s.partnerLabel ?? null
    }))
  });
  console.log(`${name}: M ${M}, control ${track.controlPoints.length}, stops ${buildTourStops(track).length}`);
}

// --- three.js curves and quaternions ---------------------------------------------------
let seed = 12345;
const rand = () => ((seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648);
const pts = (n, scale) => Array.from({ length: n }, (_, i) => new THREE.Vector3(
  scale * Math.cos(i * 0.9) + 3 * rand(), scale * Math.sin(i * 0.7) + 3 * rand(), 2 * i + 3 * rand()));
const sets = {
  closed: [pts(12, 20), true],
  open: [pts(9, 15), false],
  coincident: [(() => { const p = pts(7, 10); p.splice(3, 0, p[3].clone()); return p; })(), false],
  three: [pts(3, 8), false]
};
const curves = [];
for (const [label, [points, closed]] of Object.entries(sets)) {
  for (const divisions of [200, 3200]) {
    const curve = new THREE.CatmullRomCurve3(points.map(p => p.clone()), closed, 'centripetal', 0.5);
    curve.arcLengthDivisions = divisions;
    const lengths = curve.getLengths();
    const us = [0, 0.01, 0.1, 0.2, 0.25, 0.333, 0.5, 0.61, 0.75, 0.9, 0.99, 0.9999, 1];
    const ts = [0, 0.05, 0.3, 0.5, 0.71, 0.95, 1];
    curves.push({
      name: `${label}_${divisions}`, closed, divisions, points: points.map(v3),
      length: curve.getLength(),
      lengths: lengths.filter((_, i) => i % 50 === 0 || i === lengths.length - 1).map((l, k, all) => l),
      lengthIndex: lengths.map((_, i) => i).filter(i => i % 50 === 0 || i === lengths.length - 1),
      spaced: curve.getSpacedPoints(97).map(v3),
      utot: us.map(u => [u, curve.getUtoTmapping(u)]),
      points_at: ts.map(t => [t, v3(curve.getPoint(t))]),
      tangent: ts.map(t => [t, v3(curve.getTangent(t))])
    });
  }
}
const beziers = [[new THREE.Vector3(0, 0, 0), new THREE.Vector3(10, 5, 0), new THREE.Vector3(20, -5, 3), new THREE.Vector3(30, 0, 8)],
  [new THREE.Vector3(5, 1, 2), new THREE.Vector3(5, 1, 2), new THREE.Vector3(-4, 9, 7), new THREE.Vector3(1, 12, -3)]]
  .map((p, k) => {
    const b = new THREE.CubicBezierCurve3(...p);
    return { name: `bezier${k}`, points: p.map(v3), length: b.getLength(),
      at: [0, 0.1, 0.2, 0.35, 0.5, 0.65, 0.8, 0.95, 1].map(t => [t, v3(b.getPoint(t))]) };
  });
const q = () => new THREE.Quaternion(rand() - 0.5, rand() - 0.5, rand() - 0.5, rand() - 0.5).normalize();
const qa = q(), qb = q(), qc = q();
const near = qa.clone(); near.x += 1e-7; near.normalize();
const opposite = new THREE.Quaternion(-qb.x, -qb.y, -qb.z, -qb.w);
const slerps = [[qa, qb, 0], [qa, qb, 1], [qa, qb, 0.3], [qa, near, 0.5], [qa, opposite, 0.4], [qc, qb, 0.75]]
  .map(([a, b, t]) => ({ a: q4(a), b: q4(b), t, out: q4(a.clone().slerp(b, t)) }));
write('curves.json', { three, made, curves, beziers, slerps });
console.log(`wrote ${cases.length} cases, curves, parsed, geometric_ss with three ${three}`);
