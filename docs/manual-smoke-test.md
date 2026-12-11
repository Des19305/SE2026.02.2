# MVP Manual Smoke-Test Checklist — Issue 16 (#37)

## 1. Purpose and scope

A manual, end-to-end smoke test of the main MVP gameplay flows on the integrated build of `main`. It **complements** the automated suite (`godot --headless --path . -s res://tests/run_tests.gd`, see `docs/workflow.md`) and does not repeat it: automated tests already cover unit-level rules, so this checklist only covers what a person sees and does in the running game.

Out of scope (per the issue): changing the test framework, changing gameplay code, benchmarking, load testing, and **fixing** bugs found here. Bugs are logged in section 10 and fixed elsewhere.

Related documents: `docs/acceptance-criteria.md` (AC-* IDs referenced below), `docs/mvp-scope.md`, `docs/architecture.md`.

## 2. Test environment (fill in before running)

| Item | Value |
|---|---|
| Tester | |
| Date | |
| Godot version | 4.7.2 (check `Help > About`) |
| OS | |
| Git commit of `main` | |
| Automated suite result on this commit | `___ tests, ___ passed, ___ failed` |
| Seeds used | 42 (default), 1, 3, 7 (see 3.2) |

## 3. How to run

### 3.1 Start the game
1. Open `procedural-dungeon/` in Godot and press **F5** (main scene `res://main.tscn`).
2. The game starts a room-by-room run immediately. The default seed is **42**.

### 3.2 Choosing a seed
The default seed is always 42, so every F5 gives the same dungeon. Use another seed by passing `--seed=N` (or `--seed=random`):
- Editor: **Debug > Customize Run Instances… > Main Run Args**, e.g. `--seed=7`.
- Fallback: change `DEFAULT_STARTUP_SEED` at the top of `main.gd` (do not commit this).

Enemy mix per seed, counted from a headless run (use these to find a specific enemy type; re-check if the generator changes):

| Seed | Enemies spawned |
|---|---|
| 42 | 5 Crawler, 1 Poison Slime, 1 Rusher, 1 Spitter, **no Exploder** |
| 1 | 4 Poison Slime, 1 Crawler, 2 Spitter, 1 Exploder |
| 2 | 2 Rusher, 1 Poison Slime, 1 Spitter, no Exploder |
| 3 | 1 Rusher, 1 Crawler, 1 Spitter, 1 Exploder |
| 7 | 1 Rusher, 3 Spitter, 3 Crawler, 2 Exploder |

### 3.3 Controls (read from the code)
| Key | Action |
|---|---|
| W A S D / arrow keys | Move (8 directions) |
| J | Attack (fires a projectile along the facing/auto-target direction) |
| E | Open / close Inventory (pauses the game) |
| 1 – 4 | Select hotbar slot |
| Hold Tab | Zoom out over the whole floor (room-grid runs) |
| T | **Debug:** spawn/remove a test target in front of the player |

### 3.4 What is on screen
HUD labels: `HP`, `Speed`, `Seed`, `Inventory`, `Equipment`, `Attack` status, and a run status line (`Victory: <reason>` / `Defeat: <reason>`). Run records are written to `user://runs/` (`last_run.json` and one JSON file per run). In the editor use **Project > Open User Data Folder** to find them.

## 4. Result codes
- **Passed** — actual result matches the expected result.
- **Failed** — it does not; log a bug in section 10 and link its ID.
- **Blocked** — the case cannot be executed (missing feature, no way to reach it, earlier failure). Say why.

## 5. Known limitations to check first
Found by reading the code on `main`. Confirm each in play; they decide which cases below can be run at all.

