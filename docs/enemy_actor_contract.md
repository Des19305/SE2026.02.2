# Enemy Actor Contract — Issue 10 (#25)

This document records the finalized module APIs, lifecycle guarantees, and scope boundaries for the **Reusable Grid-Based Enemy Actor** (`Issue 10` / GitHub `#25`), building on `docs/architecture.md` (Section 7.4) and PR #22.

---

## 1. Initialization Contract (`Enemy.setup`)

### Signature

```gdscript
func setup(new_grid: DungeonGrid, target_cell: Vector2i, initial_hp: int) -> Dictionary
```

Parameter order matches `Player.setup(new_grid: DungeonGrid)` by placing `new_grid` first. Initial HP must be supplied explicitly by the caller or test fixture (no enemy-specific balance defaults).

### Validation Rules

`Enemy.setup(...)` validates preconditions in order:

1. **No re-initialization:** If `_initialized` is already `true`, return `{"ok": false, "error": "already_initialized"}`.
2. **Grid presence:** If `new_grid == null`, return `{"ok": false, "error": "grid is null"}`.
3. **Positive HP:** If `initial_hp <= 0`, return `{"ok": false, "error": "initial_hp must be positive"}`.
4. **In-bounds cell:** If `not new_grid.in_bounds(target_cell)`, return `{"ok": false, "error": "target cell is out of bounds"}`.
5. **Walkable cell:** If `not new_grid.is_walkable(target_cell)`, return `{"ok": false, "error": "target cell is not walkable"}`.

### Atomic Failure Guarantees

- On any validation failure, `Enemy` state (`grid`, `cell`, `_current_hp`, `_max_hp`, `_is_dead`, `_initialized`, `position`) remains completely unchanged.
- On success, `Enemy` stores `grid`, `cell`, `_max_hp = initial_hp`, `_current_hp = initial_hp`, `_is_dead = false`, `_initialized = true`, updates `position = grid.cell_center(cell)`, calls `queue_redraw()`, and returns `{"ok": true, "error": ""}`.

---

## 2. Health, Combat & Signal Contract

### Public Getters

- `get_current_hp() -> int`: Returns current HP (`0` when uninitialized or defeated).
- `get_max_hp() -> int`: Returns maximum HP (`0` when uninitialized).
- `get_cell() -> Vector2i`: Returns the enemy's current grid cell (also exposed via the `cell: Vector2i` property for `CombatManager._get_cell()`).
- `is_initialized() -> bool`: Returns whether `setup(...)` has succeeded.
- `is_alive() -> bool`: Returns `_initialized and not _is_dead and _current_hp > 0`.

### Damage Contract (`take_damage`)

```gdscript
func take_damage(amount: int, source: Node = null) -> Dictionary
```

- **Rejection cases (no state mutation, no signals emitted):**
  - Uninitialized (`not _initialized`): `{"ok": false, "hp": _current_hp, "defeated": _is_dead, "error": "Enemy is not initialized"}`
  - Non-positive damage (`amount <= 0`): `{"ok": false, "hp": _current_hp, "defeated": _is_dead, "error": "Damage amount must be positive"}`
  - Already defeated (`_is_dead or _current_hp <= 0`): `{"ok": false, "hp": 0, "defeated": true, "error": "Enemy is already defeated"}`
- **Success case:**
  - Clamps `_current_hp = maxi(_current_hp - amount, 0)` so HP never falls below `0`.
  - Emits `health_changed(_current_hp, _max_hp)`.
  - If `_current_hp == 0`, sets `_is_dead = true` and emits `died(source)` **once**.
  - Calls `queue_redraw()` and returns `{"ok": true, "hp": _current_hp, "defeated": _is_dead, "error": ""}`.

### Signals

```gdscript
signal health_changed(current_hp: int, max_hp: int)
signal died(source: Node)
```

- `health_changed(current_hp, max_hp)` is emitted **only** when current HP actually changes.
- `died(source)` is emitted **exactly once** when the enemy transitions from alive to defeated.
- Player attacks resolve through `CombatManager.resolve_attack(attacker, target, base_damage)` without any separate enemy-only combat pipeline.

---

## 3. `Main` Spawning Contract (`Main.spawn_enemy`)

### Signature & Return Shape

```gdscript
func spawn_enemy(target_cell: Vector2i, initial_hp: int) -> Dictionary
```

