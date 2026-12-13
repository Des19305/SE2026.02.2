# Dungeon Generation — Implementation Notes

Owner: Nguyễn Thanh Hùng (Issue #4). Status as of commit `e6bf4d7` on `feature/run-record` (PR #6).

This document explains what the generator does today, how other modules should call it, and what is still open. The agreed contract itself lives in `architecture.md` §5–§7.2; this file only describes the implementation and must not contradict it.

## 1. Files

| File | Purpose |
|---|---|
| `procedural-dungeon/scripts/generation/dungeon_generator.gd` | Generator and validator. Pure data, no nodes or scenes. |
| `procedural-dungeon/scripts/generation/seed_utils.gd` | Creating a new seed, reading a seed typed by a player, seed text for the HUD and for bug reports. |
| `procedural-dungeon/tests/test_dungeon_generator.gd` | Generator and validator tests. |
| `procedural-dungeon/tests/test_seed_utils.gd` | Seed utility tests. |
| `procedural-dungeon/tests/run_tests.gd` | Headless test runner (shared with the Run Management tests). |
| `procedural-dungeon/tests/benchmark_dungeon_generation.gd` | Standalone headless generation benchmark. |
| `procedural-dungeon/tests/test_case.gd` | `check()`, `check_eq()` and `expect_error()` helpers used by the tests. |

The script has no `class_name`. Load it with `preload`:

```gdscript
const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
```

## 2. Public API

### `generate_dungeon(seed: int, config: Dictionary) -> Dictionary`

1. Checks `config` with `check_config()`. If it is invalid, returns `INVALID_CONFIG` without generating anything.
2. Tries up to `config.max_attempts` times (default `DEFAULT_MAX_ATTEMPTS = 10`, including the first attempt). Each attempt runs BSP and, if it produces a candidate layout, calls `validate_dungeon(dungeon, config)`.
3. Returns the first valid layout. If no attempt is valid, returns `GENERATION_FAILED`.

Success result (keys from `architecture.md` §7.2, plus two extra keys):

| Key | Type | Notes |
|---|---|---|
| `ok` | `bool` | `true` |
| `error` | `String` | `""` |
| `seed`, `width`, `height` | `int` | |
| `tiles` | `Array` of `Array` of `int` | `tiles[y][x]`, `0` = wall, `1` = walkable, origin top-left |
| `rooms` | `Array` of `{position: Vector2i, size: Vector2i}` | Stable order (BSP leaf order) |
| `start_cell`, `boss_cell` | `Vector2i` | Centre of the first room / of the room farthest from it (Manhattan distance) |
| `generator_version` | `int` | Extra key, see §4 |
| `attempts` | `int` | Extra key: how many attempts were needed (1 = first try) |

Failure results contain `ok = false`, empty `tiles` and `rooms`, `start_cell = boss_cell = Vector2i.ZERO`, and an `error_message`. The `attempts` field is present only on success.

| `error` | When | `error_message` example |
|---|---|---|
| `INVALID_CONFIG` | `check_config()` rejected the config | `missing config key: height` |
| `GENERATION_FAILED` | Config is valid but no attempt produced a valid dungeon | `No valid dungeon after 10 attempts (attempt 0: only 4 rooms fit, need at least 12 \| ...)` |

Callers must check `ok` before using any layout field. `error` is meant for code (`match`, tests); `error_message` is meant for logs and bug reports and its wording may change.

### `check_config(config: Dictionary) -> String`

Returns `""` when the config is valid, otherwise the first problem found. It never raises on malformed input. Rules (`architecture.md` §5.2):

- `width`, `height`, `min_rooms`, `max_rooms`, `min_room_size`, `max_room_size` exist, are `int` and are `> 0`.
- `min_rooms <= max_rooms` and `min_room_size <= max_room_size`.
- `max_room_size <= min(width, height)`.
- Optional `max_attempts`, if present, is a positive `int`.

A config can pass these rules and still be impossible to generate (for example, many large rooms on a small map). That case is reported as `GENERATION_FAILED`, not `INVALID_CONFIG`.

### `validate_dungeon(dungeon: Dictionary, config: Dictionary = {}) -> Dictionary`

Returns `{"valid": bool, "errors": Array}`, where each error is a readable string. It never raises: wrong types, missing keys or `null` values become errors.

Always checked:

- All result keys are present; `width` and `height` are positive integers.
- `tiles` has `height` rows of `width` integer tiles, each `0` or `1`.
- Each room has `Vector2i` `position` and `size`, a positive size, lies inside the map, contains only walkable tiles and does not overlap another room.
- `start_cell` and `boss_cell` are `Vector2i`, inside the map, walkable and distinct.
- The boss is reachable from the start, and every walkable tile is reachable from the start (4-direction flood fill).

Only checked when `config` is passed: the config itself is valid, the grid size matches it, the room count is within `min_rooms..max_rooms`, and each room side is within `min_room_size..max_room_size`.

The optional `config` parameter is an addition to the §7.2 signature. Existing calls with one argument still work.

## 3. Determinism and retries

- Every random choice comes from a `RandomNumberGenerator` created for the attempt. Nothing uses the global `randi()` / `randf()`.
- Attempt `k` (zero-based) seeds its RNG with `seed + k * 1_000_003`. The first attempt uses the supplied seed directly.
- A failed layout build or validation check advances to the next attempt when one remains. The first validated layout ends generation. Exhausting the attempt limit returns `GENERATION_FAILED`. Config rejection returns `INVALID_CONFIG` before any attempt.
- The same seed, config and `GENERATOR_VERSION` give the same `tiles`, `rooms` (same order), `start_cell` and `boss_cell` in a compatible Godot environment.

**ACCEPTED.** The default budget in `architecture.md` §6.4 is 10 total attempts, including the attempt at `k = 0`, with up to 9 retries using the seed formula above.

### Creating and reading seeds (`seed_utils.gd`)

A seed is an `int` from `0` to `SeedUtils.MAX_SEED` (2 147 483 647, at most 10 digits), so it can be shown on the HUD, typed back by a player, and pasted into a bug report.

| Function | Use |
|---|---|
| `new_seed(rng = null) -> int` | New random seed when the player starts a game without choosing one. This is the only place where unseeded randomness is allowed: the seed is picked before generation and then stored with the run. Pass a seeded `RandomNumberGenerator` to get a repeatable sequence in tests. |
| `parse_seed(text) -> {ok, seed, error}` | Reads a seed typed by the player. Ignores surrounding spaces and leading zeros. Rejects empty text (`Seed is empty`), any character other than `0-9`, including `-` and `+` (`Seed must contain only digits 0-9`), and values above `MAX_SEED` (`Seed must be at most 2147483647`). Never crashes on very long input. |
| `is_valid_seed(seed) -> bool` | `0 <= seed <= MAX_SEED`. |
| `format_seed(seed) -> String` | Text for the HUD and end screen; `parse_seed()` reads it back. |
| `seed_report(seed, config) -> String` | One line for logs and seed-based bug issues (AC-SEED-03), for example `seed=12345 generator_version=1 config={height=50, max_room_size=10, ...}`. Config keys are sorted. |

Typical start of a new game (Run Management / UI):

```gdscript
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")

var seed_value := SeedUtils.new_seed()            # player did not choose a seed
# or: var parsed := SeedUtils.parse_seed(seed_input.text)
#     if not parsed["ok"]: show parsed["error"]; return
#     seed_value = parsed["seed"]
var result := run_manager.start_new_run(seed_value, config)
hud_seed_label.text = "Seed: " + SeedUtils.format_seed(seed_value)
print(SeedUtils.seed_report(seed_value, config))  # for bug reports
```

`RunConfigValidator` still only rejects negative seeds. Rejecting seeds above `MAX_SEED` there too is a small change for the Run Management owner.

## 4. `GENERATOR_VERSION` — when to change it

`GENERATOR_VERSION` (currently `1`) identifies the algorithm. Increase it whenever a change can give a different layout for an existing seed and config. Examples: changing the BSP split rule, the room placement, the corridor shape, or the number or order of RNG calls.

`test_known_seed_layout_is_unchanged` pins the layout of seed `12345` with the default config (room count, start, boss and a hash of `tiles`). If that test fails after your change, either the change was accidental (fix it), or it is intended. In the second case, bump `GENERATOR_VERSION`, update the pinned values, and say so in the PR, because saved seeds will no longer replay to the same map.

Commit `e6bf4d7` did not change any layout: 1000 seeds were compared against the previous commit `4f92e44` and all four layout fields matched.

## 5. Using the generator from other modules

```gdscript
const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")

var dungeon := DungeonGenerator.generate_dungeon(seed, config)
if not dungeon["ok"]:
	push_error("%s: %s" % [dungeon["error"], dungeon["error_message"]])
	return  # do not build the scene or place entities
var grid_result := DungeonGrid.from_dungeon(dungeon)  # Player/Render module (PR #7)
```

- Run Management (`run_manager.gd`) already calls the generator this way. It stores the effective config, including the `max_attempts` default, in the run record so replay uses the same values.
- For `DungeonGrid` (PR #7): `tiles[y][x]` is confirmed as the convention, and tiles are always `int` `0`/`1`.
- Do not modify the returned dictionary in place if other code still uses it. Make a copy first, as `DungeonGrid` does.

## 6. Configs and measured results

| Config | Use | Seeds tested | Result |
|---|---|---|---|
| 50 × 50, 8–12 rooms, room side 5–10 | Default (`architecture.md` §5.2) | 1000 | All generated on the first attempt, no room overlap |
| 30 × 30, 2–4 rooms, room side 3–6 | Debug (used in tests; not yet agreed) | 100 | All valid |
| 30 × 30, 8–12 rooms, room side 5–10 | Debug with default room counts | 100 | None generated: BSP fits only about 4 rooms at this size |

On 2026-11-05, commit `4f92e44` averaged 1.0 ms with a P95 of 1.2 ms across 1,000 seeds with the default config (Godot 4.7.2, Windows 11). These historical measurements predate the additional validation checks in `e6bf4d7`.

### Benchmark

The headless BSP benchmark measures timing, memory deltas, retries, and validation across three size presets. See the [benchmark guide and results](benchmark.md).

On 2026-11-29, the previous benchmark measured seeds 1–1,000 with the medium config and generator version 1. The first run averaged 1.254 ms with a P95 of 1.494 ms, and a second run averaged 1.236 ms with a P95 of 1.479 ms. All seeds in the first run succeeded on their first attempt. The runs used Godot 4.7.2-stable (official, ed1daf0bf) on Windows with an Intel Core i5-11400H @ 2.70GHz (12 logical cores).

## 7. Running the tests

From the repository root:

```bash
godot --headless --path procedural-dungeon -s res://tests/run_tests.gd
```

At `e6bf4d7`: 39 tests, 39 passed (19 generator tests, 20 Run Management tests). With the seed utility: 51 tests, 51 passed (12 more in `test_seed_utils.gd`). The runner exits with code `1` if any test fails or if the engine reports a script error during a test. A test that deliberately triggers an engine error must call `expect_error("<part of the message>")` first.

The checks were confirmed to catch real faults: disabling `check_config()` or the overlap check makes three tests fail.

The current `.github/workflows/ci.yml` validates the Godot project in `procedural-dungeon/` and runs the shared automated test suite with `godot --headless --path . -s res://tests/run_tests.gd`. The runner automatically discovers `test_*.gd` scripts in `procedural-dungeon/tests/`, including Dungeon Generation and Run Management tests, and exits nonzero on failures or unexpected script errors. CI runs the separate benchmark after the suite and uploads its log and JSON report.

## 8. Open items

| Item | Needs |
|---|---|
| Accept the optional `config` parameter of `validate_dungeon` | Agreement from Long (shared API) |
| Agree on a debug config for 30 × 30 | Team decision; tests currently use 2–4 rooms, side 3–6 |
| Merge `tests/run_tests.gd` with the runner in PR #7 | Agreement with Duy (both PRs add this file) |
| Use `SeedUtils` when a game starts (random seed or typed seed) and show `format_seed()` on the HUD | Hùng (seed utilities) / Long (Inventory/Equipment UI and HUD integration) |
| Run record retention is finalized at 70 days (`RECORD_RETENTION_DAYS = 70`) | Nguyễn Thanh Hùng (Run Management Backend owner) |

## 9. Room-grid layout (`room_grid_generator.gd`)

A second, independent generator for room-by-room play. The BSP generator is
unchanged; a run uses the room-grid generator when its config has
`"layout": "room_grid"` (`Main.DEFAULT_RUN_CONFIG` does). `RunManager` and
`RunConfigValidator` pick the generator from that key, and the run record keeps
the config, so replay works for both layouts.

### Algorithm

1. The floor is a `grid_cols x grid_rows` grid of slots. Every room has the same
   interior size `room_width x room_height`; neighbouring slots share one wall
   tile, so `width = grid_cols * (room_width + 1) + 1` (same for height).
2. Target room count = `rng.randi_range(min_rooms, max_rooms)`.
3. Start slot = grid centre. Queue expansion: for each slot, try its neighbours
   in the fixed order up, right, down, left. A neighbour is added when it is in
   the grid, unused, a 50% roll passes, and it touches no other used slot. The
   room graph is therefore a tree (no loops, no 2x2 blobs). If the queue
   empties, expansion restarts from every room (at most 64 passes).
4. Dead ends = rooms other than the start with exactly one neighbour. At least
   two are needed (boss + treasure), otherwise the attempt fails.
5. Boss room = dead end with the largest BFS room distance from the start
   (ties: lowest index).
6. Without `corridor_length` (or 0): each pair of neighbouring rooms gets one
   door, a FLOOR tile in the middle of the shared wall, and there are no
   corridors. With `corridor_length` = L > 0 every room has its own wall ring,
   slots are `L + 1` tiles further apart (`width = (grid_cols - 1) * (room_width
   + L + 2) + room_width + 2`), and each pair of neighbours gets a corridor:
   `corridor_width` tiles wide, L tiles long, centred on the wall, closed by wall
   tiles on both long sides, with a door of `corridor_width` cells in each
   room's wall. Corridors draw no random numbers, so a seed keeps the same room
   graph, boss and room types with or without them.

Retries use the BSP strategy: attempt `k` seeds a fresh RNG with
`seed + k * 1_000_003`; after `max_attempts` (default 10) the result is
`GENERATION_FAILED`.

### Config

| Key | Default | Rule |
|---|---|---|
| `layout` | `"room_grid"` | must be `"room_grid"` |
| `grid_cols`, `grid_rows` | 5, 5 | >= 3 (run validator: <= 15) |
| `room_width`, `room_height` | 13, 9 | >= 3 (run validator: 5..25) |
| `min_rooms`, `max_rooms` | 4, 5 | `3 <= min <= max <= grid_cols * grid_rows` |
| `corridor_length` | 4 | optional, 0..12; 0 / missing = shared walls |
| `corridor_width` | 3 | optional, odd, at most `min(room_width, room_height) - 2` |
| `max_attempts` | 10 | optional, positive |

### Result

All BSP result keys (`ok, error, seed, width, height, tiles, rooms, start_cell,
boss_cell, generator_version`), so `DungeonGrid`, Player and enemy spawning work
unchanged. `rooms[0]` is the start room; each room also has `slot`. Extra keys:
`layout`, `doors` (`[{cell, rooms: [a, b]}]`, a < b, stable order; corridor
doors also have `room`, the room whose wall they are in), `corridors`
(`[{rect, horizontal, rooms: [a, b], door_cells}]`, empty without corridors),
`room_neighbors`, `room_distance`, `start_room`, `boss_room`.

`validate_dungeon()` runs the BSP validity rules (tiles, rooms in bounds and
non-overlapping, full connectivity) plus: room count, one slot per room, doors
only between adjacent rooms, start and boss in different rooms, boss room is a
dead end.

### Room logic on top of the layout (`scripts/rooms/`)

- `room_types.gd` — `assign_room_types(dungeon, rng)` returns START / COMBAT /
  TREASURE / BOSS per room, for both layouts. Uses its own RNG stream
  `room_rng(seed)` = `seed + 7_919_000`, so it never changes layouts or spawns.
  Treasure prefers dead ends off the start-to-boss path.
- `room_controller.gd` — runtime state UNVISITED -> IN_COMBAT -> CLEARED.
  Entering a combat or boss room with living enemies locks its doors through the
  `DungeonGrid` lock overlay (`set_cell_locked`); generator tiles never change.
  The last enemy dying unlocks them. Start, treasure and empty rooms are cleared
  on entry and never lock. BSP layouts get doors from `find_doors()`. A
  corridor door only locks with its own room (`door.room`), so a fight closes
  the near end of each corridor. `rooms_of_passage(cell)` names the two rooms of
  a door or corridor cell (camera doorway view); the minimap draws the corridors
  next to visited rooms.
- `room_decor.gd` — visual-only decorations per room type (rocks and mushrooms
  in the start room, bones and blood in combat rooms, jars in the treasure room,
  coffins and slime in the boss room). Own RNG stream `seed + 3_571_000`; never
  next to a door or on the room centre; does not block movement.

The default floor has 7-9 rooms (start, treasure, boss and 4-6 combat rooms)
on a 5x5 slot grid, so one run lasts a few minutes. The optional config key
`min_boss_distance` (default config: 3) makes the generator retry until the boss
room is at least that many room steps from the start room; leaving it out (or 0)
keeps the old behaviour, so stored run records still replay the same floor. The camera opens on the whole
floor, zooms out over neighbouring rooms in a doorway, zooms into a room when
the player enters it, and shows the whole floor while Tab is held.

### Tests

`tests/test_room_grid_generator.gd` (determinism, config, pinned seed 12345,
1000-seed property test), `tests/test_room_types.gd` (1000 seeds on each
layout), `tests/test_room_controller.gd` (locking, clearing, no relock),
`tests/test_room_decor.gd` (determinism, placement rules over 300 seeds).