| ID | Observation | Effect on this checklist |
|---|---|---|
| L-1 | No production code registers item definitions (`Main.register_item_definition` is only called from tests) and nothing adds items to the inventory or drops loot. Treasure rooms only have different decor. | Inventory/equipment/hotbar cases beyond open/close/empty state are expected to be **Blocked**. |
| L-2 | `Main.replay_last_run()` exists, but no key, button or UI calls it. | Replay in the same session cannot be triggered by a player; see SMK-RUN-05. |
| L-3 | Win/lose is shown only as the HUD status line; there is no result screen or restart prompt. | SMK-RUN-02/03 check the HUD line and the saved record only. |
| L-4 | Two automated tests fail on `main` before any manual testing: `test_run_manager.gd::test_expired_records_are_pruned_and_fresh_ones_kept` and `::test_failed_last_run_write_leaves_no_run_record`. | Do not report these as new regressions. |

## 6. Checklist

Steps assume a fresh F5 start unless stated. "Expected" is what a tester can observe.

### 6.1 Run setup and dungeon generation (AC-GEN-01/03/04, AC-SEED-01)

| ID | Steps | Expected | Result | Notes |
|---|---|---|---|---|
| SMK-GEN-01 | Press F5. | Game opens without errors in the Godot Output panel; a dungeon is drawn and the player is visible in the start room. | | |
| SMK-GEN-02 | Read the HUD seed line. | `Seed: 42` (or the seed passed with `--seed=`). | | |
| SMK-GEN-03 | Stop the game, press F5 again with the same seed. Compare room layout, door positions and enemy positions with the first run (use Tab to see the whole floor). | Identical dungeon and identical enemy placement. | | |
| SMK-GEN-04 | Run with `--seed=7`, then `--seed=3`. | Both start and render a valid dungeon; layouts differ from seed 42. | | |
| SMK-GEN-05 | Hold Tab, then release. | Camera zooms out over the whole floor while held and returns to the current room on release. | | |
| SMK-GEN-06 | Open `user://runs/last_run.json` after starting. | Contains the seed and generation config of the current run, and the run is marked in progress. | | |

### 6.2 Player movement, HP and combat (AC-GAME-01/02)

| ID | Steps | Expected | Result | Notes |
|---|---|---|---|---|
| SMK-PLY-01 | Move with WASD, then with the arrow keys. | The player moves one cell per step in the pressed direction. | | |
| SMK-PLY-02 | Press two directions together (e.g. W+D). | The player moves diagonally. | | |
| SMK-PLY-03 | Walk into a wall and into the edge of a room. | The player stops; it never enters wall cells. | | |
| SMK-PLY-04 | Press J with no enemy nearby. | A projectile flies in the facing direction, stops at a wall, and disappears after its range. HUD shows `Attack: Swing`. | | |
| SMK-PLY-05 | Hold J. | Shots are limited by the attack cooldown (about 0.35 s), not one per frame. | | |
| SMK-PLY-06 | Press J near an enemy. | The projectile aims at the nearest enemy (auto-target), hits it, and the HUD shows `Attack: Hit (-N HP)`. | | |
| SMK-PLY-07 | Let an enemy hit the player. | `HP` drops by the enemy's damage; a brief invulnerability window (about 0.5 s) prevents repeated hits in that window. | | |
| SMK-PLY-08 | Compare the `Speed` label with how fast the player moves. | Label is `Speed: 100%` at base speed and changes when slowed (e.g. in a poison pool). | | |

### 6.3 Rooms and doors

| ID | Steps | Expected | Result | Notes |
|---|---|---|---|---|
| SMK-ROOM-01 | Stay in the start room for a while. | No enemy attacks you; doors stay open. | | |
| SMK-ROOM-02 | Walk into a combat room that contains enemies. | Its other doors lock behind you (cells blocked for movement and projectiles) and enemies become active. | | |
| SMK-ROOM-03 | Kill every enemy in that room. | Doors unlock and you can leave. | | |
| SMK-ROOM-04 | Walk into a locked door cell, shoot at one. | Player cannot pass; the projectile is stopped. | | |
| SMK-ROOM-05 | Enter the treasure room (if the seed has one). | Room is peaceful: no lock, no enemies. | | |

