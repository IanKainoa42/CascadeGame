// gen-fixtures.mjs — golden-fixture generator for the CascadeEngine Swift port.
//
// Ground truth is the LIVE JS engine in prototypes/cascade-hex.html — never a copy:
//  * Resolution fixtures  : the ENGINE block (between the ENGINE / END ENGINE markers)
//                           is extracted at runtime and executed in a node:vm sandbox.
//  * Move / AI fixtures   : the actual game page is driven headlessly via Playwright,
//                           with delay() patched to instant and Math.random seeded
//                           (mulberry32), so the real onClick/runAction/finishMove/
//                           advanceTurn code paths produce the expected states.
//
// Output: ios/CascadeEngine/Tests/CascadeEngineTests/Fixtures/*.json
//   resolution.json      — pure cascade resolution: pre-board -> per-wave exploding
//                          sets + final board + chain/collapse counts
//   resolution-deep.json — a subset that also snapshots the full board after every wave
//   moves.json           — momentum-move & turn-flow edge cases (post-finishMove state)
//   ai-games.json        — seeded AI self-play games: (seed, moves, final state)
//   manifest.json        — counts + sha256 of each file (regeneration determinism check)
//
// Cell wire format (compact): [o, c, k, v, f, w]
//   o = owner (-1 for none), c = count, k = cracks, v = isVoid (0/1),
//   f = frozen turns left, w = wall turns left
//
// Run:  npm i playwright-core   (chromium at /opt/pw-browsers, PLAYWRIGHT_BROWSERS_PATH set)
//       node tools/gen-fixtures.mjs
// The generator is fully deterministic: two runs produce byte-identical files.

import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { createContext, runInContext } from 'node:vm';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const HTML = join(ROOT, 'prototypes', 'cascade-hex.html');
const OUT = join(ROOT, 'ios', 'CascadeEngine', 'Tests', 'CascadeEngineTests', 'Fixtures');
mkdirSync(OUT, { recursive: true });

