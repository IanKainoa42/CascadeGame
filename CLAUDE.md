# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A collection of self-contained browser games plus a Capacitor wrapper that ships **Hex Squad** (`com.ianrichardson.hexsquad`) as a universal iOS app.

> **Hexadot is not in this repo.** The native SwiftUI game lives at
> [IanKainoa42/Hexadot](https://github.com/IanKainoa42/Hexadot) (`~/Projects/Hexadot`), split
> out on 2026-07-20. It shares no code with anything here — its engine is a Swift port of
> `prototypes/cascade-hex.html`, not a wrapper around it. If the user says "Hexadot," work in
> that repo, not this one. There is **no build step, framework, bundler, package manager, or test suite for the games themselves** — every game is a single `.html` file with inline `<style>` and `<script>` and zero dependencies (the one exception: `cascade-squad.html` loads `peerjs` from a CDN `<script>` tag for its online multiplayer; the app bundles it locally as `app/www/peerjs.min.js`). Edit the file, refresh the browser.

`index.html` at the repo root is a static landing page linking out to the playable prototypes — update it when adding or renaming a game that should be publicly reachable.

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

`prototypes/cascade.html` (square grid, original), `prototypes/cascade-hex.html` (hex + "clash" capture), `prototypes/cascade-squad.html`, and `app/www/index.html` (the iOS app = cascade-squad + iOS meta/safe-area/touch tuning + local PeerJS) all share the same core pure-function engine, copy-pasted into each file:

- `genCoords(N)` → axial hex coords within radius N; `buildAdj(coords)` → adjacency by the 6 `DIRS`
- `critMass(cells,adj,i)` → a cell's burst threshold = its count of non-void neighbors
- `findExploding` / `applyWave` / `resolvePure` → the cascade fixed-point: repeatedly find over-threshold cells, send one orb to each neighbor (capturing it), loop until no cell is over threshold or one owner remains. Bursts crack cells; enough cracks collapse a cell to a void that reshapes the board.

This engine is **duplicated, not imported** — there is no shared module. A fix to the cascade resolution logic must be applied to each file that contains it. `app/www/index.html` shares `prototypes/cascade-squad.html`'s `<script>` (game engine + gameplay code) but has its **own redesigned shell**: a two-screen fullscreen app layout (`#deploy` menu / `#game` battle, switched via `body.in-game` + `setMode()` in the "app shell" block at the end of the script), Chakra Petch fonts from `www/fonts/`, chamfered-plate CSS, local `peerjs.min.js`. **Do NOT copy the prototype file over the app.** To port a Squad mechanics change: apply the same `<script>` edit to both files (the game code is line-for-line identical; only the shell block at the end and the `<style>`/markup differ), then `npm run ios:sync`. The retired cascade-hex tap-puzzle (`cascade-hex.html`) is browser-only prior art now, not a product.

`cascade-squad.html` builds a full squad-tactics game on top of the shared engine and is by far the largest/most active file (~100KB). Beyond the cascade board, it layers on: unit combat (weapon table `WEAP` — sniper/shotgun/burst pucks fired by pull-back aiming, physics-simulated like `cascade-artillery.html`; `shield` units can't fire but block shots and can pivot/push), a per-turn action-point economy with optional drag-a-path movement (`MOVERANGE`), CTF win condition (grab the center `flag`, carry it to your team's `homes` hex), configurable kill rules (`surround` vs `burst` vs `both`), two turn-resolution modes (`Sequential` — one player acts at a time; `Simultaneous`/"WeGo" — every seat plans in secret, then all moves+shots resolve together, see the `sim*` functions), and online multiplayer (PeerJS, host/join by room code, turn-authoritative full-state sync — see the `mp` object and `mpSync()`). Read the in-file "How to play" `<details>` block for current rules text before changing mechanics; it's kept in sync with behavior.

### 2. Standalone tactical games (separate codebases)

These do **not** use the cascade engine and share nothing but the hex/DIRS helpers:

- `prototypes/splat-commander.html` — SPLAT: turn-based squad paintball tactics (unit classes, fog of war, cover, hit-probability, **overwatch reaction-fire**). Canvas-rendered. This is the closest existing prior art for any facing/line-of-sight/reaction-fire mechanic — check its overwatch implementation before building a new one from scratch elsewhere.
- `prototypes/warlord.html` — WARLORD hex war-game; capture the enemy Warlord, kills emit a shockwave. **Design spec is `design/WARLORD.md`** — read it before changing rules; the doc is the source of truth and lists open playtest levers.
- `prototypes/cascade-artillery.html` — physics/aiming experiment (canvas, `requestAnimationFrame`, puck velocity/deflection) that `cascade-squad.html`'s weapon-fire physics was built on.

## Rendering: DOM vs canvas

Two rendering styles, chosen per game:

- **DOM-cell** (`cascade-hex.html`): `buildBoard()` creates one element per cell and binds `onClick`; `renderAll()` updates them. Turn-based, no animation loop.
- **Canvas + game loop** (`cascade-squad.html`, `app/www/index.html`, `splat-commander.html`, `warlord.html`, `cascade-artillery.html`): fixed-size `<canvas>` scaled by CSS, a `requestAnimationFrame` loop, `nearestHex(x,y)` for pointer→cell hit-testing, `touch-action:none` for touch dragging.

When editing the iOS app specifically, preserve the touch / safe-area tuning in `app/www/index.html` (notch / home-indicator insets) — that is the main thing distinguishing it from the bare prototype.

## Conventions

- Tuning constants live in ALL-CAPS objects at the top of each `<script>` (e.g. `COLORS`, `RADIUS`, `SPEED`, `WEAP`, `AIMCLOCK`). Gameplay tuning = edit these, not the logic below.
- Code style in these files is intentionally dense (multiple statements per line, terse names). Match the surrounding style rather than reformatting.
- Commit messages follow `<Game> v<X.Y>: <what changed>` (e.g. "Squad v1.8: spent pucks become temporary bumpers …"). Each prototype versions independently.
