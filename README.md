# Cascade

An abstract chain-reaction strategy game. Drop an orb, trigger a cascade across the board, be the last color standing. Built on two design pillars: **tactical chain reactions** and a **dynamic, collapsing board**.

## Repository layout

- `prototypes/` — standalone HTML, open in any browser
  - `cascade.html` — original square-grid chain reaction
  - `cascade-hex.html` — hex board + the "clash" capture rule (overpower a cell to take it)
  - `cascade-cube.html` — true 3D Rubik's-cube board: chain reactions wrap around the edges, and you (or the environment) can twist faces
- `app/` — Capacitor project for the universal **iPhone + iPad** app
  - `app/www/index.html` — the game, tuned for touch / safe areas / any screen
  - `app/README.md` — full build + App Store submission guide (requires a Mac with Xcode 26+)

## Play right now

Open `prototypes/cascade-hex.html` in a browser. Two players default to you vs. a simple AI; flip seats to Human for hotseat.

## How it plays

A cell bursts when its orbs reach its number of open neighbors, sending one orb to each and capturing them — which can chain across the whole board. Every burst cracks a cell; enough cracks collapse it into a void that reshapes the board.

## Build the iOS app

See `app/README.md`.