/* ---------------- mulberry32 (shared determinism contract with SeededRNG.swift) ---------------- */
function mulberry32(seed) {
  let a = seed >>> 0;
  return function () {
    a = (a + 0x6D2B79F5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t = (t ^ (t + Math.imul(t ^ (t >>> 7), t | 61))) >>> 0;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
// source string for injection into the Playwright page (kept identical to the above)
const MULBERRY_SRC = mulberry32.toString();

/* ---------------- extract + sandbox the live ENGINE block ---------------- */
const html = readFileSync(HTML, 'utf8');
const m = html.match(/\/\* -+ ENGINE[\s\S]*?\*\/([\s\S]*?)\/\* -+ END ENGINE -+ \*\//);
if (!m) throw new Error('ENGINE markers not found in cascade-hex.html');
const engineSrc = m[1];
const sandbox = {};
createContext(sandbox);
runInContext(engineSrc + '\nthis.__api={DIRS,genCoords,buildAdj,critMass,findExploding,distinctOwners,applyWave,resolvePure};', sandbox);
const E = sandbox.__api;

/* ---------------- helpers ---------------- */
const packCell = (c) => [c.owner == null ? -1 : c.owner, c.count, c.cracks, c.isVoid ? 1 : 0, c.frozen || 0, c.wall || 0];
const packCells = (cells) => cells.map(packCell);
const cloneCells = (cells) => cells.map((c) => ({ ...c }));
const freshCell = () => ({ owner: null, count: 0, cracks: 0, isVoid: false, frozen: 0, wall: 0 });

// resolvePure with wave observation. Only observes — applyWave/findExploding are the live engine's.
function traceResolve(cells, adj, crackLimit, mode, deep) {
  let chain = 0, collapses = 0, guard = 0;
  const waves = [];
  while (guard++ < 200000) {
    if (E.distinctOwners(cells).size <= 1) break;
    const ex = E.findExploding(cells, adj);
    if (!ex.length) break;
    chain += ex.length;
    const c = E.applyWave(cells, adj, crackLimit, mode, ex);
    collapses += c;
    const w = { ex };
    if (deep) w.cells = packCells(cells);
    waves.push(w);
  }
  return { waves, chain, collapses };
}

function randomBoard(rng, coords, adj, players, crackLimit) {
  const cells = coords.map(() => freshCell());
  for (let i = 0; i < cells.length; i++) {
    const c = cells[i], r = rng();
    if (r < 0.08) { c.isVoid = true; continue; }
    if (r < 0.13) { c.wall = 1 + Math.floor(rng() * players); continue; }
    if (r < 0.55) continue; // empty
    c.owner = Math.floor(rng() * players);
    const cm = E.critMass(cells, adj, i); // approximate; voids later in the loop shift cm slightly — fine, still deterministic
    c.count = 1 + Math.floor(rng() * (cm + 1));
    c.cracks = Math.floor(rng() * Math.min(3, crackLimit));
    if (rng() < 0.06) c.frozen = 1 + Math.floor(rng() * players);
  }
  return cells;
}

/* ---------------- 1) resolution fixtures (vm, pure engine) ---------------- */
const resolution = [];
const resolutionDeep = [];
{
  const RADII = [2, 3, 4], MODES = ['clash', 'instant'], LIMITS = [99, 3, 2];
  let seed = 1000;
  for (const radius of RADII) {
    const coords = E.genCoords(radius), adj = E.buildAdj(coords);
    for (const mode of MODES) {
      for (const crackLimit of LIMITS) {
        for (let n = 0; n < 12; n++) {
          const rng = mulberry32(seed++);
          const players = 2 + Math.floor(rng() * 3); // 2..4
          const pre = randomBoard(rng, coords, adj, players, crackLimit);
          const work = cloneCells(pre);
          const deep = n < 2; // first two per config get full per-wave snapshots
          const trace = traceResolve(work, adj, crackLimit, mode, deep);
          // self-consistency: the engine's own resolvePure on a fresh clone must land identically
          const check = cloneCells(pre);
          const pureRes = E.resolvePure(check, adj, crackLimit, mode);
          if (JSON.stringify(packCells(check)) !== JSON.stringify(packCells(work)) ||
              pureRes.chain !== trace.chain || pureRes.collapses !== trace.collapses) {
            throw new Error(`self-consistency failure at seed ${seed - 1}`);
          }
          const fx = {
            name: `res-r${radius}-${mode}-cl${crackLimit}-${n}`,
            radius, mode, crackLimit,
            pre: packCells(pre),
            waves: trace.waves.map((w) => w.ex),
            post: packCells(work),
            chain: trace.chain, collapses: trace.collapses,
          };
          (deep ? resolutionDeep : resolution).push(deep ? { ...fx, waveCells: trace.waves.map((w) => w.cells) } : fx);
        }
      }
    }
  }
}

/* ---------------- 2) Playwright ground truth for turn flow, momentum moves, AI games ---------------- */
const { chromium } = await import('playwright-core');
const browser = await chromium.launch({ executablePath: '/opt/pw-browsers/chromium-1194/chrome-linux/chrome' });
const page = await browser.newPage();
const pageErrors = [];
page.on('pageerror', (e) => pageErrors.push(e.message));
await page.goto('file://' + HTML);
await page.waitForTimeout(300);
await page.evaluate(`
  window.__mulberry32 = ${MULBERRY_SRC};
  // make animations instant: delay() is a top-level function declaration -> writable binding
  delay = () => new Promise(r => setTimeout(r, 0));
  window.__snap = () => ({
    cells: state.cells.map(c => [c.owner==null?-1:c.owner, c.count, c.cracks, c.isVoid?1:0, c.frozen||0, c.wall||0]),
    current: state.current,
    alive: state.alive.slice(),
    everOwned: state.everOwned.slice(),
    hasMoved: state.hasMoved.slice(),
    charges: state.moveCharges.map(o => ({...o})),
    gameOver: state.gameOver,
    winner: state.winner,
  });
  window.__idle = async () => { for(let i=0;i<4000;i++){ if(!state.busy) return true; await new Promise(r=>setTimeout(r,5)); } return false; };
`);

const sizeOf = { 2: 'S', 3: 'M', 4: 'L' };

async function freshGame(players, radius, capture, decay) {
  await page.evaluate(([players, size, capture, decay]) => {
    settings.players = players; settings.size = size; settings.capture = capture;
    settings.decay = decay; settings.speed = 'fast';
    settings.seats = [false, false, false, false]; // all human: onClick permitted, no scheduleAI interference
    newGame();
  }, [players, sizeOf[radius], capture, decay]);
}

/* ----- 2a) momentum-move / turn-flow edge fixtures ----- */
// Each scenario: set up state in-page, perform the move through the REAL code path, snapshot after finishMove.
const moves = [];
async function moveFixture(name, players, radius, capture, decay, setup, act) {
  await freshGame(players, radius, capture, decay);
  const pre = await page.evaluate(setup); // returns any scenario info (e.g. chosen indices)
  const preSnap = await page.evaluate(`__snap()`);
  const acted = await page.evaluate(act, pre);
  const settled = await page.evaluate(`__idle()`);
  if (!settled) throw new Error(`scenario ${name} never settled`);
  const post = await page.evaluate(`__snap()`);
  moves.push({ name, players, radius, capture, decay, info: pre, act: acted, pre: preSnap, post });
}

// pick helpers injected as strings (evaluated in page)
const PICK_INTERIOR = `(() => { for (let i = 0; i < state.cells.length; i++) if (!state.cells[i].isVoid && state.adj[i].length >= 5) return i; })()`;
const PICK_CORNER = `(() => { let b=-1,m=99; for (let i = 0; i < state.cells.length; i++){ const n=state.adj[i].filter(k=>!state.cells[k].isVoid).length; if(n<m){m=n;b=i;} } return b; })()`;

// -- catalyst blocked with no enemy on board (v1.5 fix): state unchanged, charge unspent, no game over
await moveFixture('catalyst-no-enemy-blocked', 2, 4, 'clash', 'normal',
  `(() => { const c = ${PICK_CORNER}; state.moveMode='catalyst'; return { target: c }; })()`,
  (pre) => { onClick(pre.target); return { kind: 'catalyst', cell: pre.target, player: 0 }; });

// -- catalyst with enemy present: forces burst
await moveFixture('catalyst-bursts-with-enemy', 2, 3, 'clash', 'stable',
  `(() => { const c = ${PICK_INTERIOR}; const e = state.adj[c][0];
     state.cells[e].owner = 1; state.cells[e].count = 1;
     state.cells[c].owner = 0; state.cells[c].count = 1;
     state.everOwned = [true, true];
     state.moveMode = 'catalyst'; return { target: c, enemy: e }; })()`,
  (pre) => { onClick(pre.target); return { kind: 'catalyst', cell: pre.target, player: 0 }; });

// -- bulwark on move 1: NOT an elimination (v1.6 fix)
await moveFixture('bulwark-move1-no-loss', 2, 4, 'clash', 'normal',
  `(() => { const c = ${PICK_CORNER}; state.moveMode='bulwark'; return { target: c }; })()`,
  (pre) => { onClick(pre.target); return { kind: 'bulwark', cell: pre.target, player: 0 }; });

// -- dampen: frozen cell absorbs a burst, keeps owner, chain stops
await moveFixture('dampen-absorbs-keeps-owner', 2, 3, 'clash', 'stable',
  `(() => { const E = ${PICK_INTERIOR};
     const cm = state.adj[E].filter(k => !state.cells[k].isVoid).length;
     state.cells[E].owner = 1; state.cells[E].count = cm;      // enemy at critical: bursts during my move's resolve
     const T = state.adj[E][0];
     state.cells[T].owner = 0; state.cells[T].count = 2;
     state.everOwned = [true, true];
     state.moveMode = 'dampen'; return { enemy: E, target: T }; })()`,
  (pre) => { onClick(pre.target); return { kind: 'dampen', cell: pre.target, player: 0 }; });

// -- siphon to zero clears owner
await moveFixture('siphon-to-zero-clears-owner', 2, 3, 'clash', 'normal',
  `(() => { const c = ${PICK_INTERIOR};
     state.cells[c].owner = 1; state.cells[c].count = 1;
     const o = state.adj[c][0]; state.cells[o].owner = 0; state.cells[o].count = 1;
     state.everOwned = [true, true];
     state.moveMode = 'siphon'; return { target: c }; })()`,
  (pre) => { onClick(pre.target); return { kind: 'siphon', cell: pre.target, player: 0 }; });

// -- wall blocks the burst front, then expires (owner/count cleared) after a full round
await moveFixture('bulwark-blocks-then-expires', 2, 3, 'clash', 'stable',
  `(() => { const C = ${PICK_INTERIOR};
     const nb = state.adj[C];
     const cm = nb.filter(k => !state.cells[k].isVoid).length;
     state.cells[C].owner = 0; state.cells[C].count = cm;      // my cell bursts during the bulwark move's resolve
     const W = nb.find(k => !state.cells[k].isVoid && state.cells[k].count === 0);
     let far = -1; for (let i = state.cells.length - 1; i >= 0; i--) { if (!state.cells[i].isVoid && !nb.includes(i) && i !== C) { far = i; break; } }
     state.cells[far].owner = 1; state.cells[far].count = 1;
     state.everOwned = [true, true];
     state.moveMode = 'bulwark'; return { center: C, wallAt: W, enemy: far }; })()`,
  (pre) => { onClick(pre.wallAt); return { kind: 'bulwark', cell: pre.wallAt, player: 0 }; });

// -- seed on own near-critical cell triggers a capture chain (clash surplus rule)
await moveFixture('seed-clash-surplus-capture', 2, 3, 'clash', 'stable',
  `(() => { const c = ${PICK_INTERIOR};
     const cm = state.adj[c].filter(k => !state.cells[k].isVoid).length;
     state.cells[c].owner = 0; state.cells[c].count = cm - 1;   // one short
     const t = state.adj[c][0];
     state.cells[t].owner = 1; state.cells[t].count = 3;        // defender bigger than one arriving orb: chip only
     const t2 = state.adj[c][1];
     state.cells[t2].owner = 1; state.cells[t2].count = 1;      // annihilates with one arriving orb
     state.everOwned = [true, true];
     state.moveMode = 'seed'; return { target: c, big: t, small: t2 }; })()`,
  (pre) => { onClick(pre.target); return { kind: 'seed', cell: pre.target, player: 0 }; });

// -- instant mode: single orb hijacks a big stack
await moveFixture('seed-instant-hijack', 2, 3, 'instant', 'stable',
  `(() => { const c = ${PICK_INTERIOR};
     const cm = state.adj[c].filter(k => !state.cells[k].isVoid).length;
     state.cells[c].owner = 0; state.cells[c].count = cm - 1;
     const t = state.adj[c][0];
     state.cells[t].owner = 1; state.cells[t].count = 5;        // instant: one orb takes it anyway
     state.everOwned = [true, true];
     state.moveMode = 'seed'; return { target: c, stack: t }; })()`,
  (pre) => { onClick(pre.target); return { kind: 'seed', cell: pre.target, player: 0 }; });

// -- genuine elimination still ends the game (established then wiped)
await moveFixture('genuine-elimination-ends-game', 2, 2, 'clash', 'stable',
  `(() => { const c = ${PICK_INTERIOR};
     const cm = state.adj[c].filter(k => !state.cells[k].isVoid).length;
     state.cells[c].owner = 0; state.cells[c].count = cm - 1;
     const t = state.adj[c][0];
     state.cells[t].owner = 1; state.cells[t].count = 1;        // enemy's ONLY cell, adjacent: chain will wipe it
     state.everOwned = [true, true]; state.hasMoved = [true, true];
     state.moveMode = 'seed'; return { target: c, victim: t }; })()`,
  (pre) => { onClick(pre.target); return { kind: 'seed', cell: pre.target, player: 0 }; });

// -- 3-player advanceTurn skip: eliminated middle player is skipped
await moveFixture('advanceturn-skips-eliminated', 3, 3, 'clash', 'stable',
  `(() => { const c = ${PICK_INTERIOR};
     state.cells[c].owner = 0; state.cells[c].count = 1;
     const far = state.cells.length - 2;
     state.cells[far].owner = 2; state.cells[far].count = 1;
     state.everOwned = [true, true, true];                       // player 1 established...
     state.hasMoved = [true, true, true];
     state.alive = [true, false, true];                          // ...then wiped -> dead, must be skipped
     state.moveMode = 'seed'; return { target: c }; })()`,
  (pre) => { onClick(pre.target); return { kind: 'seed', cell: pre.target, player: 0 }; });

// -- frozen countdown ticks via advanceTurn on the placing move itself
await moveFixture('frozen-ticks-on-own-advance', 2, 3, 'clash', 'normal',
  `(() => { const c = ${PICK_INTERIOR};
     state.cells[c].owner = 0; state.cells[c].count = 2;
     const e = state.cells.length - 2;
     state.cells[e].owner = 1; state.cells[e].count = 1;
     state.everOwned = [true, true];
     state.moveMode = 'dampen'; return { target: c }; })()`,
  (pre) => { onClick(pre.target); return { kind: 'dampen', cell: pre.target, player: 0 }; });

/* ----- 2b) AI self-play parity games ----- */
const aiGames = [];
{
  const CONFIGS = [
    { players: 2, radius: 2, capture: 'clash', decay: 'normal' },
    { players: 2, radius: 3, capture: 'clash', decay: 'normal' },
    { players: 2, radius: 3, capture: 'instant', decay: 'normal' },
    { players: 2, radius: 4, capture: 'clash', decay: 'stable' },
    { players: 3, radius: 3, capture: 'clash', decay: 'normal' },
    { players: 3, radius: 3, capture: 'instant', decay: 'brittle' },
    { players: 4, radius: 4, capture: 'clash', decay: 'normal' },
    { players: 4, radius: 3, capture: 'instant', decay: 'normal' },
    { players: 2, radius: 2, capture: 'instant', decay: 'brittle' },
    { players: 3, radius: 4, capture: 'clash', decay: 'brittle' },
  ];
  let seed = 42;
  for (const cfg of CONFIGS) {
    for (let g = 0; g < 2; g++) {
      const s = seed++;
      await freshGame(cfg.players, cfg.radius, cfg.capture, cfg.decay);
      const rec = await page.evaluate(async (s) => {
        Math.random = window.__mulberry32(s);   // seeded stream consumed ONLY by aiChoose scoring noise
        const movesPlayed = [];
        for (let n = 0; n < 400 && !state.gameOver; n++) {
          const i = aiChoose();
          if (i == null) { advanceTurn(); renderAll(); continue; }
          movesPlayed.push([state.current, i]);
          doMove(i);
          const ok = await window.__idle();
          if (!ok) return { error: 'stuck', movesPlayed };
        }
        const snap = window.__snap();
        return { movesPlayed, final: snap };
      }, s);
      if (rec.error) throw new Error(`AI game seed ${s} ${rec.error}`);
      aiGames.push({ name: `ai-${cfg.players}p-r${cfg.radius}-${cfg.capture}-${cfg.decay}-s${s}`, ...cfg, seed: s, moves: rec.movesPlayed, final: rec.final });
    }
  }
}

await browser.close();
if (pageErrors.length) throw new Error('page errors during generation: ' + pageErrors.join(' | '));

/* ---------------- write output ---------------- */
function writeJson(name, data) {
  const body = JSON.stringify(data);
  writeFileSync(join(OUT, name), body);
  return { file: name, count: Array.isArray(data) ? data.length : 1, sha256: createHash('sha256').update(body).digest('hex') };
}
const manifest = [
  writeJson('resolution.json', resolution),
  writeJson('resolution-deep.json', resolutionDeep),
  writeJson('moves.json', moves),
  writeJson('ai-games.json', aiGames),
];
writeFileSync(join(OUT, 'manifest.json'), JSON.stringify(manifest, null, 1));
console.log(JSON.stringify(manifest, null, 1));
