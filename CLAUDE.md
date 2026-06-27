# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A collection of self-contained browser games plus a Capacitor wrapper that ships one of them (Cascade) as a universal iOS app. There is **no build step, framework, bundler, package manager, or test suite for the games themselves** — every game is a single `.html` file with inline `<style>` and `<script>` and zero dependencies. Edit the file, refresh the browser.

## Running and "building"

- **Play / develop any game:** open the `.html` file directly in a browser (e.g. `open prototypes/cascade-hex.html`). No server needed.
- **iOS app** (`app/`, Capacitor 8): the game is `app/www/index.html`. The native build, signing, and App Store submission require a Mac with Xcode 26+ and only happen there — full path in `app/README.md`. Helper scripts (run inside `app/`):
  - `npm install` then `npx cap add ios` — one-time native project generation
  - `npm run ios:assets` — regenerate icon/splash from `app/assets/logo.png`
  - `npm run ios:sync` (`npx cap sync ios`) — copy `www/` into the native project after any game edit
  - `npm run ios:open` — open in Xcode
- No lint, no tests, no CI. Verification is manual play-testing in the browser.

## Two layers: the shared engine and the games

There are **two distinct game families** here that happen to share a hex-grid substrate.

### 1. The Cascade chain-reaction engine

`prototypes/cascade.html` (square grid, original), `prototypes/cascade-hex.html` (hex + "clash" capture), `app/www/index.html` (the shipped app, derived from cascade-hex), and `prototypes/cascade-squad.html` all share the same core pure-function engine, copy-pasted into each file:

- `genCoords(N)` → axial hex coords within radius N; `buildAdj(coords)` → adjacency by the 6 `DIRS`
- `critMass(cells,adj,i)` → a cell's burst threshold = its count of non-void neighbors
- `findExploding` / `applyWave` / `resolvePure` → the cascade fixed-point: repeatedly find over-threshold cells, send one orb to each neighbor (capturing it), loop until no cell is over threshold or one owner remains. Bursts crack cells; enough cracks collapse a cell to a void that reshapes the board.

This engine is **duplicated, not imported** — there is no shared module. A fix to the cascade resolution logic must be applied to each file that contains it. `app/www/index.html` is effectively `cascade-hex.html` minus the dev/tuning controls; keep them in sync when changing shared mechanics.

### 2. Standalone tactical games (separate codebases)

These do **not** use the cascade engine and share nothing but the hex/DIRS helpers:

- `prototypes/splat-commander.html` — SPLAT: turn-based squad paintball tactics (unit classes, fog of war, cover, hit-probability, overwatch). Canvas-rendered.
- `prototypes/warlord.html` — WARLORD hex war-game; capture the enemy Warlord, kills emit a shockwave. **Design spec is `design/WARLORD.md`** — read it before changing rules; the doc is the source of truth and lists open playtest levers.
- `prototypes/cascade-artillery.html`, `prototypes/cascade-squad.html` — physics/aiming experiments (canvas, `requestAnimationFrame`, puck velocity/deflection).

## Rendering: DOM vs canvas

Two rendering styles, chosen per game:

- **DOM-cell** (`cascade-hex.html`, `app/www/index.html`): `buildBoard()` creates one element per cell and binds `onClick`; `renderAll()` updates them. Turn-based, no animation loop.
- **Canvas + game loop** (`cascade-squad.html`, `splat-commander.html`, `warlord.html`, `cascade-artillery.html`): fixed-size `<canvas>` scaled by CSS, a `requestAnimationFrame` loop, `nearestHex(x,y)` for pointer→cell hit-testing, `touch-action:none` for touch dragging.

When editing the iOS app specifically, preserve the touch / safe-area tuning in `app/www/index.html` (notch / home-indicator insets) — that is the main thing distinguishing it from the bare prototype.

## Conventions

- Tuning constants live in ALL-CAPS objects at the top of each `<script>` (e.g. `COLORS`, `RADIUS`, `SPEED`, `WEAP`, `AIMCLOCK`). Gameplay tuning = edit these, not the logic below.
- Code style in these files is intentionally dense (multiple statements per line, terse names). Match the surrounding style rather than reformatting.
- Commit messages follow `<Game> v<X.Y>: <what changed>` (e.g. "Squad v1.8: spent pucks become temporary bumpers …"). Each prototype versions independently.