### 6.4 Enemies (AC-GAME-03) and balance
Run each case in a seed that contains the enemy (section 3.2). Record observations for the balance table in section 7 while doing this.

| ID | Enemy | Steps | Expected | Result | Notes |
|---|---|---|---|---|---|
| SMK-ENM-01 | Crawler | Enter its detection range (5 cells), let it reach you. | Chases you cell by cell and attacks the cell in front of it every ~1 s for 10 damage. | | |
| SMK-ENM-02 | Spitter | Enter its room and stay within 2 cells in a straight line with line of sight. | Keeps shooting from range, 1 damage about every 2 s. Does not shoot through walls or locked doors. Note whether the shot is visible and dodgeable (depends on the build). | | |
| SMK-ENM-03 | Rusher | Stand in the same row or column as it, at a distance. | It telegraphs for ~0.6 s, then charges in a straight line; hitting you deals 2 damage; after the charge (hit, wall or door) it is stunned ~1 s and then resets. | | |
| SMK-ENM-04 | Poison Slime | Kill it, then step into the pool it leaves. | A pool appears where it died, only on walkable cells; it damages (about 5/s) and slows you while you stand in it, and disappears after ~5 s. | | |
| SMK-ENM-05 | Exploder | Let it come adjacent to you. | It enters a ~1.5 s warning, then explodes: damage if you are within the 3×3 area around it; it disappears. Moving out of the area avoids the damage. | | |
| SMK-ENM-06 | All | Kill each type with J. | Enemy disappears on death; HP shown above each enemy matches the damage you deal. Types are visually distinguishable (or note that they are not). | | |
| SMK-ENM-07 | All | Retreat out of range after being noticed. | Aggro persists (sticky) per the enemy's rules; no crash, enemies do not walk through walls or locked doors. | | |

### 6.5 Boss (AC-GAME-04)

| ID | Steps | Expected | Result | Notes |
|---|---|---|---|---|
| SMK-BOSS-01 | Clear rooms and reach the boss room. | A boss is present and dormant until you reach its room; its HP is much higher than regular enemies. | | |
| SMK-BOSS-02 | Fight the boss. | Auto-target locks the boss; hits reduce its HP; the boss attacks the player for its damage. | | |
| SMK-BOSS-03 | Defeat the boss. | The boss disappears; all rooms unlock; the HUD shows a Victory status (see SMK-RUN-02). | | |

### 6.6 Inventory, equipment, hotbar, consumables
See limitation L-1: expect most of these to be Blocked on `main`. Run them anyway so that the Blocked reason is recorded from observation, not assumption.

| ID | Steps | Expected | Result | Notes |
|---|---|---|---|---|
| SMK-INV-01 | Press E. Press E again. | Inventory opens, the game pauses; E closes it and the game resumes. Holding E does not toggle repeatedly. | | |
| SMK-INV-02 | With the inventory open, read the HUD `Inventory` label. | Shows `Inventory: 0 / N` for an empty inventory. | | |
| SMK-INV-03 | Look for any way to obtain an item (enemy drops, treasure room, pickups). | Items can be obtained. If none: **Blocked** — note that no source of items exists. | | |
| SMK-INV-04 | If you have an item: store, select, move and use it. | State updates per the agreed rules; stack and capacity limits hold. | | |
| SMK-INV-05 | If you have equipment: equip and unequip, also during a fight. | `Equipment` label updates; equipment changes are locked while in combat. | | |
| SMK-INV-06 | Press 1, 2, 3, 4. | The hotbar selection moves between the four slots. | | |
| SMK-INV-07 | If you have a consumable: assign it to a hotbar slot and use it. | Its effect applies and the stack count drops. | | |

### 6.7 Run lifecycle (AC-RUN-01, AC-SEED-02)

