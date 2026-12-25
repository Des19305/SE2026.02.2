# Dungeon Generation — Implementation Notes

Owner (Issue #4) — Nguyễn Thanh Hùng.

Sections 1–5 cover the BSP generator and its shared interfaces. Section 9 describes the room-grid generator used by the default game. The shared contracts are in `architecture.md` §§5–7.3.

## 1. Files

| File | Purpose |
|---|---|
| `procedural-dungeon/scripts/generation/dungeon_generator.gd` | Generator and validator. Pure data, no nodes or scenes. |
| `procedural-dungeon/scripts/generation/room_grid_generator.gd` | Room-grid generator and validator with shared-wall or walled-corridor layouts. |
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

`Main.start_run_with_seed()` uses `SeedUtils.is_valid_seed()` to check an explicit seed and generates a new seed for a negative value. The lower-level `RunConfigValidator` rejects negative seeds.

## 4. `GENERATOR_VERSION` — when to change it

Each generator exposes `GENERATOR_VERSION` (currently `1` for BSP and `2` for room-grid). Increase the affected generator's version when a previously supported seed and config can produce a different layout. The run record stores the selected version as `generation_version`, and replay requires an exact match.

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

## 6. BSP test configurations and benchmarks

| Config | Use | Seeds tested | Result |
|---|---|---|---|
| 50 × 50, 8–12 rooms, room side 5–10 | Medium BSP benchmark preset | 1000 | All generated on the first attempt, no room overlap |
| 30 × 30, 2–4 rooms, room side 3–6 | Debug configuration used in tests | 100 | All valid |
| 30 × 30, 8–12 rooms, room side 5–10 | Debug with default room counts | 100 | None generated: BSP fits only about 4 rooms at this size |

On 2026-11-05, commit `4f92e44` averaged 1.0 ms with a P95 of 1.2 ms across 1,000 seeds with the default config (Godot 4.7.2, Windows 11). These historical measurements predate the additional validation checks in `e6bf4d7`.

### Benchmark

The headless benchmark measures timing, memory deltas, retries, and validity across three presets per generator. The small room-grid preset generates all three floors of `Main.DEFAULT_RUN_CONFIG` for each seed. [Benchmark guide and results](benchmark.md)

On 2026-11-29, the previous benchmark measured seeds 1–1,000 with the medium config and generator version 1. The first run averaged 1.254 ms with a P95 of 1.494 ms, and a second run averaged 1.236 ms with a P95 of 1.479 ms. All seeds in the first run succeeded on their first attempt. The runs used Godot 4.7.2-stable (official, ed1daf0bf) on Windows with an Intel Core i5-11400H @ 2.70GHz (12 logical cores).

## 7. Running the tests

From the repository root:

```bash
godot --headless --path procedural-dungeon -s res://tests/run_tests.gd
```

At `e6bf4d7`: 39 tests, 39 passed (19 generator tests, 20 Run Management tests). With the seed utility: 51 tests, 51 passed (12 more in `test_seed_utils.gd`). The runner exits with code `1` if any test fails or if the engine reports a script error during a test. A test that deliberately triggers an engine error must call `expect_error("<part of the message>")` first.

The checks were confirmed to catch real faults: disabling `check_config()` or the overlap check makes three tests fail.

The current `.github/workflows/ci.yml` validates the Godot project in `procedural-dungeon/` and runs the shared automated test suite with `godot --headless --path . -s res://tests/run_tests.gd`. The runner automatically discovers `test_*.gd` scripts in `procedural-dungeon/tests/`, including Dungeon Generation and Run Management tests, and exits nonzero on failures or unexpected script errors. CI runs the separate benchmark after the suite and uploads its log and JSON report.

## 8. Run records

`RunManager` saves the seed, effective config, generation version and input timeline in `user://runs/`. Completed records loaded from `last_run.json` can start a replay. `RunRecordRepository` restores whole JSON numbers to integers before replay validation. When a new run is saved, the repository prunes individual records past their 70-day expiration.

## 9. Room-grid layout (`room_grid_generator.gd`)

A second, independent generator for room-by-room play. The BSP generator is
unchanged; a run uses the room-grid generator when its config has
`"layout": "room_grid"` (`Main.DEFAULT_RUN_CONFIG` does). `RunManager` and
`RunConfigValidator` pick the generator from that key, and the run record keeps
the config, so replay works for both layouts.

### Algorithm

1. The floor is a `grid_cols x grid_rows` grid of slots. Legacy configs give
   every room the interior size `room_width x room_height`. With
   `variable_room_shapes: true`, each column has width 11 or 13 and each row
   has height 9 or 11, rolled from the floor seed. The boss column and row
   use 15 and 11 respectively, so all doors remain centred and aligned.
2. Target room count = `rng.randi_range(min_rooms, max_rooms)`.
3. Start slot = grid centre. Queue expansion: for each slot, try its neighbours
   in the fixed order up, right, down, left. A neighbour is added when it is in
   the grid, unused, a 50% roll passes, and it touches no other used slot. The
   room graph is therefore a tree (no loops, no 2x2 blobs). If the queue
   empties, expansion restarts from every room (at most 64 passes).
4. Dead ends = rooms other than the start with exactly one neighbour. At least
   two are needed (boss + treasure), otherwise the attempt fails.
5. The boss room is the dead end with the largest BFS room distance from the start.
   Ties go to the lowest index. The attempt fails if the distance is below `min_boss_distance`.
6. Without `corridor_length` (or 0): each pair of neighbouring rooms gets one
   door, a FLOOR tile in the middle of the shared wall, and there are no
   corridors. With `corridor_length` = L > 0 every room has its own wall ring,
   the gap between interiors is `L + 2` tiles (two door walls and the
   corridor). Map width is the sum of column widths plus
   `(grid_cols - 1) * (L + 2) + 2`; height uses row heights. In shared-wall mode
   replace `L + 2` by 1. Each pair of neighbours gets a corridor:
   `corridor_width` tiles wide, L tiles long, centred on the wall, closed by wall
   tiles on both long sides, with a door of `corridor_width` cells in each
   room's wall. Corridors draw no random numbers, so a seed keeps the same room
   graph, boss and room types with or without them.
7. In variable-shape mode a separate RNG seeded with `floor_seed + 8_391_713`
   selects dimensions and room silhouettes after the graph and boss have
   been chosen. Each room keeps its bounding rectangle and cuts wall tiles
   into selected corners. The six silhouettes are rectangle, stepped octagon,
   L (one corner), T (two corners on one side), Z (opposite corners), and cross
   (all four corners). The corner orientation and cut depths vary by seed.
   Start and boss use rectangles or octagons; other room types favour the
   five cut forms. The selection excludes the shape of an already selected
   neighbour when a different shape is available. The three central rows
   and columns are always floor, preserving all door approaches.

Retries use the BSP strategy: attempt `k` seeds a fresh RNG with
`seed + k * 1_000_003`; after `max_attempts` (default 10) the result is
`GENERATION_FAILED`.

### Config

| Key | Default | Rule |
|---|---|---|
| `layout` | `"room_grid"` | must be `"room_grid"` |
| `grid_cols`, `grid_rows` | 5, 5 | >= 3 (run validator: <= 15) |
| `room_width`, `room_height` | 13, 9 | >= 3 (run validator: 5..25) |
| `min_rooms`, `max_rooms` | 7, 9 | `3 <= min <= max <= grid_cols * grid_rows` |
| `min_boss_distance` | 3 | optional, `0..min_rooms - 1`, missing = 0 |
| `corridor_length` | 2 | optional, 0..12; 0 / missing = shared walls |
| `corridor_width` | 3 | optional, odd, at most `min(room_width, room_height) - 2` |
| `variable_room_shapes` | true | optional boolean, missing = false. When true, requires `room_width: 13`, `room_height: 9` and effective corridor width at most 3 |
| `shop_rooms` | true | optional boolean, missing = false. Enables shop assignment and coin economy. |
| `merchants` | (absent) | optional boolean, missing = true. False keeps the coin economy but leaves the shop room as a combat room. New menu runs use false. |
| `floors` | 3 | run config only, optional, 1..9, missing = 1 |
| `max_attempts` | 10 | optional, positive |

The table uses `Main.DEFAULT_RUN_CONFIG` and the default retry budget. Floor 1 uses the run seed and the 7–9 room range. Floors 2 and 3 use `SeedUtils.floor_seed()` and ranges of 8–10 and 9–11, respectively. The 5 × 5 slot grid is 77–85 tiles wide and 65–73 tiles high in variable-shape mode. The actual dimensions are returned in the dungeon; `grid_dimensions(config)` gives the upper bound for this mode. `RunManager.floor_config()` raises both room limits by the floor index minus one and caps them at the available slot count.

Room-grid uses `GENERATOR_VERSION = 2`. The current gameplay version is `GAMEPLAY_VERSION` in `run_manager.gd`; it increases whenever a rule change alters the result of a run. The optional shape and shop keys are saved in new records. Missing or false retains the corresponding previous geometry, RNG sequences, room types, object placement and reward drops. Các bản ghi cũ bị từ chối khi khác phiên bản gameplay. Cấu hình không có khóa shape và có `corridor_length: 4` vẫn sinh lưới 91 × 71 ô với preset 5 × 5. Missing `min_boss_distance`, `corridor_length`, and `floors` preserve the original boss selection, shared-wall geometry, and single-floor progression, respectively.

### Result

All BSP result keys (`ok, error, seed, width, height, tiles, rooms, start_cell,
boss_cell, generator_version`), so `DungeonGrid`, Player and enemy spawning work
unchanged. `rooms[0]` is the start room; each room also has `slot`. Extra keys:
`layout`, `doors` (`[{cell, rooms: [a, b]}]`, a < b, stable order; corridor
doors also have `room`, the room whose wall they are in), `corridors`
(`[{rect, horizontal, rooms: [a, b], door_cells}]`, empty without corridors),
`room_neighbors`, `room_distance`, `start_room`, `boss_room`. Variable-shape
results also include `room_shapes` (an array of shape names in room order).
Shop-enabled results include `shop_rooms: true` for room type assignment.
The shape's precise orientation and cuts are represented by `tiles`.
`rooms` retains each bounding rectangle for room lookup, doors, and camera.

`validate_dungeon()` runs the BSP validity rules (tiles, rooms in bounds and
non-overlapping, full connectivity) plus: room count, one slot per room, doors
only between adjacent rooms, start and boss in different rooms, and a dead-end
boss room at least `min_boss_distance` steps from the start. Variable-shape
validation allows wall tiles within room bounds and checks aligned dimensions,
open central lanes, shape metadata and the 15 × 11 boss rectangle.

### Room logic on top of the layout (`scripts/rooms/`)

- `room_types.gd` — `assign_room_types(dungeon, rng)` returns START / COMBAT /
  TREASURE / BOSS / SHOP per room, with SHOP appended to preserve enum values. Uses its own RNG stream
  `room_rng(seed)` = `seed + 7_919_000`, so it never changes layouts or spawns.
  Treasure prefers dead ends off the start-to-boss path. After treasure selection,
  the separate shop RNG chooses one remaining COMBAT room when at least three
  combat candidates exist. It prefers rooms off the start-to-boss path, then
  dead ends, leaving at least two combat rooms. With the default room counts
  every floor has one shop. The original treasure pick stays the same.
- `room_controller.gd` — runtime state UNVISITED -> IN_COMBAT -> CLEARED.
  Entering a combat or boss room with living enemies locks its doors through the
  `DungeonGrid` lock overlay (`set_cell_locked`); generator tiles never change.
  The last enemy dying unlocks them. Start, treasure, shop and empty rooms are cleared
  on entry and never lock. BSP layouts get doors from `find_doors()`. A
  corridor door only locks with its own room (`door.room`), so a fight closes
  the near end of each corridor. `rooms_of_passage(cell)` names the two rooms of
  a door or corridor cell (camera doorway view); the minimap draws the corridors
  next to visited rooms.
- `room_obstacles.gd` — variable shapes use compact pillar patterns (up to two
  pillars in a combat room, four in the boss room), at most two crates per room,
  and only floor cells outside the three-tile lanes with an eight-cell floor
  perimeter. The existing separation between obstacles preserves safe bypasses.
  Some deeply cut rooms have no suitable pillar corner.
- `spike_traps.gd` — variable shapes use up to three spikes on valid floor
  cells, leaving the exact centre lines and the door approaches safe.
- Main rolls 2–4 enemies from the seed, adds one for each floor beyond the first
  and caps the count at six. Shaped rooms scale that count by usable floor area
  divided by 117, rounding and clamping to at least two on floor 1 or three on later floors. Both waves and boss minions exclude traps,
  immediate door approaches and cells within two tiles of the player
  (Chebyshev distance). Movement and charges continue using `DungeonGrid.is_walkable()`.
  The shop has no crates, pillars or traps. The merchant uses a walkable cell
  near the centre, marked solid at runtime.
  Start, ladder, treasure chest and stairs use reserved floor cells. Loot
  placement uses walkable cells and a same-room fallback for shaped-room drops.

The minimap draws actual floor cells of visited shaped rooms at the map's
tile scale, with the current room outlined. Terrain renders the carved corners
with the same wall tiles as the outer perimeter. The camera opens on the whole
floor, follows the player in rooms and passages, and shows the whole floor
while Tab is held. For shaped rooms its zoom fits the room dimensions plus a
one-tile margin; the floor overview keeps wide maps clear of the HUD. Translucent, slowly drifting mist fades over 0.3 seconds when entering a new room. Visited rooms and their walls stay entirely clear in both views, as do passages the player has entered or that connect two visited rooms. Unvisited room contents and inactive enemies stay hidden. Exploration resets on a new floor, new run or replay. The mist is a visual-only shader overlay, and Reduce Shake freezes its drift.

### Shop economy (Issue #132)

With `shop_rooms: true`, each player-killed regular enemy has a 60% chance of
dropping coins. Crawlers and Spitters drop one coin, while Rushers, Poison Slimes
and Exploders drop one or two. Each eligible death also rolls a small heart
(8%, 15 HP) or healing potion (6%), with at most one healing drop. Deaths use a
separate floor-seeded RNG stream indexed by eligible death events.
Runs without merchants (`merchants: false`, every new game from the menu) spend
coins only on levels, so they pay more: a 75% enemy coin chance, one more coin
per cleared room and five more per boss (`LEVEL_RUN_*` in `room_reward.gd`).
Self-detonating Exploders and boss-summoned minions skip enemy loot.

Every cleared combat room drops 1–3 coins and retains the seeded healing and
equipment rolls. Crates retain their 15% healing potion roll and 45%
coin / 15% heart roll. On a healing potion miss, a separate crate-indexed RNG
stream rolls from 0 to 84, giving each new flask a marginal 6% chance.
At most one healing, explosive or speed flask can drop per crate. Every boss
drops a healing potion, and nonfinal bosses drop ten
coins. On the clear tick, all remaining coins in the cleared room are credited
if the player is alive, including coins from the room reward and boss.
The coins fly to the player over 0.3 seconds as a visual effect. Hearts, potions
and equipment are collected by walking onto their cells. Missing or false
`shop_rooms` retains the original 20% enemy and 35% crate potion rolls,
room rewards and manual pickups.

Coin balance carries to the next floor. A merchant offers two healing potions,
two units of either explosive or speed flask, one equipment piece and one
combat offer from the floor seed, room index and catalogue salt. Each price
increases by three coins per floor.
Coin pouches remain exclusive to treasure chests. With `upgrade_cores: true`, only floor coin pickups and cleared-room coin sweeps (including Boss coins) advance level progress. Coin pouches and fallback coin cards credit the balance without advancing the level. The flag does not change generation or reward RNG.
Purchases check stock, adjacency, available money and whether the effect can be
granted. The catalogue is in `scripts/loot/shop_catalog.gd`.

Measured with Godot 4.7.2 over seeds 0–199 and all three default floors in
`test_shop.gd::test_economy_200_seeds_three_floors`. The simulation enters
each combat room at its centre and defeats both actual waves, including
the area-scaled enemy count and seeded archetypes. All Exploders are
killed before they detonate, and all crates are broken. Floored loot is counted
whether picked up or still on the ground. The healing potion column includes the
guaranteed boss potion. The pre-boss budget includes enemy, room and crate
coins, and the purchase count buys the cheapest available units first,
including both units of each flask type. The optional pouch column counts the 25-coin
offer whenever available.

| Floor | Mean enemies | Mean crates | Min combat coins | Min pre-boss coins | Mean pre-boss coins | Mean coins incl. boss | Mean healing potions | Mean explosive flasks | Mean speed flasks | Mean hearts | Mean optional pouch coins |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 17.56 | 6.09 | 10 | 11 | 24.70 | 34.70 | 3.57 | 0.42 | 0.40 | 3.46 | 5.38 |
| 2 | 21.51 | 6.89 | 13 | 15 | 30.12 | 40.12 | 4.17 | 0.38 | 0.41 | 4.17 | 7.00 |
| 3 | 25.98 | 7.54 | 20 | 24 | 35.44 | 35.44 | 4.67 | 0.47 | 0.50 | 5.17 | 4.38 |

| Floor | Healing potion | Explosive flask | Speed flask | Equipment | Combat offer | Mean purchasable units before boss | Mean full stock cost |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 10 | 11 | 10 | 15–26 | 20–35 | 1.99 | 85.87 |
| 2 | 13 | 14 | 13 | 18–29 | 23–38 | 1.80 | 104.38 |
| 3 | 16 | 17 | 16 | 21–32 | 26–41 | 1.74 | 121.79 |

All 600 floors yielded enough combat coins to buy at least one offer before
breaking crates or beating the boss. The maximum number of purchasable units
averaged between one and two per floor. Across the run, mean income including
crates and bosses was 110.26 coins, or 127.02 with every optional pouch. Mean
full stock cost was 312.04 coins. None of the 200 runs could buy every distinct
product across all three shops, even with all crates, bosses and optional pouches.
The suggested 8/7 coin flask prices would allow 2.50, 2.26 and 2.09 purchases
per floor on average. Prices of 10/9 also exceed two on floor 1 (2.125).
The 11/10 prices are the lowest tested pair (keeping the one-coin difference)
that meets all three economy targets.

### Tests

`tests/test_room_grid_generator.gd` checks determinism, config validation and properties for 1,000 run seeds across all three default floors. It checks full walkable-tile connectivity, room overlap, room counts, exactly one start room and one boss room, corridor walls and doors, and occurrence of all six shapes. On the first floor of all 1,000 seeds it also checks obstacles, traps, reserved props, safe spawn space and full connectivity after solids are applied. The pinned legacy hashes use the original room-grid config without the shape key. `test_fixed_tick_replay.gd` records actual movement into combat, defeats an enemy and verifies the fight after loading the record from disk. Existing fixed-coordinate fixtures explicitly select legacy geometry.

`tests/test_shop.gd` checks 1,000 seeds for shop selection, all six room shapes,
stock determinism and connected walkable cells after placing the merchant.
It also tests 200 seeds across three floors for economy constraints, enemy and
crate drop rates, detonation and minion exclusions, coin sweep, same-tick death,
purchases and failure paths, keyboard controls, Vietnamese font coverage,
transitions and disk replays of combat loot and shop purchases. Flask tests
verify area damage against enemies and the boss, walls and pillars, crate
destruction, range expiry, eight-second speed duration and refresh, slow
composition, floor/run reset, automatic assignments, mouse input and disk
replay of all three flask uses.