Returns `{"ok": bool, "error": String, "enemy": Enemy}` (`"enemy"` is `null` on failure).

### Validation & Registration

`Main.spawn_enemy(...)` enforces:

1. **Composition readiness:** If `dungeon_grid == null or dungeon_renderer == null`, returns `{"ok": false, "error": "Production composition is not ready", "enemy": null}`.
2. **Player occupancy:** If `player != null and target_cell == player.cell`, returns `{"ok": false, "error": "cell_occupied_by_player", "enemy": null}`.
3. **Target registry collision:** If `_get_attack_target_at_cell(target_cell) != null`, returns `{"ok": false, "error": "cell_already_occupied", "enemy": null}`.
4. **Actor initialization:** Instantiates `EnemyScript` and calls `enemy.setup(dungeon_grid, target_cell, initial_hp)`. If setup fails, immediately frees the unparented `Enemy` (`enemy.free()`) and returns `{"ok": false, "error": ..., "enemy": null}` without registering anything.
5. **Scene & registry attachment:** Parents `enemy` under `dungeon_renderer`, registers `_combat_targets_by_cell[target_cell] = enemy`, and connects `enemy.died` to `_on_combat_target_died.bind(target_cell, enemy)`.

### Startup Behavior

- `Main._on_run_started(...)` does **not** auto-spawn enemies in Issue 10 / #25.
- Spawning is exposed solely through `Main.spawn_enemy(...)` so existing startup behavior and integration tests remain unchanged.

---

## 4. Lifecycle & Cleanup Contract

- **Defeat cleanup:** When `Enemy` emits `died(source)`, `Main._on_combat_target_died(_source, target_cell, target)` immediately erases `target_cell` from `_combat_targets_by_cell` (when it still maps to `target`) and calls `target.queue_free()`. A defeated enemy is immediately unavailable to `_get_attack_target_at_cell(...)` and `CombatManager.resolve_attack(...)`.
- **Target-registry fallback:** `_combat_targets_by_cell` is the normal target lookup and one target is allowed per grid cell. A Rusher charge may pass through occupied entities, so charge settlement must move the Rusher to a free cell. Main additionally advances living combat enemies through `_combat_group` and active `_enemies_by_room` entries if a registry anomaly temporarily omits one. `_on_enemy_moved` repairs stale duplicate registrations and never overwrites another live entity at the destination.
- **Run-reset cleanup:** `Main._on_run_started(...)` calls `_clear_combat_targets()`, which calls `queue_free()` on all valid registered targets and clears `_combat_targets_by_cell`, ensuring run start and `replay_last_run()` retain no stale enemy references.

---

## 5. Implementation Structure & Out-of-Scope Boundaries

### Implementation Structure

- Script-only actor at `procedural-dungeon/scenes/enemies/enemy.gd` (`class_name Enemy extends Node2D`), matching `procedural-dungeon/scenes/player/player.gd` and `procedural-dungeon/scripts/combat/combat_dummy.gd` (no `.tscn` scene file).
- Independent from `Player` with no shared damageable base class or `Player` refactoring.
- `Main` references `Enemy` via `preload("res://scenes/enemies/enemy.gd")` so headless runs and tests do not rely on a pre-populated global script class cache.

### Responsibility Allocation

- **Enemy AI:** Trần Văn Duy is the responsible owner for Enemy AI.
- The current `Player` implementation provides `start_combat()` / `end_combat()` and combat-state signaling. The current `Main` implementation calls `start_combat()` when an enemy enters aggro and uses a grace countdown before calling `end_combat()` once the combat group is empty; run/reset cleanup also ends combat.
- Future boss-specific and encounter-specific combat behavior remains separate from this Enemy Actor Issue and must be handled through a separately agreed scope.
- This clarification does not expand the current Issue #10/#25 scope.

### Out of Scope for Issue 10 (#25)

- Enemy AI, pathfinding, movement, or player-blocking behavior.
- Enemy attacks against `Player` or `Player` combat-state transitions (`start_combat()` / `end_combat()`).
- Three distinct enemy types, boss implementation, or boss encounter logic.
- Enemy stat balancing, damage scaling, or auto-spawning on dungeon generation.
- Changes to `DungeonGrid` occupancy responsibilities.
- Victory/defeat UI or run-state presentation.