| ID | Steps | Expected | Result | Notes |
|---|---|---|---|---|
| SMK-RUN-01 | Start a run and look at `user://runs/last_run.json`. | Record exists with the seed and config; marked in progress. | | |
| SMK-RUN-02 | **Win only after the boss.** Reach the boss room and enter it without killing the boss, and clear the other rooms. Then defeat the boss. | No Victory is shown until the boss is dead. After the boss dies the HUD shows `Victory: boss defeated` and the record is saved as won. | | |
| SMK-RUN-03 | **Defeat.** Let enemies reduce HP to 0. | HUD shows `Defeat: player died`; the record is saved as lost; no Victory appears afterwards. | | |
| SMK-RUN-04 | After a win or defeat, try to keep playing. | State is unambiguous: no second result is recorded, and the HUD keeps a single outcome. | | |
| SMK-RUN-05 | **Same-session replay.** Try to restart the same seed without closing the game (look for a button or key). | If a replay trigger exists, the same dungeon is regenerated. If none exists (limitation L-2): **Blocked**, and restart with F5 + same seed (SMK-GEN-03) is the only available substitute. | | |
| SMK-RUN-06 | Start a new run after a finished one (F5). | Previous enemies, projectiles and pools do not appear in the new run; HP and position are reset. | | |

## 7. Enemy balance review (AC-GAME-03, "improved balancing")

Current values, taken from the code on `main` (re-check before the session; the build under test may differ). The player has 100 HP and deals 10 damage per shot at a ~0.35 s attack interval. Rooms next to the boss room scale enemy HP and damage by ×1.25.

| Enemy | HP | Damage | Speed / timing | Notes |
|---|---|---|---|---|
| Crawler | 30 | 10 per hit | moves 1 cell / 0.5 s, attacks every 1 s | melee, forward cell only |
| Spitter | 2 | 1 per shot | shoots every 2 s, range 2 (5×5 square) | needs line of sight |
| Rusher | 4 | 2 | 0.6 s telegraph, charge, 1 s stun | only when aligned with the player |
| Poison Slime | 20 | pool 5/s for 5 s | moves 1 cell / 0.5 s | pool slows the player |
| Exploder | 20 | 5 + 25% of HP already lost | 1.5 s warning, 3×3 blast | disappears after exploding |
| Boss | 100 | 15 | — | detection range 5 |

Fill in while playing (one row per enemy type, several fights each):

| Enemy | Shots to kill | HP lost per solo fight | Dodgeable? | Too easy / fair / too hard | Suggested change |
|---|---|---|---|---|---|
| Crawler | | | | | |
| Spitter | | | | | |
| Rusher | | | | | |
| Poison Slime | | | | | |
| Exploder | | | | | |
| Boss | | | | | |

Suggestions are recommendations only. Changing numbers is a separate task (issue #37 forbids gameplay code changes).

## 8. Results summary (fill in at the end)

| Area | Passed | Failed | Blocked |
|---|---|---|---|
| Generation (GEN) | | | |
| Player (PLY) | | | |
| Rooms (ROOM) | | | |
| Enemies (ENM) | | | |
| Boss (BOSS) | | | |
| Inventory/Equipment/Hotbar (INV) | | | |
| Run lifecycle (RUN) | | | |

Overall verdict and sign-off:

## 9. Not covered here
Unit and property tests of the generator, benchmarks, and CI behaviour. These are covered by the automated suite and by `docs/dungeon-generation.md`.

## 10. Bug log
One entry per bug. Include the seed (AC-SEED-03) so that it can be reproduced.

| Field | Value |
|---|---|
| Bug ID | BUG-1 |
| Related case | e.g. SMK-ENM-03 |
| Seed and config | e.g. seed 7, default room-grid config |
| Build | commit hash |
| Steps to reproduce | |
| Expected | |
| Actual | |
| Evidence | screenshot / log |
| Severity | blocker / major / minor |
| GitHub issue | |

Copy the table for each further bug (BUG-2, BUG-3, …).
