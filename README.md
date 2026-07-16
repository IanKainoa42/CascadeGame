# Cascade

The native SwiftUI port of Cascade Hex lives in [`native/CascadeHex`](native/CascadeHex). The browser prototype remains in [`prototypes/cascade-hex.html`](prototypes/cascade-hex.html) as the original rules reference.

An abstract chain-reaction strategy game. Drop an orb, trigger a cascade across the board, be the last color standing. Built on two design pillars: **tactical chain reactions** and a **dynamic, collapsing board**.

## Repository layout

- `prototypes/` — standalone HTML, open in any browser
  - `cascade.html` — original square-grid chain reaction
  - `cascade-hex.html` — hex board + the "clash" capture rule (overpower a cell to take it)
- `native/CascadeHex/` — native SwiftUI **iPhone + iPad** app and Xcode project
- `app/` — existing Capacitor wrapper for Hex Squad
  - `app/www/index.html` — the game, tuned for touch / safe areas / any screen
  - `app/README.md` — full build + App Store submission guide (requires a Mac with Xcode 26+)

## Play right now

Open `prototypes/cascade-hex.html` in a browser. Two players default to you vs. a simple AI; flip seats to Human for hotseat.

## How it plays

A cell bursts when its orbs reach its number of open neighbors, sending one orb to each and capturing them — which can chain across the whole board. Every burst cracks a cell; enough cracks collapse it into a void that reshapes the board.

## Build the iOS app

See `native/CascadeHex/README.md` for the native Cascade Hex app. The existing Hex Squad Capacitor wrapper remains documented in `app/README.md`.

## More prototypes (beyond Cascade)

This repo also collects other game experiments:

- `prototypes/splat-commander.html` — **SPLAT: Arena Commander** — turn-based squad paintball tactics. Unit classes (Trooper / Scout / Marksman / Anchor), randomized bunkers, squad cohesion (formation vs. lone-wolf), fog of war with shared vision, directional cover, hit-probability, and overwatch reaction fire. Solo vs. AI; 1v1 up to 4-way free-for-all. Right-click to ping intel.
- `prototypes/warlord.html` — **WARLORD** — a hexagonal war-game: capture the enemy Warlord, with a shockwave that ripples out from every kill. Full rules in `design/WARLORD.md`.
