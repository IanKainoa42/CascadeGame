# Cascade Hex — native iOS/iPadOS app

Native Swift port of `prototypes/cascade-hex.html`, targeting the App Store as
**free + one-time IAP unlock** (unlimited games, pass-and-play, online matches).

Two layers:

- **`CascadeEngine/`** — pure-logic SwiftPM package. No UIKit/SwiftUI. The rules
  engine, turn flow, AI, and a deterministic RNG. Tested against **golden
  fixtures generated from the live JS game** (see *Parity testing* below).
- **`CascadeHexApp/`** — SwiftUI app sources (board Canvas, HUD, menu, StoreKit 2,
  Game Center turn-based multiplayer). The Xcode project itself is created once
  on your Mac (steps below); these files drop into it.

> Everything here was written in a Linux container with **no Swift compiler**.
> The fixtures + tests exist precisely so your Mac can machine-check the port.
> Expect the first `swift test` / first build to surface issues; paste compiler
> output and test failures back verbatim — they're designed to be actionable.

---

## Step 1 — verify the engine (5 min, do this first)

Requires Xcode 26+ (or any toolchain with Swift 5.10).

```bash
cd ios/CascadeEngine
swift test
```

- **All green** → the Swift engine is rules-identical to the web game. Continue.
- **Failures** → paste the full output back into the Claude session. Failure
  messages name the fixture, wave, cell and field (e.g.
  `[res-r4-clash-cl3-7] wave 3: cell[22] diverges — count: got 2 want 3`).

Fixtures live in `CascadeEngine/Tests/CascadeEngineTests/Fixtures/` and are
regenerated (in the container) with `node tools/gen-fixtures.mjs` — never edit
them by hand.

## Step 2 — create the Xcode project (one-time, ~15 min)

1. Xcode → **File → New → Project → iOS App**.
   - Product Name: `CascadeHex` · Interface: SwiftUI · Language: Swift
   - Organization Identifier: `com.ianrichardson` → bundle ID `com.ianrichardson.CascadeHex`
     (or set it explicitly to `com.ianrichardson.cascadehex` in Signing & Capabilities).
   - Save it as `ios/CascadeHexXcode/` (already gitignored).
2. Delete the template `ContentView.swift` and `CascadeHexApp.swift` it generated.
3. **Add the engine package:** File → Add Package Dependencies → **Add Local…**
   → select `ios/CascadeEngine`. Add the `CascadeEngine` library to the app target.
4. **Add the app sources:** drag the `ios/CascadeHexApp/` folder into the project
   navigator → "Create groups", add to the CascadeHex target.
   (Reference the files in place rather than copying, so `git pull` updates them.)
5. **App icon:** in `Assets.xcassets` → AppIcon → drop `ios/CascadeHexApp/AppIcon-1024.png`
   into the 1024 slot (Xcode 26 derives all sizes; enable "Single Size" if offered).
6. **Info.plist / target settings:**
   - `UIUserInterfaceStyle` = `Dark` (dark-only UI)
   - `ITSAppUsesNonExemptEncryption` = `NO` (skips export-compliance per upload)
   - Supported destinations: iPhone + iPad. Orientations: all.
7. **Capabilities** (Signing & Capabilities → “+”):
   - **In-App Purchase**
   - **Game Center**
8. Build & run on a simulator. Then on your device.

### What to verify on first run (M3 checklist)

- [ ] Full game vs AI playable start → win/lose, on iPhone and iPad simulators
- [ ] Orb counts render as dot pips; cascades animate wave by wave
- [ ] Momentum moves: Catalyst callout + burst; Dampen frost ring + `❄ BLOCKED`
      when a chain hits it; Siphon `−1`; Bulwark stripes + orbs splatting off it
- [ ] Turn-1 Catalyst is refused with the hint; turn-1 Bulwark does NOT end the game
- [ ] Game over: compact win card + slow-motion looping replay behind it;
      Play again works
- [ ] Haptics on device: placement tick, wave thumps, wall deflect, win
- [ ] Rotation + safe areas sane on a notched device

Report anything off with a screenshot (simulator: File → Save Screen).

## Step 3 — StoreKit locally (M4 checklist, no App Store Connect needed)

1. Xcode → File → New → File → **StoreKit Configuration File** (`CascadeHex.storekit`),
   check "Sync with App Store Connect" **off** for now.
2. Add a **Non-Consumable**: Product ID `com.ianrichardson.cascadehex.unlock`,
   price tier ≈ $4.99.
3. Scheme → Edit Scheme → Run → Options → StoreKit Configuration → select the file.
4. Verify:
   - [ ] 4th game of the day (fresh install) trips the paywall
   - [ ] Purchase in the sheet unlocks: cap gone, human seats selectable
   - [ ] Debug → StoreKit → Manage Transactions → refund → app re-locks after restart
   - [ ] "Restore Purchases" works after delete + reinstall

## Step 4 — Game Center (M5)

Needs the app record in App Store Connect with Game Center enabled, and two
sandbox Apple IDs (Settings → Game Center on two devices/simulators).
Match flow: Online match → matchmaker sheet → invite → alternate turns.
The match envelope is the full move history; both ends re-simulate with the
deterministic engine, so states can never drift.

## Step 5 — TestFlight & submission

Follow the proven playbook in `app/README.md` (Archive → Distribute → App Store
Connect), with this app's specifics:

- Bundle ID `com.ianrichardson.cascadehex` — a NEW app record (never reuse Hex Squad's).
- **Before anything can sell:** App Store Connect → Business → accept the
  **Paid Apps agreement** + banking + tax, and create the IAP product with the
  exact ID above (it must be submitted with the first build that uses it).
- Privacy label: the app collects nothing itself; answer the Game Center
  questions honestly (identifiers used for functionality, not linked/tracked).
- Review notes: mention the free tier is 3 games/day and how the reviewer can
  reach the purchase (menu → Online match, or exhaust the daily games).

---

## Parity testing — how the golden fixtures work

`tools/gen-fixtures.mjs` (run in the container) extracts the live engine from
`prototypes/cascade-hex.html` between its `ENGINE`/`END ENGINE` markers and
drives the real game headlessly to produce:

| file | what it locks down |
|---|---|
| `resolution.json` (180) | pure cascade resolution: pre-board → per-wave exploding sets → final board, chain & collapse counts, across radius 2/3/4 × clash/instant × 3 terrain settings |
| `resolution-deep.json` (36) | same, plus the full board snapshot after every wave |
| `moves.json` (11) | momentum-move & turn-flow edges through the real UI code path — every bug fixed during playtesting is asserted here |
| `ai-games.json` (20) | seeded AI self-play: (seed, move sequence, final state); the Swift AI must reproduce every move, which also locks the RNG stream |

The RNG contract is **mulberry32** on both sides (`SeededRNG.swift` ↔ the JS in
the generator); `RulesTests.testMulberry32MatchesJS` pins bit-identical output.
