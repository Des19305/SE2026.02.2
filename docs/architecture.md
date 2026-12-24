# Software Architecture — Procedural Dungeon Roguelike

## 1. Overview

This document describes the software architecture of the GAME-2D-02 project, **Procedural Dungeon: A Seed-Reproducible Roguelike**.

The game is a 2D roguelike in which dungeons are generated procedurally. The same seed and generation configuration must produce the same dungeon, allowing players and developers to reproduce gameplay environments for replay, debugging, and testing.

The architecture separates the game into functional modules so that team members can develop, test, and integrate their work independently.

## 2. Technology Stack

The project uses the following technologies and development practices:

- **Game engine:** Godot 4.7.2 Stable ([official download archive](https://godotengine.org/download/archive/4.7.2-stable/)).
- **Programming language:** GDScript.
- **Scene and UI management:** Godot's scene and node system.
- **Version control:** Git.
- **Repository hosting and collaboration:** GitHub.
- **Automated verification:** GitHub Actions CI, with project validation, automated tests, and build verification introduced incrementally as the project develops.

### 2.1. Development Environment

All team members should use Godot 4.7.2 Stable for development and testing. The same engine version should also be used in the project's CI environment whenever supported.

Team members **must not** upgrade the project engine version independently. Any version change should be discussed by the team, tested against the existing project, and recorded in the project documentation.

The project should use the standard Godot distribution with GDScript; the .NET-enabled distribution is not required unless the team explicitly decides to introduce C#.

### 2.2. Deterministic Dungeon Generation

The dungeon generator must use controlled, seed-based random number generation rather than relying on uncontrolled global randomness.

Given the same seed, generation configuration, algorithm implementation, and relevant engine behavior, the generator should produce the same dungeon layout. Random decisions that affect the layout must use the controlled random-number generator.

Changes to generation rules should be covered by regression tests to detect unexpected changes in dungeon output. The team should record the seed and relevant configuration when reporting a generation bug.

### 2.3. Testing and Continuous Integration

The current GitHub Actions workflow validates the project in `procedural-dungeon/` in headless mode and runs the shared test runner `res://tests/run_tests.gd`. It discovers `test_*.gd` scripts under `procedural-dungeon/tests/` and returns a failure exit code for failed assertions or unexpected script errors.

The verification strategy should include:

- **Unit tests:** Verify individual generation and gameplay functions.
- **Property tests:** Check dungeon validity across multiple seeds and configurations.
- **Determinism tests:** Verify that the same seed and configuration produce the same layout.
- **Integration tests:** Verify that connected gameplay modules work together.
- **Performance benchmarks:** Measure dungeon generation time against the project's agreed performance targets.

CI checks should be updated as new tests and build requirements are implemented. The documentation must distinguish between checks that are already working and those that are planned.

### 2.4. Version Control and Resource Management

GitHub is the shared source of truth for project files. Team members should use branches and pull requests, review changes before merging, and avoid committing generated cache files or temporary editor files.

Godot scenes and resources may reference other project files. When moving or renaming scenes, scripts, or resources, team members should verify affected references and run the relevant project validation and tests.

The team should follow the repository's `.gitignore` rules and preserve required project files and resources when committing changes.

## 3. High-Level Architecture

The game is organized into functional modules:

- **Main:** Initializes the game and coordinates the main gameplay flow.
- **Generation:** Generates dungeon layouts, rooms, corridors, and required positions.
- **Player:** Handles player movement, collision, and player-related state.
- **Combat:** Handles attacks, damage, cooldowns, health changes, and combat outcomes.
- **Enemies:** Implements enemy behavior, including three enemy types and one boss.
- **Item Database:** Provides registered item definitions and metadata to gameplay modules and UI.
- **Inventory:** Manages items and item usage.
- **Equipment Manager:** Manages equipment state, slots, compatibility, and effect coordination.
- **Run Management:** Manages the current run, seed, generation configuration, and replay.
- **UI:** Displays the HUD, health, inventory, seed information, and win/loss screens.

The architecture separates dungeon generation logic from dungeon presentation. The generation module should produce data that can be validated and tested independently of the visual scene.

## 4. Module Responsibilities

### 4.1 Main

Responsibilities:

- Initialize the game and start a run.
- Coordinate interactions between major modules.
- Request dungeon generation and initialize gameplay using the generated result.
- Coordinate transitions between gameplay and end-of-run states.

Main should coordinate modules rather than contain all gameplay logic.

### 4.2 Generation

Responsibilities:

- Generate dungeon layouts from a seed and configuration.
- Create rooms and connect them with corridors.
- Determine valid starting and boss positions.
- Validate generated dungeon data.
- Report generation failure when the configured attempt limit is exhausted.

The generator should not depend on visual rendering in order to generate and validate dungeon data.

### 4.3 Player

Responsibilities:

- Handle player movement and collision.
- Maintain player-specific state.
- Interact with enemies, combat, and inventory through defined interfaces.
- Own base Player stats and apply active equipment effects through the approved Player effect interface.
- Preserve base stats independently from equipment effects and recalculate HP effects from the active effect list.
- The Equipment Manager coordinates equipment-effect updates but does not directly modify Player stat internals.

### 4.4 Combat

Responsibilities:

- Process attack requests.
- Calculate damage and apply combat rules.
- Handle attack cooldowns and health changes.
- Detect defeated characters and communicate combat outcomes.

Combat rules should be implemented consistently for the player, ordinary enemies, and the boss.

### 4.5 Enemies

Responsibilities:

- Implement the behavior of three enemy types and one boss.
- Maintain enemy-specific behavior and configuration.
- Interact with the combat module to process attacks and damage.
- Communicate when an enemy or boss is defeated.

### 4.6 Inventory

Responsibilities:

- Maintain the player's item collection.
- Support adding, removing, and using items.
- Validate item-use requests.
- Provide inventory information to the UI.
- Use Item Database definitions and metadata without duplicating them in inventory entries.
- Coordinate item transfers with the Equipment Manager through public interfaces without owning equipment state.

### 4.7 Item Database

Responsibilities:

- Own and provide registered Item Definitions and metadata to gameplay modules and UI through its interfaces.
- Does not own Inventory quantities or Equipment state.
- Does not perform Equipment validation or directly apply equipment effects.

### 4.8 Run Management

Responsibilities:

- Create or accept the seed for a run.
- Maintain the seed and generation configuration used for that run.
- Request dungeon generation.
- Provide the information needed to replay a run.
- Communicate run status and results to the UI.

For the MVP, replay means generating a new dungeon and starting a new run with the same seed and generation configuration. Restoring the complete combat and inventory state of a previous run is outside this definition unless it becomes an explicit requirement.

### 4.9 UI

Responsibilities:

- Display player health and relevant gameplay information.
- Display inventory contents and item counts.
- Show the current seed.
- Provide the necessary controls for starting or replaying a run.
- Display win/loss states and other relevant feedback.

The UI should use module interfaces rather than independently implementing gameplay rules.

### 4.10 Equipment Manager

Responsibilities:

- Own and manage the player's equipment state, slot availability, and reservations.
- Validate equipment operations using Item Database metadata.
- Coordinate item transfers with Inventory through public interfaces and preserve atomic operation behavior.
- Implementation owner: Nguyễn Trọng Hiển Long (Equipment Manager / Issue #20).
- Aggregate active equipment effects and coordinate updates with Player/Stat handling through the approved Player effect interface.
- Recalculate the active effect set from the current equipment state instead of repeatedly stacking or retaining stale effects.
- Do not directly modify Player stat internals.

## 5. Dungeon Generation

### 5.1. Generation Algorithms

The game defaults to **room-grid** generation. `RunManager` selects it when the config contains `"layout": "room_grid"`. Configs without `layout` use **Binary Space Partitioning (BSP)**. Both generators produce tile and room data independently of the scene tree. [Room-grid algorithm and configuration](dungeon-generation.md#9-room-grid-layout-room_grid_generatorgd)

BSP recursively divides the dungeon area into smaller regions. Rooms are placed within suitable regions, and corridors connect the rooms to create a traversable dungeon.

The generation process consists of the following steps:

1. Initialize the generator using the provided random seed and dungeon configuration.
2. Partition the dungeon area into smaller regions using BSP.
3. Place rectangular rooms within suitable regions while respecting the configured room-size constraints.
4. Connect the rooms with corridors to create a connected dungeon layout.
5. Select a valid starting position and a boss room or boss position.
6. Validate the generated dungeon before returning it to the game.

The generator should be implemented independently of Godot's visual scene system. It should produce dungeon data that can be validated and tested without creating or rendering game scenes.

### 5.2. Generation Configuration

`Main.DEFAULT_RUN_CONFIG` uses a 5 × 5 slot grid with variable room shapes (11 or 13 × 9 or 11 tile bounds, 15 × 11 for the boss room) and walled corridors 2 tiles long and 3 tiles wide. It sets `min_boss_distance` to 3 and `floors` to 3. Floor 1 has 7–9 rooms. `RunManager.floor_config()` adds one to both room-count limits per successive floor, capped by the number of slots.

| BSP configuration key | Medium benchmark preset |
|---|---|
| `width` | 50 tiles |
| `height` | 50 tiles |
| `min_rooms` | 8 |
| `max_rooms` | 12 |
| `min_room_size` | 5 tiles |
| `max_room_size` | 10 tiles |

A 30 × 30 map may be used for early development and debugging. Room side lengths must stay within the configured minimum and maximum, and must not exceed the map dimensions.

BSP size and room-count values must be positive integers. `min_rooms <= max_rooms` and `min_room_size <= max_room_size`.

Both generators accept an optional positive integer `max_attempts` and default to 10 total attempts. See §6.4 for the retry behavior.

### 5.3. Dungeon Validity Requirements

A generated dungeon is valid only when all of the following conditions hold:

- Both layouts require integer room-count limits with `min_rooms <= max_rooms`. BSP validates the explicit map and room-size limits. Room-grid validates the slot and room dimensions and checks that the room-count limit fits the slots.
- The grid matches the configured width and height and contains only `0` (wall) or `1` (walkable) tiles.
- The room count is within the configured limits. Rooms have valid in-bounds positions and sizes, and do not overlap; corridors may connect to rooms.
- `start_cell` and `boss_cell` are distinct, in bounds, and on walkable tiles.
- The boss is reachable from the start, and every walkable tile is reachable from `start_cell`.
- Reachability uses four-direction movement: up, down, left, and right.

A BFS or flood fill from `start_cell` may check boss reachability and connectivity of all walkable tiles. The validator returns `valid: bool` and `errors: Array` with specific validation errors.

### 5.4. Seed and Determinism

The dungeon generator must use controlled, seed-based random number generation.

Given the same seed, generation configuration, generator version, and compatible Godot environment, generation must produce identical `tiles`, `rooms`, `start_cell`, and `boss_cell`, with stable `rooms` ordering.

The seed and configuration must be available for debugging and reproducibility. When a generation bug is reported, the team should record the seed, configuration, and relevant error details so the issue can be reproduced.

A change to the generation algorithm may change the resulting layout for an existing seed. Such changes should be covered by regression tests.

### 5.5. Generation Failure Handling

The generator must validate its output before the game uses it.

After a failed layout build or validation check, the generator retries if an attempt remains, using the deterministic seed strategy in §6.4.

If a valid configuration produces no compliant dungeon within the attempt limit, the generator returns `GENERATION_FAILED` and the caller must stop run initialization.

The caller must check the generation result before initializing the dungeon scene or placing gameplay entities.

## 6. Seed and Replay Design

### 6.1. Seed-Based Generation

The dungeon generator receives a seed and a generation configuration.

All random decisions that affect dungeon generation must use controlled, seed-based random number generation. Uncontrolled random sources must not affect the generated layout.

The same seed, equivalent generation configuration, and same generation algorithm and rules must produce the same dungeon layout under the same relevant engine behavior.

The run record keeps the effective config for the selected layout. Floor 1 uses the run seed, and later floors use `SeedUtils.floor_seed(run_seed, floor_number)`.

### 6.2. Replay
Replay generates a fresh run from the original seed and effective generation configuration. It injects held movement and attack presses at 60 Hz. Recorded chest, shop and inventory actions run before the input of their assigned tick.

The replay process consists of:

1. Retaining the seed used by the original run.
2. Retaining the exact generation configuration and its `generation_version`.
3. Retaining `tick_rate`, `tick_count`, `inputs_by_tick`, and any recorded `actions` in the completed run record.
4. Validating the record against the generator selected by its saved config.
5. Generating and validating the dungeon before starting the new run.
6. Applying the saved inputs and actions on their recorded ticks.

The project must make the current run's seed available for inspection and debugging. The seed and complete effective generation configuration must be retained for as long as they are needed to support replay.

Player health, inventory and encounters start in their new-run state. Chest actions cover `take`, `offer` and `take_all`. A successful shop purchase records `{"type":"buy","shop":room_index,"index":n}` on the next tick, with a stable index from 0 to 3. Replay uses the same purchase function after reconstructing stock and coins, without opening a modal. Failed purchases are never recorded.

### 6.3. Configuration and Compatibility

The generation configuration must contain all parameters that can affect the generated layout. Replay must use the original run's configuration rather than silently substituting current default values.

Changes to the algorithm, random-number generation, the order of random-number calls, or generation rules may affect reproducibility.

For the MVP, reproducibility is guaranteed only when the seed, generation configuration, generation implementation, and relevant engine behavior are equivalent.

Generated layouts expose `generator_version`. A saved run stores the corresponding integer as `generation_version`. `validate_replay_record()` compares it to the current version of the generator selected by `record["config"]` and reports both versions when they differ. A version bump marks a change that can alter the layout for an existing seed and config. The room-grid defaults added new values to the saved config, so shared-wall records retain their geometry and version `1`.

The optional boolean `variable_room_shapes` follows the same compatibility rule. New room-grid runs save it as true. Missing or false keeps the original room and placement rules, so generator version 1 remains valid for existing seeds and configs. The dimension and shape RNG is separate from the room-graph RNG.

The optional boolean `shop_rooms` defaults to true for new room-grid runs. Missing or false preserves the original room types, drop rolls, manual pickup rules and explicit hotbar assignments. The room-grid generator stays at version 1. Shop assignment, stock and enemy drops use independent seed streams.

### 6.4. Random Number Generation and Retry Behavior

**ACCEPTED.** The default retry budget is 10 total attempts, including the first.

The generator creates a fresh `RandomNumberGenerator` for each attempt. Attempt `k`, counted from zero, seeds it with `seed + k * 1_000_003`. The first attempt uses the supplied seed directly.

`max_attempts` includes the initial attempt. A failed layout build or validation check advances to the next attempt when one remains. The first validated layout is returned with `attempts` set to the number of attempts taken.

Exhausting the attempt limit returns `GENERATION_FAILED`. Invalid configuration returns `INVALID_CONFIG` before any attempt. Run initialization requires a successful result.

### 6.5. Testing Requirements

The following tests should be included as the generator and replay functionality are implemented:

- **Determinism test:** Generate twice with the same seed and configuration; compare `tiles`, `rooms`, `start_cell`, and `boss_cell`, with stable room ordering.
- **Configuration test:** Verify that the generator respects the supplied configuration.
- **Multiple-seed validity test:** Generate dungeons using multiple seeds and verify that they satisfy the dungeon validity requirements.
- **Replay test:** Verify that replay uses the original seed and configuration and produces the same layout while starting a fresh run.
- **Input replay test:** Verify that replay validation accepts a 60 Hz record and that a completed combat run reproduces fixed-tick Player/Boss state and the final result under different frame schedules.

These tests should be automated where practical and included in the project's verification workflow.

## 7. Module API Contracts

This section defines the public interfaces between the main project modules. All team members should follow the agreed function signatures, data structures, and signals when implementing their modules.

Any incompatible API change must be discussed with the team and documented before dependent modules are updated.

### 7.1. General Conventions

- Use GDScript for module implementation.
- Use function calls when an immediate result is required and Godot signals to communicate events.
- Use `Dictionary` for structured results and configuration, `Array` for collections, and `Vector2i` for tile-grid coordinates.
- Each module owns its internal state. Other modules must use its public API instead of directly modifying that state.
- Functions that can fail must return a documented result or status. Callers must check success before using returned data.
- Shared function signatures, dictionary keys, and signal definitions must remain consistent across modules.

### 7.2. Dungeon Generation API

**Module:** `scripts/generation/`

**Responsibility:** Generate and validate dungeon layouts independently of the visual scene system.

#### Public functions

`generate_dungeon(seed: int, config: Dictionary) -> Dictionary`

Generates a dungeon using the supplied seed and configuration. BSP requires `width`, `height`, `min_rooms`, `max_rooms`, `min_room_size`, and `max_room_size`. Room-grid requires `grid_cols`, `grid_rows`, `room_width`, `room_height`, `min_rooms`, and `max_rooms`.

On success, the result dictionary contains `ok: bool`, `error: String`, `seed: int`, `width: int`, `height: int`, `tiles: Array`, `rooms: Array`, `start_cell: Vector2i`, `boss_cell: Vector2i`, `generator_version: int`, and `attempts: int`. Each room entry contains `position: Vector2i` and `size: Vector2i`.

The grid uses `0` for walls and `1` for walkable tiles. The origin `(0, 0)` is top-left; x increases right and y increases down. Access the grid as `tiles[y][x]`. Rooms must not overlap; corridors may connect to rooms.

For variable-shape room-grid layouts, the room record describes a bounding rectangle, including any cut corners. The optional `room_shapes` array contains its shape name in room order. The tile grid is authoritative for actual floor, movement, placement, and the minimap silhouette. Column widths and row heights are shared and odd, and the boss has a 13 × 9 bounding rectangle.

On failure, the generator returns `ok = false`, a human-readable `error_message`, and `INVALID_CONFIG` or `GENERATION_FAILED` in `error` (see §6.4). Callers must check `ok` before using the layout.

`validate_dungeon(dungeon: Dictionary, config: Dictionary = {}) -> Dictionary`

Returns its separate validation result: `valid: bool` and `errors: Array` containing specific validation errors. Validation checks configuration constraints, grid dimensions and tile values, room count, bounds, size and overlap, distinct in-bounds walkable start and boss cells, boss reachability, and connectivity of every walkable tile from the start using four-direction movement. BFS or flood fill may be used.

Runtime coordinates and sizes use `Vector2i`. When storing JSON, encode coordinates as dictionaries such as `{"x": 5, "y": 8}`. The save/load layer validates decoded values before converting them back to `Vector2i`; conversion is not the generator's responsibility.

**Determinism:** With the same seed, configuration, generator version, and compatible Godot environment, results must have identical `tiles`, `rooms`, `start_cell`, and `boss_cell`. The order of entries in `rooms` must be stable.

### 7.3. Run Management API

**Module:** `scripts/run_management/`

**Responsibility:** Manage run initialization, seed and configuration retention, replay, and run completion.
The implementation owner is Nguyễn Thanh Hùng. Run records use `RECORD_RETENTION_DAYS = 70`.

#### Public functions

`start_new_run(seed: int, config: Dictionary) -> Dictionary`

Requests dungeon generation and validation. Run starts and replay validation use the `SeedUtils` range of `0..2_147_483_647` so seeds round-trip through JSON exactly. Returns a result containing `ok: bool`, `error: String`, `seed: int`, and `dungeon: Dictionary` on success. Gameplay must not start if generation or validation fails.

`replay_last_run() -> Dictionary`

Starts a fresh run from the previous completed run's seed and effective config. Before generating a dungeon, replay requires both the selected `generation_version` and the integer `gameplay_version` to match the current versions. Increment `GAMEPLAY_VERSION` whenever a rule change makes the same inputs produce a different outcome, such as changes to projectile paths, enemies, waves, or rewards. Visual-only changes keep the version. Version 12 makes the number and types of wave enemies and the types of boss minions depend on the seed only: types are rolled before positions, and the whole room is shuffled before blocked cells are skipped. Wave 1 keeps clear of every door of the room, so its cells are the same from any entrance. Enemy loot is keyed by `Enemy.loot_index` (room, wave, place in the wave) and crate loot by the crate's cell, not by the order of events. Version 13 adds the active skills (Q, E). Version 14 changes the boss encounter, the room layout, the enlarged boss hurtbox and the Warrior swing. Version 15 changes the boss HP per floor and gives the ranged spread a longer warning. Phiên bản 16 thêm lõi Mưa tên (`arrow_rain`, phím `C`) dành riêng cho Cung thủ. Phiên bản 17 thêm Địa chấn (`earthshatter`, phím `C`) dành riêng cho Chiến binh và quái hầm mộ tầng 2. Phiên bản 18 thêm boss Crypt Warden ở tầng 2. Phiên bản 19 mở rộng phòng có hình dạng biến đổi, tăng số quái theo tầng và cân bằng quái thường. Records and checkpoints of older versions are rejected.

Completed run records contain `tick_rate`, `tick_count`, and `inputs_by_tick`.
`tick_rate` must be `60`. `tick_count` must be a non-negative integer, and
`inputs_by_tick` must contain exactly one dictionary per tick. Each entry contains
integer `move.x`/`move.y` values in the range `-1..1`, a Boolean `attack` press edge,
a Boolean `dash` press edge, and an integer 8-direction `aim` dictionary containing
`x`/`y` values in the range `-1..1`. New records use `input_version: 2`. Records
without `input_version` are legacy version 1 records. Legacy ticks missing `dash`
or `aim` replay with `false` and `{ "x": 0, "y": 0 }` respectively. Present
malformed Dash/Aim fields reject replay; unsupported future input versions reject
with a clear validation error. Replay does not validate or migrate legacy records
for absent Dash/Aim fields and does not rewrite those fields on disk.
Invalid replay metadata or input entries must reject replay without starting or resetting a run.

`RunRecordRepository` converts whole JSON numbers in integer fields back to integers on load. `actions` records core choices, chest choices and transfers, item use and drops, equip and unequip operations, and hotbar assignments and uses. Queued consumables record both the request that consumes the item and the later flush that applies the effect. `Main` applies actions in recorded order before movement and attack for their tick, using the same timeline on every floor. Replay ignores live gameplay input.

Once a run completes, `last_run.json` keeps that completed record across new starts, abandoned runs, and restarts. Each successful `end_run()` replaces it and trims copied inputs and actions at or beyond the completed record's `tick_count`.

`start_next_floor() -> Dictionary`

Generates the next floor from the saved run config and the derived floor seed. It updates the floor in the current record and keeps the same tick timeline.

`end_run(won: bool, reason: String) -> Dictionary`

Marks the current run as completed. Returns `ok: bool` and `error: String`. If the completed run cannot be saved, `ok` is false, `error` describes the persistence failure, and the run remains in progress.

#### Signals

- `run_started(seed: int, dungeon: Dictionary)`
- `floor_started(floor_number: int, floor_seed: int, dungeon: Dictionary)`
- `run_ended(won: bool, reason: String)`

Emit `run_started` only after a valid dungeon has been generated and the run has been initialized. Emit `run_ended` only after the completed run record is saved successfully.

### 7.4. Combat, Player, and Enemy APIs

**Modules:** `scripts/combat/`, `scenes/player/`, and `scenes/enemies/`

**Responsibilities:** Combat resolves attacks. Player and enemy entities own their health and alive/dead states.

#### Public functions

`resolve_attack(attacker: Node, target: Node, base_damage: int) -> Dictionary`

Attempts to resolve an attack and returns:

- `ok: bool`
- `error: String`
- `damage: int`
- `target_hp: int`

Invalid targets, defeated targets, or invalid damage values must be handled safely without unintended health changes.

`take_damage(amount: int, source: Node) -> Dictionary`

Implemented by damage-receiving entities. Applies damage and returns:

- `ok: bool`
- `hp: int`
- `defeated: bool`

Health must not fall below zero.

Player healing API:

`heal(amount: int) -> Dictionary`

Player is the sole owner of its HP state and HP mutation logic. Other modules, including Inventory and Item Effect, must not modify Player HP directly; healing Consumables must request healing through this API.

The amount must be a positive integer. An invalid amount fails without changing HP and returns `ok: false` with a non-empty descriptive `error` string; no new error code is defined for this case. If healing does not increase Current HP, including when it is already at `max_hp`, the operation fails with `ok: false` and a non-empty descriptive `error` string; no error code is defined here. Otherwise, healing succeeds with `ok: true` and an empty `error`. The amount applied is clamped so Current HP does not exceed `max_hp`; an amount greater than the missing HP still succeeds if it increases Current HP.

The result uses the shared `Dictionary` convention with `ok: bool` and `error: String`.

Player equipment-effect APIs:

- `validate_max_hp_effects(effects_by_source: Dictionary) -> Dictionary`
- `set_max_hp_effects(effects_by_source: Dictionary) -> Dictionary`

The effect map is keyed by a non-empty source ID (`String`) and contains effect dictionaries. `validate_max_hp_effects()` validates the complete proposed effect set without changing HP. `set_max_hp_effects()` validates and applies the complete active effect set. Both APIs return the shared `{"ok": bool, "error": String}` convention. Success returns `{"ok": true, "error": ""}`. Invalid effects fail with `{"ok": false, "error": "invalid_effect"}` and preserve Player HP state and HP effects.

Player HP getters:

- `get_current_hp() -> int`
- `get_max_hp() -> int`

#### Signals

Entity signals:

- `health_changed(current_hp: int, max_hp: int)`
- `died(source: Node)`

Player signal:

- `max_hp_changed(max_hp: int)`
- `cell_changed(old_cell: Vector2i, new_cell: Vector2i)` — emitted whenever the player moves to a new grid cell (in addition to `moved(cell)`).

Player 8-directional movement & projectile attack:

- `try_move(direction: Vector2i, allow_diagonal: bool = false) -> Dictionary` and `try_move_8dir(direction: Vector2i) -> Dictionary`: support 8-directional grid movement (combining WASD/arrow inputs) while preserving 4-directional default behavior for `try_move(direction)`. Diagonal movement checks both orthogonal neighbor cells to prevent corner-cutting through walls or locked doors.
- `step_tick(delta, direction, attack_pressed, dash_pressed=false, aim_dir=ZERO) -> Dictionary`: fixed-tick gameplay API for live and replay input. Dash is edge-triggered, lasts 9 ticks, moves at most 2 cells, respects passability/corner-cutting/locked doors/occupancy, and uses a 48-tick cooldown. Aim is a normalized integer 8-direction vector; neutral Aim preserves auto-targeting.
- `is_dashing() -> bool`, `get_dash_cooldown_remaining() -> float`, and `get_dash_cooldown_ticks() -> int`: expose Dash fixed-tick state to Main and tests.
- `set_facing_direction(direction: Vector2i) -> bool`: accepts any non-zero 8-directional unit vector.
- `set_cell_blocked_checker(checker: Callable)` / `set_locked_doors(cells: Array)`: allow Room logic to block cells (e.g., locked doors) for both Player movement and projectile flight.
- `fire_projectile(...) -> Dictionary` (`scenes/combat/projectile.gd`, `Projectile`): fires toward the locked target's tile center or along the eight-way facing direction at `15.0` cells/sec, up to `8.0` cells. Lock-on and projectile flight check the same tile crossings, including both side tiles at a corner. Hits use `CombatManager.resolve_attack(...)` with `get_attack_damage()`.

Combat signal:

- `attack_resolved(attacker: Node, target: Node, damage: int)`

An entity emits `health_changed(current_hp, max_hp)` only when its current HP actually changes. The emitted values reflect the updated state. No signal is emitted when an operation fails or leaves current HP unchanged. Entities emit `died` once when they transition from alive to defeated. Combat emits `attack_resolved` after a successful attack. The entity's `died` signal is the authoritative notification that it has been defeated; Combat must not emit a duplicate death event.

The Player emits `max_hp_changed(max_hp)` only when its Max HP changes. If an operation changes both Max HP and Current HP, the Player emits both `max_hp_changed` and `health_changed`; a Max HP change alone does not emit `health_changed`.

For equipment effects, `max_hp_changed(max_hp)` emits only when Max HP changes. `health_changed(current_hp, max_hp)` emits only when Current HP changes.

Cooldowns, attack range, and damage calculation must follow the gameplay rules agreed by the team.

#### Boss Encounter Contract (Issue #35)

- `Boss` (`scenes/enemies/boss.gd`, extending `Enemy`) represents the dungeon Boss with `BOSS_MAX_HP = 1200`, `BOSS_ATTACK_DAMAGE = 12`, and `BOSS_DETECTION_RANGE = 16`, using the same `setup()`, `setup_ai()`, `take_damage()`, `CombatManager.resolve_attack()`, and single-emission `died(source)` contract.
- `DungeonGrid.from_dungeon()` optionally reads `boss_cell` (defaulting to `Vector2i(-1, -1)` when omitted by minimal test fixtures) and validates walkability when provided.

### 7.5. Inventory API

**Module:** `scripts/inventory/`

**Responsibility:** Manage item IDs and quantities, inventory capacity, and item-use rules. Item metadata is provided by the Item Database and is not duplicated in inventory entries. The Equipment Manager must use Inventory's public API for item transfers and must not directly modify Inventory state.

Items are identified by stable string IDs.

#### Public functions

`add_item(item_id: String, amount: int = 1) -> bool`

Adds the specified quantity of an item. Returns `false` if the operation cannot be completed.

`remove_item(item_id: String, amount: int = 1) -> bool`

Removes the specified quantity. If the item or quantity is invalid or insufficient, the operation must fail without changing the inventory.

`get_items() -> Array`

Returns the inventory snapshot as entries with exactly this structure:

`{ "item_id": String, "amount": int }`

The order of entries must be stable. Entries contain no Item Definition metadata; callers retrieve metadata from the Item Database.

`get_item_count(item_id: String) -> int`

Returns the total quantity of the specified item.

`get_max_slots() -> int`

Returns the current inventory capacity.

`get_used_slots() -> int`

Returns the number of occupied inventory slots.

`upgrade_capacity() -> Dictionary`

Increases capacity from 12 to 14 slots, then to a maximum of 16 slots. A run allows at most two successful upgrades. The result uses `ok: bool` and `error: String`; a failed upgrade must not change capacity or the upgrade count. No additional error codes are defined here.

`use_item(item_id: String, user: Node) -> Dictionary`

Attempts to use an item and returns:

- `ok: bool`
- `error: String`
- `item_id: String`
- `consumed: bool`

Immediate healing use validates the item and full-HP state, commits consumption without publishing Inventory signals, requests the effect through the Player's `heal(amount)` API, then publishes the resulting Inventory state and `item_used` signal after the effect is processed.
If healing fails and no public Inventory mutation occurred during the effect call, Inventory restores the consumed item internally without publishing `inventory_changed`. If a public Inventory mutation or Run reset occurred synchronously, Inventory does not overwrite callback-authoritative state.
Inventory and Item Effect must not modify Player HP directly.

While Inventory is paused, `queue_consumable_use(item_id: String, user: Node) -> Dictionary` consumes one eligible item and enqueues one immutable effect request. It rejects a full-HP healing request immediately without consuming or queueing.
`flush_deferred_effects(user: Node) -> Dictionary` applies queued effects in FIFO order when Inventory resumes. Full-HP or other effect failures remove the failed entry exactly once and do not block later entries.
`get_deferred_effect_count() -> int` reports the current queued-effect count.
The queue is Run-scoped and is cleared when a successful Run start is announced by `run_started(seed, dungeon)`.

Reset run-scoped inventory state only in response to `run_started(seed, dungeon)`, which is emitted after a new run or replay has successfully started. Reset the item collection, capacity to 12 slots, capacity-upgrade count to zero, and hotbar assignments. Assignments carry across floors. Keys 1–4 use assigned items during play and queue their effects while the inventory is open. Chest and result popups and replay block the shortcuts.

#### Signals

- `inventory_changed(items: Array)`, where `items` is the stable `get_items()` snapshot described above.
- `item_used(item_id: String, result: Dictionary)`
- `deferred_effect_applied(request_id: int, item_id: String, result: Dictionary)`
- `deferred_effect_failed(request_id: int, item_id: String, result: Dictionary)`

Emit `inventory_changed` after a successful inventory modification. Emit `item_used` after an item-use attempt has been processed.
For accepted deferred requests, emit `inventory_changed` immediately after consumption and queue insertion, then emit `item_used` with `queued: true`. Deferred effect outcome signals are emitted when FIFO processing removes each entry, whether it succeeds or fails.

### 7.6. Equipment Manager API

**Module:** `scripts/inventory/`

**Responsibilities:** The Equipment Manager owns equipment state, slot availability and reservations, and equipment validation. The Item Database provides Item Definitions and metadata but does not decide or perform equipment operations. Inventory owns item quantities; the Equipment Manager must coordinate transfers through Inventory's public API rather than accessing or modifying Inventory state directly.

#### Item Definition metadata

Item Definitions distinguish `item_type` from `tags`. `item_type` is the primary item classification, with examples including `equipment`, `consumable`, `quest`, and `material`. Tags support flexible filtering and do not replace metadata required for equipment logic. Equipment compatibility metadata includes:

- `allowed_slot_types`: slot types the item may use.
- `slots_required`: number of equipment slots the item occupies.

Do not use `is_two_handed`; `slots_required` defines the number of slots an item needs. The Item Database provides metadata only and does not validate compatibility or calculate or apply effects.

Item Definitions may contain an `effects` collection. The official effect schema for the current scope is limited to exactly five fields:

| Field | Required type/value |
|---|---|
| `type` | `String`, exactly `"stat"` |
| `stat` | `String`, exactly `"max_hp"` |
| `operation` | `String`, exactly `"add"` |
| `value` | Positive `int` |
| `hp_behavior` | `"increase_max_only"` or `"increase_max_and_current"` |

Example:

```gdscript
{
	"type": "stat",
	"stat": "max_hp",
	"operation": "add",
	"value": 20,
	"hp_behavior": "increase_max_and_current",
}
```

The current supported scope contains only:

- Stat: `max_hp`
- Operation: `add`
- HP behavior: `increase_max_only` or `increase_max_and_current`

No additional supported stats, operations, or HP behaviors are defined by this contract.

The relationship between the existing `category` field and `item_type` is not defined by this contract.

#### Equipment slots

The Equipment Manager owns the player's equipment slots and their availability and reservation state. The initial slots are:

| Slot ID | Slot type |
|---|---|
| `weapon_1` | `weapon` |
| `weapon_2` | `weapon` |
| `helmet` | `helmet` |
| `armor` | `armor` |
| `boots` | `boots` |
| `accessory_1` | `accessory` |
| `accessory_2` | `accessory` |

Additional slots may be added during a run through gameplay effects, buffs, items, or future mechanisms. Each slot has a unique `slot_id` and a `slot_type`; a newly added slot is available and empty and must not change existing equipment. The MVP does not support removing slots. The Equipment Manager identifies compatible slots based on `allowed_slot_types` and `slots_required`, and reserves occupied slots so they cannot be used by another item.

The API for adding slots and the public API for retrieving slot definitions are not defined here.

#### Public functions

`equip_item(item_id: String, slot: String) -> Dictionary`

`unequip_item(slot: String) -> Dictionary`

`get_equipment() -> Dictionary`

Equip and unequip results use the shared `ok: bool` and `error: String` convention. No Equipment-specific error-code list is defined here. The exact `get_equipment()` snapshot structure is not defined; callers must not assume particular fields.

The Equipment Manager validates that the item exists, can be equipped, and is compatible with an available slot or set of slots. Validation uses Item Database metadata and current equipment and reservation state.

Equip, unequip, replace, and their Inventory transfers must be atomic. If an operation fails, Inventory and Equipment must remain in their pre-operation states; no item may be lost or left in a partially changed state. A replaced item must be returned to Inventory as part of a successful operation. If a safe transfer or replacement cannot be completed, the operation fails without partial mutation. The modules must use their public interfaces; no transaction API or direct internal-state access is defined by this contract.

For a rejection from `set_max_hp_effects()`, the approved compensating rollback mechanism is Option A:

- The mechanism is private to `EquipmentManager` and Inventory batch APIs; it does not add a public transaction or rollback API.
- Before committing the Inventory batch and resulting Equipment state, `EquipmentManager` retains the pre-operation Inventory quantities, Equipment state, effect-source mappings, and `_next_effect_source_id`.
- If `set_max_hp_effects()` rejects the resulting effect set, `EquipmentManager` restores Inventory quantities with compensating `preflight_transfer_batch()` and `commit_transfer_batch()` operations.
- It restores the pre-operation Equipment item mapping, effect-source mapping, and `_next_effect_source_id`.
- `_inventory_mutation_version` may increase as Inventory state changes during compensation; exact restoration of that private version is not required.
- Failed equipment changes publish no Inventory success mutation signal, `equipment_changed`, `equipment_slots_changed`, or Player HP success signal.
- Compensation must be verified by checking restored Inventory quantities for every item ID represented in the before/after snapshots.
- If compensating Inventory restoration cannot be completed or verified, the operation returns `rollback_failed` and explicitly reports that the original operation was not fully rolled back. It must not report or claim success.

Player owns an explicit Combat-state contract: `start_combat()`, `end_combat()`, `is_in_combat()`, and `combat_state_changed(is_in_combat: bool)`. The existing `main.gd` implementation calls `player.start_combat()` when an enemy enters its aggro state and starts an end-combat grace countdown when the combat group is empty; `player.end_combat()` ends the state after the countdown or during run reset. `Player.reset_hp()` also calls `end_combat()`. These existing APIs and calls do not belong to EquipmentManager. Future encounter-specific rules, boss behavior, and broader encounter-driven gameplay remain separate combat/enemy scopes. EquipmentManager enforces an `in_combat` failure in `equip_item()` and `unequip_item()`, covering replacement, Accessories, dynamic slots, and same-item equip calls. Combat detection and encounter lifecycle remain outside EquipmentManager's responsibility.

#### Signals

- `equipment_changed`
- `equipment_slots_changed`

Both signals have no payload. Emit `equipment_changed` only after a successful operation actually changes equipment state. Emit `equipment_slots_changed` only when the slot list actually changes. Do not emit either signal after a failed operation or when its corresponding state remains unchanged. If both states change, both signals may be emitted after the complete state update.

#### Equipment effects and Player integration

The Equipment Manager aggregates effects from active equipment and coordinates their updates when equipment changes. Effects must reflect the complete current equipment state without repeated application or stale effects. Player/Stat handling owns applying effects to Player stats; the Equipment Manager must not directly modify Player stat internals.

The approved integration API is:

- `validate_max_hp_effects(effects_by_source: Dictionary) -> Dictionary`
- `set_max_hp_effects(effects_by_source: Dictionary) -> Dictionary`

Before an equipment mutation, the Equipment Manager must validate:

- the Inventory batch; and
- the complete resulting active equipment-effect set through `validate_max_hp_effects()`.

After validation, the Equipment Manager supplies the complete active effect set to the Player through `set_max_hp_effects()`. The Player validates the complete set again, recalculates `Max HP` from base stats plus active effects, and updates Current HP according to the effect behaviors.

Equipment effect aggregation uses one contribution per active effect source:

- All valid effects that affect `max_hp` are added together.
- A multi-slot item has one effect source even if it occupies multiple equipment slots.
- Re-equipping or replacing equipment must produce the resulting source/effect set once, not stack duplicate contributions.
- Player base Max HP is independent of equipment effects.
- The Player recalculates `Max HP = base Max HP + sum(active equipment effects)` whenever `set_max_hp_effects()` receives the complete active set.

If `validate_max_hp_effects()` or `set_max_hp_effects()` rejects the update, the operation is a failure:

- Inventory state, Equipment state, and Player HP/effects must remain synchronized and unchanged.
- No Inventory success mutation signal, `equipment_changed`, `equipment_slots_changed`, or Player HP success signal may be published for that failed operation.
- Where `set_max_hp_effects()` rejection occurs after an Inventory batch commit, apply the approved Option A compensating rollback described above. Return `rollback_failed` instead of `effect_sync_failed` if Inventory compensation cannot be completed or verified.

Max HP effects use the following behaviors:

- `increase_max_only` increases Max HP without changing Current HP.
- `increase_max_and_current` increases Max HP and Current HP by the same amount.

When removing effects decreases Max HP, Current HP must not be increased automatically and must be clamped if it exceeds the new Max HP. Emit `max_hp_changed(max_hp)` when Max HP changes. Emit `health_changed(current_hp, max_hp)` only if Current HP also changes, including when clamping lowers it.

#### Unresolved contract details

- `get_equipment()` snapshot fields.
- Public APIs for retrieving slot definitions and adding dynamic slots.
- The relationship between `category` and `item_type`.

#### Scope Boundaries

The shared contracts in this section define APIs, metadata, module ownership, validation, state management, and integration boundaries.

The following are outside the scope of Issue #5 shared contract updates:

- Shield blocking mechanics.
- Bow charging and shooting mechanics.
- Combat implementation or dual-wield mechanics.
- Damage formulas, stat scaling, or combat balance.
- A complete item catalog.
- Target-dependent Key or Quest item behavior.
- An exact `get_equipment()` snapshot structure that has not been agreed upon.

These behaviors require a separate agreed contract or scope before implementation.

#### Implementation/Testing Implications

Implementations based on these contracts must verify that:

- Equipment state and slot reservations remain valid.
- Equip, unequip, and replace operations are atomic and do not lose items.
- Item types, slot requirements, and compatibility are validated using metadata.
- Equipment effects stay synchronized without repeated application or stale effects.
- Equipment signals emit only when the corresponding state actually changes.
- Max HP and Current HP signals follow their defined emission conditions.
- Adding dynamic slots does not affect existing equipment.

### 7.7. UI and Main Game Integration

**Modules:** `scenes/ui/` and `scenes/main/`

**UI responsibility:** Display game state and forward player actions to the appropriate module.

**Main Game responsibility:** Initialize gameplay, coordinate modules, and connect relevant signals without duplicating module logic.

The UI must support the following interactions:

- Display the current seed, player health, inventory, and run status.
- Request item use through the Inventory API.
- Request equip and unequip operations through the Equipment API.
- Request replay through Run Management.
- Display generation errors, victory, and defeat.

The main game flow is:

1. Request a new run through Run Management.
2. Check the returned result and stop initialization if it failed.
3. Use valid dungeon data to construct the dungeon scene and place the player and boss (`Main.spawn_boss()` places the single `Boss` at `dungeon["boss_cell"]`, kept separate from the regular enemy registry).
4. Connect the required entity, inventory, equipment, and run signals.
5. Open stairs on the intermediate floors when their boss dies. Defeating the final boss calls `RunManager.end_run(true, "boss defeated")`. Player death calls `RunManager.end_run(false, "player died")`.
6. Initialize a fresh run when replay is requested, freeing any previous Boss and spawning a fresh Boss at `boss_cell`.

Equipment signals have no payload. Consumers may request equipment state through `get_equipment()`; its snapshot structure and the public API for retrieving slot definitions remain unresolved. The UI must not implement generation, combat, inventory, or equipment rules itself.

### 7.8. API Verification and Change Control

Before merging module implementations, the team should verify that:

- Function signatures, return structures, and signal definitions match this section.
- Failure cases are handled without unintended state changes.
- Equipment compatibility uses Item Database metadata and slot reservations.
- Equip, unequip, replace, and Inventory transfers are atomic and do not lose items.
- Equipment signals emit only after their corresponding state actually changes and have no payload.
- Equipment effects remain synchronized with equipment state without direct mutation of Player stat internals.
- `max_hp_changed` emits only when Max HP changes; `health_changed` emits only when Current HP changes.
- Dungeon generation is deterministic for the same seed and configuration.
- Integration tests cover interactions between the major modules.

Any change to a shared function signature, return structure, signal, or module responsibility must be discussed and documented before dependent implementations are updated.

### 7.9. Room & Map API

- Implementation owner: Nguyễn Thanh Hùng.
- Files: `scripts/generation/room_grid_generator.gd`, `scripts/rooms/room_types.gd`, `scripts/rooms/room_controller.gd`; details in `docs/dungeon-generation.md` §9.

Connection points (wired in `main.gd`):

| From | To | Mechanism |
|---|---|---|
| Player | Room | `Player.moved(cell)` / `Player.cell_changed(old_cell, new_cell)` -> `RoomController.on_player_moved(cell)` |
| Room | Enemy | Enemies of a room stay dormant (`process_mode` disabled) until `room_entered(room_index)`; spawned enemies are registered with `register_enemy(instance_id, room_index)` |
| Enemy | Room | `Enemy.died` -> `RoomController.on_enemy_died(instance_id)` |
| Main | Room | Enemy waves (#71): eligible normal combat rooms spawn exactly two waves of seeded enemies each. The roll is 2–4 plus one per floor beyond the first, capped at six. Variable shapes scale the roll by usable floor area (minimum two on floor 1, three on later floors) and exclude unsafe spawn cells near the player, traps or door approaches. Main uses `hold_room_clear(room_index)` while the encounter is pending and `release_room_clear(room_index)` only after every final-wave enemy is registered. Wave 2 starts only after every Wave 1 enemy dies. While held, the room does not clear (doors stay locked) even with 0 living enemies. START, TREASURE, BOSS and SHOP exclude normal waves. Holds are dropped by `setup()` and `unlock_all_rooms()`. |
| Room | Player / Enemy | Locked doors are a runtime overlay on `DungeonGrid` (`set_cell_locked`) and optional `set_cell_blocked_checker` hook on `Player`; `is_walkable()` / `is_cell_passable()` returns false on them, so movement and projectile flight are blocked without Player or Enemy knowing about rooms |

Signals: `room_entered(room_index)`, `player_cell_changed(cell)`, `room_locked(room_index)`, `room_cleared(room_index)`, `doors_changed()`.

`RoomController.hold_room_clear()` and `release_room_clear()` control whether an empty combat room can clear. `setup()` and `unlock_all_rooms()` drop these holds.

Treasure and shop rooms get no enemies or door locks. In room-grid runs the camera follows the player. The renderer keeps visited rooms, their walls and explored passages free of mist for the rest of the floor, independently of the camera's view bounds.

### 7.10. Shop and coin economy (Issue #132)

- `ShopCatalog.roll(floor_seed, room_index, floor_number)` returns four entries with ID, Vietnamese name, description, price, icon and stock. Equipment uses the existing `EquipmentRewards` definitions, and combat offers refer to `TreasureChoice` IDs. The four entries are a healing potion, a seeded choice of explosive or speed flask, equipment and one combat offer. Each potion entry has stock two and the equipment and combat offer have stock one. Each successive floor adds three coins to each price.
- `ShopMerchant` holds the floor's stock and interaction cell, marked solid in `DungeonGrid`. The merchant is revealed on entry to the shop room. `Main.apply_shop_action()` checks the room and adjacency and invokes `ShopMerchant.buy()` for both live play and replay.
- `RoomRewardManager.spend_coins(amount, grant)` checks available coins and calls an optional synchronous grant before debiting and emitting `coins_changed`. Reentrant spends are guarded. The grant uses atomic Inventory addition or `TreasureChoice.apply_offer()`. A refused grant leaves stock, inventory, HP and coins unchanged. Successful potion/equipment purchases increment `items_collected` in both play and replay.
- `ShopUI` inherits the pixel theme and pauses the tree like the chest modal, with mouse buttons, keys 1–4 and Esc/F. Main blocks other modals, hotbar usage and mouse camera look while shopping. New floors rebuild stock from the floor seed and keep the coin balance via the reward manager.
- Shop-enabled runs give eligible enemy deaths a separate floor-seeded stream per enemy for a 60% coin roll and a mutually exclusive 8% heart / 6% potion roll. Self-detonating Exploders and summoned boss minions skip this stream. Crates retain the 15% healing potion roll and original coin/heart loot. On a healing potion miss, a separate floor-seeded crate stream gives a 6% marginal chance for each of the two new flasks, mutually exclusive. Room-clear rewards retain the original 1–3 coins and healing/equipment rolls. Intermediate bosses drop ten additional coins.
- Room clears queue their room index in `RoomRewardManager`. At the end of a fixed tick, if the player is alive, the manager removes all coins in those rooms, updates the balance and emits a single pickup signal. A 0.3-second visual tween follows the player and cannot alter gameplay state. Healing and equipment still use cell-entry pickups. See the [measured economy](dungeon-generation.md#shop-economy-issue-132).

### 7.11. Consumable flasks and hotbar

- `HudIcons.item_icon()`, `item_info()` and `tooltip()` are the single source for item pictures, short names and effect text. Hotbar, inventory, chest and shop all use them; `ItemSlotButton` draws the shared square slot (picture, quantity, key and timer). New items need an entry there.
- `ItemData.consumable_effect()` validates the single effect dictionary for both inventory use and hotbar assignment. The registered effects are `heal`, `explosion` (damage, range and radius) and `speed_boost` (multiplier and tick duration). All three items stack in groups of three.
- The existing `use`, `hotbar_use`, `queue_use` and `flush_uses` actions carry consumable requests. Inventory-paused speed and healing uses consume a unit and enter the existing deferred queue. Explosive flasks require active play, so a deferred throw is refused before consumption.
- An accepted explosive flask request is queued on Player until the next unfrozen fixed tick. Player creates a grid-aware Projectile using the aim resolved in that tick, including the recorded free-aim vector. The projectile travels at the usual 15 cells/sec, expires at six cells or detonates on contact with a target or solid. A blocking tile keeps the blast center on its near side.
- Main snapshots damageable targets and crates in a 1.5-cell radius, checks grid line of sight (including diagonal corners and projectile room boundaries), then applies 30 damage through CombatManager in cell order (y, x, candidate order for overlaps). Visible crates break in the same explosion. The owner is excluded, and the visual explosion, impact sound and shake reuse the combat feedback system.
- Speed boost multiplies the existing minimum slow factor by 1.4. The 480-tick countdown advances once per fixed tick, including hitstop, and a fresh use restarts it. The boost and pending throws clear on floor setup and run reset. Pause freezes the countdown.
- With `shop_rooms` enabled, successful potion pickups, chest grants and shop purchases assign an unassigned consumable to the first empty hotbar slot. This deterministic assignment is reconstructed during replay without recording `hotbar_assign`. Manual assignments retain their recorded actions. During play, the mouse button over a hotbar slot uses the item and suppresses held attack until release. In Inventory, a click selects the slot for assignment.

### 7.12. Playable characters and melee (Issue #146)

- `PlayerCharacters.CHARACTERS` holds each character's stats, look, attack kind, dash length and the offers that would do nothing for them. The start menu, Player, chests and shop read this table.
- The chosen ID is the run config key `character`. A missing key means `ranger`, so older records, checkpoints and their rewards are unchanged and `GAMEPLAY_VERSION` stays the same. `RunConfigValidator` rejects unknown IDs. `PlayerRunReset` applies the character before resetting HP; Play Again, restart, Continue and replay reuse it.
- `Player.swing_melee()` runs inside the fixed tick in place of `fire_projectile()`. `MeleeAttack.arc_cells()` returns the front cell, its two neighbours and the player's own cell, without locked doors, other rooms or closed diagonal corners. Three swings within 60 ticks of each other form a combo whose third hit deals 1.5 times the damage.
- `Main` receives `melee_swung` / `melee_dashed`, collects the living enemies on those cells before applying damage, and hits each once through `CombatManager`. Swings also damage crates.
- The warrior's dash covers up to three cells. It crosses living enemies, stops at walls, crates and locked doors, and lands on the last free cell. It uses the existing dash input, cooldown and invulnerability.

### 7.13. Room status and locked gates

- `DungeonRenderer` gives the terrain an explicit background Z layer and draws a closed wooden gate in the tileset palette for each contiguous run of locked door cells, using `RoomController.doors_changed` and the grid lock overlay. Gate drop, rise, dust and rattle run in `_process`. Reduced motion shows the closed gate immediately. Pillars keep their foot-based Y-sort and occlusion fade, with a stone base that marks the solid cell.
- A refused `Player.try_move()` step emits `locked_door_bumped` when its target or a diagonal side is locked. Main uses the HUD status line to rate-limit the localized hint, gate rattle and sound. Room clear removes the hint.
- `RoomEnemyCounter` receives room entry, registered enemies, removals and successful wave spawns from Main. It keeps enemy IDs and idle atlas portraits for the current wave, including enemies added during combat. Its capped, mouse-transparent panel fits between the player HUD and minimap, and briefly shows the localized clear message. The boss room uses its existing boss bar.
- Room status is presentation state reconstructed during play and replay. Its timers use rendered frames and the gameplay versions, inputs, RNG and fixed-tick logic stay the same.

## 8. Dungeon Validity and Testing Strategy

A generated dungeon is valid only when it satisfies the complete requirements in Sections 5.3 and 7.2.

Initial validity requirements:

- Configuration values are positive integers, with `min_rooms <= max_rooms` and `min_room_size <= max_room_size`; room dimensions do not exceed map dimensions.
- The grid dimensions match configuration and contain only `0` for walls and `1` for walkable tiles. Variable room-grid dimensions follow the seed-derived column widths and row heights.
- Room count is within the configured range; rooms are in bounds, within configured size limits, and non-overlapping.
- `start_cell` and `boss_cell` are distinct, in bounds, and walkable.
- The boss and every walkable tile are reachable from the start using four-direction movement.
- The same seed, configuration, generator version, and compatible Godot environment produce identical `tiles`, `rooms`, `start_cell`, and `boss_cell`, with stable room ordering.

### 8.1 Unit Testing

Unit tests should verify individual generation functions, room creation, corridor creation, random-number initialization, and dungeon data structures.

### 8.2 Property Testing

The default room-grid property test covers 1,000 run seeds on all three floors. It checks connectivity, bounds, room overlap, floor-specific room counts, shape diversity, door geometry, and exactly one start and boss room per floor. First-floor placement checks also verify that carved corners contain no objects, solid obstacles preserve connectivity, reserved prop cells stay free and safe wave spawn candidates exist.

Failed test cases should record the seed and configuration so that the failure can be reproduced.

### 8.3 Determinism Testing

Run the generator at least twice using the same seed and configuration. Compare the resulting dungeon data to verify that the results are identical.

### 8.4 Integration Testing

Integration tests should verify that the game can consume generated dungeon data and initialize the player and boss at valid positions.

Testing should be incorporated into development rather than postponed until the project is complete.

## 9. Initial Performance Targets

The following performance targets are provisional and must be validated through measurement.

| Metric | Initial Target |
|---|---|
| Benchmark dungeon size | 50 × 50 tiles |
| Number of test seeds | 1,000 |
| Average generation time | Below 100 ms |
| P95 generation time | Below 200 ms |
| Successful-output validation | 100% of successful outputs pass the validator |
| Determinism | Identical layouts for repeated runs with the same seed and configuration |

### 9.1. Benchmark Methodology

Benchmarking measures generation, validation, and retries, excluding full game startup, scene initialization, and rendering.

For each test seed, the benchmark generates three room-grid floors or one BSP floor. It times generator calls, including internal validation and retries, and checks the returned floor separately. Each preset reports time, success and validation counts, attempts, retries, and memory deltas. [Benchmark methodology and measured results](benchmark.md)

The average generation time and P95 generation time should be calculated from the recorded measurements. The P95 represents the generation time at the 95th percentile of the measured results.

The same seed set and configuration should be used when comparing different implementations of the generator.

### 9.2. Validity and Determinism

Every generated dungeon in the benchmark seed set must satisfy the validity requirements defined in Section 5.

All successful outputs must pass validation. The seed success rate is the percentage of tested seeds generating valid dungeons within the attempt limit. Record final seed failures separately from failed attempts. The minimum seed success rate remains open.

For determinism testing, repeated runs with the same seed/configuration must produce identical `tiles`, `rooms`, `start_cell`, and `boss_cell` under the same generator version and compatible Godot environment. Room ordering must be stable.

### 9.3. Environment and Reporting

Each benchmark report must document:

- Godot engine version.
- Hardware and operating system used for testing.
- Dungeon generation configuration.
- Test seed set.
- Number of measured generations.
- Average and P95 generation times.
- Number of successful outputs that pass validation, generation failures, and failed attempts.
- Number of retries, where applicable.

These values are targets, not measured results. If the implementation does not meet them, the team should investigate the cause and revise the implementation or targets based on measured evidence.

## 10. Architecture Principles

The project follows the following architectural principles:

1. **Separation of Concerns:** Each module has a clearly defined responsibility. Dungeon generation, combat, inventory, run management, and user interface logic should remain separate.

2. **Reproducibility:** Dungeon generation must be controlled by the seed and the complete generation configuration. The same seed and configuration must produce the same dungeon under the same generation implementation and relevant engine behavior.

3. **Testability:** Core game logic, especially dungeon generation and validation, should be testable independently of visual rendering and scene initialization whenever practical.

4. **Explicit Interfaces:** Module APIs, input and output data, error handling, and signals must be agreed upon before parallel implementation.

5. **Controlled Dependencies:** Modules should communicate through documented interfaces rather than accessing each other's internal state unnecessarily.

6. **Dungeon Validity:** Every successfully generated dungeon must satisfy the defined validity requirements, including valid starting and boss positions, in-bounds rooms and corridors, and a reachable boss room.

7. **Incremental Development:** The architecture should support implementation and testing in small steps. Changes should be based on evolving requirements, test results, and implementation evidence.

8. **Traceability:** Architectural decisions and module responsibilities should remain consistent with the project requirements, MVP scope, and acceptance criteria.

## Upgrade cores and level progress

The optional boolean run config key `upgrade_cores` enables the progression rules
for new games from the menu. Configurations without the key or with false keep
the legacy combat boons and initially available Q/E skills. GAMEPLAY_VERSION is 20, see section 6.

- `scripts/progression/level_progress.gd` tracks level, XP and pending choices.
  Starting at level 1, each level costs 5 + 2 × (level − 1) earned coins.
  RoomRewardManager emits coins_earned for floor pickups and cleared-room sweeps;
  spending coins, chest pouches and the fallback heal card do not change XP.
- `scripts/progression/upgrade_cores.gd` defines the 16 cores, caps, character
  restrictions, fallback cards and localized effects. Its independent RNG uses
  the original run seed and the pending level (level − pending + 1).
- Player owns core levels and derives combat, HP, movement and active skill
  statistics from them. PlayerRunReset clears levels for new runs. LevelProgress,
  player cores and coin balance carry over across floors.
- Main opens LevelUpUI after completing the fixed tick and pauses gameplay.
  A successful selection records `{"type": "core", "index": n}` at the next tick
  (index 0–2). Replay recomputes the cards and applies the action before that
  tick's movement and attacks. Continue reconstructs progression by replaying
  the saved inputs and actions, then opens the modal for any pending choices.
- Chest and merchant combat offers map to the corresponding core when enabled.
  A capped core grant fails atomically, preserving both coins and stock.
- New games also set `merchants: false` and `equipment: false`; a missing key means
  true, so older records keep shops, gear and item chests. `shop_rooms` stays true
  because it also controls enemy drops and the coin sweep. Without merchants the
  shop room stays a combat room and the other room types do not change. Without
  equipment, rooms drop no gear, the bag hides its slots and holds flasks only.
- With cores on and equipment off, a treasure chest gives one core through the same
  LevelUpUI. Its cards use their own RNG stream (run seed, room, floor) and the cores
  owned when the chest is opened. The choice is recorded as the existing `offer`
  action, so replay and Continue need no new action type.
