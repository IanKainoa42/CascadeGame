# WARLORD — a hex war-game

*Working title.* An Art-of-War skirmish on a hexagonal field. Maneuver your warband, break the enemy line, and **capture their Warlord**. Every kill sends a **shockwave** through the battlefield — so position is never safe for long.

This is our own movement system (not Gliński's), tuned light: easy to teach, ~15–20 minutes, decisive.

---

## 1. The field

- A hexagon of hexes, **4 cells per side = 37 hexes**, in 3 colors (no two neighbors share a color).
- Two armies face each other across the board. One board axis is **"forward"** — the direction each side advances toward the other's back edge.
- Each hex has two kinds of neighbor:
  - **6 edge directions** (E) — the hexes sharing a side. This is "straight."
  - **6 corner directions** (C) — the hexes reached through a vertex, between two edges. This is "diagonal." A corner line stays on one color.

Everything below is built from those two primitives: **march** (move along edge lines) and **flank** (move along corner lines).

---

## 2. The warband (per side, ~10 pieces)

| Piece | # | Role | How it moves |
|---|---|---|---|
| **Warlord** | 1 | the target | 1 step, any edge **or** corner (up to 12 hexes) |
| **Vanguard** | 1 | command striker | slide up to **3** hexes, march **or** flank |
| **Chariot** | 2 | the lanes | slide **any distance**, march only (straight) |
| **Lancer** | 2 | cavalry | **leap** 2 along an edge line (jumps the middle hex), **or** 1 flank step |
| **Warden** | 1 | the anchor | 1 march step; **immune to shockwave** and shields neighbors |
| **Soldier** | 3 | the levy | 1 march **forward**; captures 1 **forward-flank**; promotes |

All pieces capture by moving onto an enemy-occupied hex (except the Soldier, which captures only on its flank diagonals — see below). A piece's path is blocked by the first piece it meets (the Lancer is the exception — it *leaps*).

---

## 3. Piece details

**Warlord.** Moves one hex in any of the 12 directions. It has no special protection — there is **no "check."** If your Warlord is captured, you lose. Guard him yourself.

**Vanguard.** Your strongest piece, but deliberately *ranged*, not unlimited: it slides 1–3 hexes along any edge or corner line, stopping at (and capturing) the first enemy. The 3-hex cap keeps a small board tactical instead of letting one piece rake the whole field.

**Chariot.** Slides any distance along a straight edge line — the long-range threat down open lanes. Two per side.

**Lancer (cavalry).** Charges: it **leaps two hexes** along an edge line, jumping over whatever sits in the middle hex (friend or foe), landing on (and capturing on) the far hex. Alternatively it makes a single **flank** step to reposition. This is the piece that punches through a formed line.

**Warden (the anchor).** Moves only one edge step — slow — but it is the formation's keystone: **a Warden is never pushed by a shockwave, and every friendly piece edge-adjacent to it braces too.** Park it beside your Warlord and your wall stops drifting.

**Soldier.** Advances one hex straight forward into an empty hex (on its **first** move it may go one *or* two). It **captures** only by stepping one hex to either **forward-corner** (the two forward diagonals) — never straight ahead. Reaching the enemy's back edge **promotes** it to a Vanguard.

---

## 4. Shockwave (the signature mechanic)

The instant a piece **captures**, a shockwave bursts from the kill hex:

1. Look at the (up to) **6 edge-adjacent hexes** around the kill hex.
2. Any piece sitting on one of those hexes is **shoved one hex straight outward** — directly away from the kill hex.
3. A shoved piece moves **only if** the hex behind it is **on the board and empty**. Otherwise it **braces** (stays put). Shockwaves never capture and never chain — resolve once, all pushes from the original positions, simultaneously.

**Why it matters:** captures don't just remove a piece, they *reshape the line*. You can blow a hole in the wall around the enemy Warlord, shove a defender off a key hex, or knock your own piece into position. It's the Art-of-War heart of the game — and the Cascade-family DNA (a single action ripples outward and changes everything).

**Warden exception:** Wardens and the friendly pieces beside them ignore the shove.

**Warlord & shockwaves:** the Warlord can be *shoved* like anyone, but a shockwave can never *capture* — so it can only relocate him (into, or out of, danger). Taking the Warlord always requires a real capturing move.

---

## 5. Starting setup (concept)

Symmetric across the forward axis:

- **Back edge:** the **Warlord** dead center, with the **Warden** beside him and the **Vanguard** on his other flank.
- **Second arc:** the two **Chariots** on the outer files, the two **Lancers** inboard of them.
- **Third arc (the front):** the **3 Soldiers** spread across the center, shielding the advance.

(Exact hex coordinates get pinned when we build — the concept is: leader + anchor protected in the rear, hitters on the wings, infantry forward.)

---

## 6. Winning, and a few edges

- **Win:** capture the enemy **Warlord**. That's it — no checkmate, no stalemate scoring.
- **No legal move:** if a player somehow has no legal move, they lose (keeps it decisive; rare on an open skirmish board).
- **Promotion:** a Soldier reaching the far edge becomes a Vanguard.
- **Pushed off the board:** a piece that would be shoved off-board instead **braces** (it is not removed). *(Brutal variant for later: pushed-off = destroyed — turns the edges into a hazard.)*

---

## 7. Open questions / playtest levers

These are the dials we'll turn once it's playable:

- **Vanguard range** — 3 hexes vs. unlimited (board feel: tactical vs. sweeping).
- **Density** — 3 Soldiers vs. 4–5 (open maneuver vs. grinding lines).
- **Warden shield** — just itself, or itself + neighbors (how sticky should formations be).
- **Push-off-board** — brace (current) vs. destroy (the brutal edge variant).
- **Board size** — side-4 (37 hexes, fast) vs. side-5 (61, roomier).
- **Lancer** — keep the 2-leap, or give it the full bent-knight jump for more reach.

---

*Next step: I build a playable hot-seat prototype of this (board + pieces + legal-move highlighting + shockwave animation), we feel it, then turn the dials above.*
