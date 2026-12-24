class_name CryptWarden
extends Boss
## Floor 2 Boss — The Crypt Warden (Cursed Crypt).
## Implements the approved design baseline:
## - 3x3 footprint, 1250 base HP (1625 effective on Floor 2 via +30% FloorRoster + Main).
## - Preferred spacing 2 tiles, attack band 2-3 tiles, 0.30 s/tile Phase 1 / 0.25 s/tile 8-dir Phase 2, zero body-contact damage.
## - Phase 1: Slash (stationary 3.5-tile 180-deg arc) & grounded Slam (8 radial 1-bounce soul-fire projectiles).
## - Phase 2 (<50% HP): 1.5s invulnerable transition, x1.25 Slash/Slam damage, x0.75 Slash/Slam cooldown,
##   plus Spikes (4 per cast: 1 primary + 3 secondary in 3-5 tile ring, min spacing >= 3, 1.2s telegraph / 1.5s active)
##   and Spirit Summon (4 temporary CryptSpirit hazards).

const CryptSpikesScript := preload("res://scenes/enemies/crypt_spikes.gd")
const CryptSpiritScript := preload("res://scenes/enemies/crypt_spirit.gd")
const CryptWardenSpritesScript := preload("res://scripts/visuals/crypt_warden_sprites.gd")
const TreasureLootScript := preload("res://scripts/inventory/treasure_loot.gd")

signal slash_windup_started(direction: Vector2)
signal slash_executed(direction: Vector2, hit_targets: Array)
signal slam_windup_started(center_cell: Vector2i)
signal slam_projectiles_spawned(projectiles: Array)
signal phase_transition_started(duration: float)
signal phase_transition_finished()
signal spikes_cast(spike_node: Node, target_cell: Vector2i)
signal spikes_wave_cast(spikes: Array, target_cells: Array[Vector2i])
signal spirits_summoned(spirits: Array)

## Base HP tuned for Floor 2 (+30% FLOOR_BOSS_HP_STEP in Main.get_floor_boss_hp -> 1250 * 1.3 = 1,625 effective HP).
const WARDEN_BASE_HP: int = 1250
const WARDEN_MOVE_INTERVAL: float = 0.30
## Phase 2 movement is 120% speed (interval / 1.2 = 0.25 s/tile).
const WARDEN_PHASE2_MOVE_SPEED_MULTIPLIER: float = 1.2
const WARDEN_PHASE2_MOVE_INTERVAL: float = WARDEN_MOVE_INTERVAL / WARDEN_PHASE2_MOVE_SPEED_MULTIPLIER
const PREFERRED_DISTANCE_TILES: int = 2
const PREFERRED_ATTACK_MIN_TILES: int = 2
const PREFERRED_ATTACK_MAX_TILES: int = 3

# Phase 1 Slash (180-deg arc, exact 3.5-tile radius)
const SLASH_RANGE_TILES: float = 3.5
const SLASH_FAN_ANGLE_DEG: float = 180.0
const SLASH_DAMAGE: int = 12
const SLASH_WINDUP_DURATION: float = 0.55
const SLASH_ACTIVE_DURATION: float = 0.15
const SLASH_RECOVERY_DURATION: float = 0.40
const SLASH_COOLDOWN: float = 1.8

# Phase 1 Slam
const SLAM_WINDUP_DURATION: float = 0.90
const SLAM_ACTIVE_DURATION: float = 0.15
const SLAM_RECOVERY_DURATION: float = 0.55
const SLAM_COOLDOWN: float = 4.0
const SLAM_IMPACT_DAMAGE: int = 15
const SLAM_IMPACT_RANGE_TILES: float = 2.2
const SLAM_PROJECTILE_COUNT: int = 8
const SLAM_PROJECTILE_SPEED_TILES: float = 6.0
const SLAM_PROJECTILE_DAMAGE: int = 10
const SLAM_PROJECTILE_RANGE_TILES: float = 8.0
const SLAM_PROJECTILE_POST_BOUNCE_BONUS_TILES: float = 6.0
const SLAM_PROJECTILE_BOUNCES: int = 1

# Phase 2 Transition & Modifiers
const PHASE2_TRANSITION_DURATION: float = 1.5
const PHASE2_DAMAGE_MULTIPLIER: float = 1.25
const PHASE2_COOLDOWN_MULTIPLIER: float = 0.75

# Phase 2 Spikes (1 primary + 3 secondary = 4 spikes per cast, 1.5s active)
const SPIKES_PER_CAST: int = 4
const SPIKES_SECONDARY_MIN_SPACING: int = 3
const SPIKES_SECONDARY_MAX_RADIUS: int = 5
const SPIKES_TELEGRAPH_DURATION: float = CryptSpikesScript.TELEGRAPH_DURATION
const SPIKES_ACTIVE_DURATION: float = CryptSpikesScript.ACTIVE_DURATION
const SPIKES_DAMAGE: int = 12
const SPIKES_COOLDOWN: float = 5.5
const SPIKES_RNG_SALT: int = 0x5B2E91C3

# Phase 2 Spirit Summon
const SPIRIT_COUNT: int = 4
const SPIRIT_SPEED_TILES: float = 4.5
const SPIRIT_DAMAGE: int = 10
const SPIRIT_LIFETIME: float = 5.0
const SPIRIT_COOLDOWN: float = 8.0

# Fairness & Rewards
const SPECIAL_OVERLAP_GUARD_SECONDS: float = 1.2
const REWARD_COINS: int = 10
const REWARD_POTION_COUNT: int = 2
const WARDEN_REWARD_RNG_SALT: int = 0x3A9C7E15

# Palette (cold blue, soul-blue, dark-purple)
const ARMOR_IRON_COLOR := Color("#6b7a8f")
const ARMOR_TRIM_COLOR := Color("#3b2d59")
const SOUL_BLUE_COLOR := Color("#5ec8ff")
const SOUL_FLAME_COLOR := Color("#9be8ff")
const DARK_PURPLE_COLOR := Color("#2a1d44")
const SLASH_TELEGRAPH_COLOR := Color(0.35, 0.76, 1.0, 0.30)
const SLASH_ACTIVE_COLOR := Color(0.58, 0.90, 1.0, 0.78)
const SLAM_TELEGRAPH_COLOR := Color(0.42, 0.62, 1.0, 0.34)
const SLAM_WAVE_COLOR := Color(0.55, 0.88, 1.0, 0.85)
const WARDEN_HIT_SPARK_COLORS: Array[Color] = [
	SOUL_FLAME_COLOR,
	SOUL_BLUE_COLOR,
	Color("#8e6bff"),
	Color("#b399ff"),
]

enum AttackKind { NONE, SLASH, SLAM, SPIKES, SPIRIT_SUMMON, TRANSITION }
enum AttackStage { IDLE, WINDUP, ACTIVE, RECOVERY }

var _current_attack: AttackKind = AttackKind.NONE
var _attack_stage: AttackStage = AttackStage.IDLE
var _stage_timer: float = 0.0

var _slash_cooldown: float = 0.0
var _slash_dir: Vector2 = Vector2.DOWN
var _slash_hit_ids: Dictionary = {}

var _warden_slam_cooldown: float = 0.0
var _slam_impact_fired: bool = false
var _slam_wave_timer: float = 0.0

var _spikes_cooldown: float = 0.0
var _spirit_cooldown: float = 0.0
var _special_guard_timer: float = 0.0
var _last_special_attack: AttackKind = AttackKind.NONE

var _is_transitioning: bool = false
var _transition_timer: float = 0.0
var _phase2_triggered: bool = false
var _armor_broken: bool = false
var _intro_locked: bool = false

var _active_spirits: Array[Node] = []
var _active_spikes: Array[Node] = []
var _spikes_cast_index: int = 0
var _spirit_chase_sfx_timer: float = 0.0
var _custom_rewards_granted: bool = false


func _init() -> void:
	super._init()
	_attack_damage = SLASH_DAMAGE
	_move_interval = WARDEN_MOVE_INTERVAL


func _ready() -> void:
	super._ready()
	if _initialized:
		sound_requested.emit(&"warden_spawn")


func setup(
	new_grid: DungeonGrid,
	target_cell: Vector2i,
	initial_hp: int = WARDEN_BASE_HP
) -> Dictionary:
	var result: Dictionary = super.setup(new_grid, target_cell, initial_hp)
	if result.get("ok", false):
		_attack_damage = SLASH_DAMAGE
		_move_interval = WARDEN_MOVE_INTERVAL
		_current_attack = AttackKind.NONE
		_attack_stage = AttackStage.IDLE
		_stage_timer = 0.0
		_slash_cooldown = 0.4
		_slash_dir = Vector2.DOWN
		_slash_hit_ids.clear()
		_warden_slam_cooldown = 1.6
		_slam_impact_fired = false
		_slam_wave_timer = 0.0
		_spikes_cooldown = 0.0
		_spirit_cooldown = 0.0
		_special_guard_timer = 0.0
		_last_special_attack = AttackKind.NONE
		_is_transitioning = false
		_transition_timer = 0.0
		_phase2_triggered = false
		_armor_broken = false
		_intro_locked = false
		_active_spirits.clear()
		_active_spikes.clear()
		_spikes_cast_index = 0
		_spirit_chase_sfx_timer = 0.0
		_custom_rewards_granted = false
		if _current_hp > 0 and _current_hp * 2 < _max_hp:
			_phase_two = true
			_phase2_triggered = true
			_armor_broken = true
		sound_requested.emit(&"warden_spawn")
		queue_redraw()
	return result


## Returns exact UI phase label required by design baseline.
func get_phase_label() -> String:
	return "Phase 2" if is_phase_two() else "Phase 1"


func get_phase() -> int:
	return 2 if is_phase_two() else 1


func is_transitioning_phase() -> bool:
	return _is_transitioning


func is_invulnerable() -> bool:
	return _is_transitioning


func is_armor_broken() -> bool:
	return _armor_broken


func set_intro_locked(locked: bool) -> void:
	_intro_locked = locked


func is_intro_locked() -> bool:
	return _intro_locked


func get_current_attack() -> AttackKind:
	return _current_attack


func get_attack_stage() -> AttackStage:
	return _attack_stage


func get_active_spirits() -> Array[Node]:
	_prune_hazards()
	return _active_spirits.duplicate()


func has_active_spirits() -> bool:
	_prune_hazards()
	return not _active_spirits.is_empty()


func get_active_spikes() -> Array[Node]:
	_prune_hazards()
	return _active_spikes.duplicate()


## 3x3 hurtbox footprint centered on `cell`.
func covers_target_cell(target_cell: Vector2i) -> bool:
	return maxi(absi(target_cell.x - cell.x), absi(target_cell.y - cell.y)) <= 1


func get_hurtbox_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = [cell]
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			cells.append(cell + Vector2i(dx, dy))
	return cells


func _phase2_damage_scale() -> float:
	return PHASE2_DAMAGE_MULTIPLIER if is_phase_two() else 1.0


func _phase2_cooldown_scale() -> float:
	return PHASE2_COOLDOWN_MULTIPLIER if is_phase_two() else 1.0


func get_effective_move_interval() -> float:
	return WARDEN_PHASE2_MOVE_INTERVAL if is_phase_two() else WARDEN_MOVE_INTERVAL


func get_phase2_diagonal_move_interval() -> float:
	return WARDEN_PHASE2_MOVE_INTERVAL * sqrt(2.0)


func get_slash_damage() -> int:
	return int(round(float(SLASH_DAMAGE) * _phase2_damage_scale()))


func get_slash_cooldown() -> float:
	return SLASH_COOLDOWN * _phase2_cooldown_scale()


func get_slam_impact_damage() -> int:
	return int(round(float(SLAM_IMPACT_DAMAGE) * _phase2_damage_scale()))


func get_slam_projectile_damage() -> int:
	return int(round(float(SLAM_PROJECTILE_DAMAGE) * _phase2_damage_scale()))


func get_effective_slam_cooldown() -> float:
	return SLAM_COOLDOWN * _phase2_cooldown_scale()


func get_spikes_damage() -> int:
	return SPIKES_DAMAGE


func get_spirit_damage() -> int:
	return SPIRIT_DAMAGE


## Invulnerable during the 1.5s Phase 2 transition.
func take_damage(amount: int, source: Node = null) -> Dictionary:
	if _is_transitioning:
		return {
			"ok": false,
			"hp": _current_hp,
			"defeated": false,
			"error": "invulnerable",
		}
	return super.take_damage(amount, source)


func take_damage_over_time(amount: int, source: Node = null) -> Dictionary:
	if _is_transitioning:
		return {
			"ok": false,
			"hp": _current_hp,
			"defeated": false,
			"error": "invulnerable",
		}
	return super.take_damage_over_time(amount, source)


## Override Boss._update_phase_after_damage so we trigger the 1.5s invulnerable
## transition once when HP drops strictly below 50%, without spawning Floor 1 minions.
func _update_phase_after_damage(result: Dictionary) -> void:
	if not result.get("ok", false):
		return
	if not is_alive():
		cleanup_hazards()
		sound_requested.emit(&"warden_death")
		return
	if not _phase2_triggered and _current_hp * 2 < _max_hp:
		_start_phase2_transition()


func _start_phase2_transition() -> void:
	_clear_boss_hit_reaction()
	_phase2_triggered = true
	_phase_two = true
	_is_transitioning = true
	_transition_timer = PHASE2_TRANSITION_DURATION
	_armor_broken = true
	_current_attack = AttackKind.TRANSITION
	_attack_stage = AttackStage.ACTIVE
	_stage_timer = PHASE2_TRANSITION_DURATION
	_slash_hit_ids.clear()
	_spikes_cooldown = 1.0
	_spirit_cooldown = 2.0
	_special_guard_timer = 0.0
	phase_changed.emit(2)
	phase_transition_started.emit(PHASE2_TRANSITION_DURATION)
	sound_requested.emit(&"warden_phase2")
	CombatVfxScript.spawn(
		get_parent(),
		&"phase_burst",
		global_position,
		Vector2.UP,
		BOSS_VISUAL_SIZE_CELLS * 0.9
	)
	queue_redraw()


func cleanup_hazards() -> void:
	for spirit in _active_spirits:
		if is_instance_valid(spirit):
			spirit.queue_free()
	_active_spirits.clear()
	for spike in _active_spikes:
		if is_instance_valid(spike):
			spike.queue_free()
	_active_spikes.clear()


func _exit_tree() -> void:
	cleanup_hazards()


func _prune_hazards() -> void:
	var live_spirits: Array[Node] = []
	for s in _active_spirits:
		if is_instance_valid(s) and (not s.has_method("is_active") or bool(s.is_active())):
			live_spirits.append(s)
	_active_spirits = live_spirits

	var live_spikes: Array[Node] = []
	for sp in _active_spikes:
		if is_instance_valid(sp) and (not sp.has_method("is_finished") or not bool(sp.is_finished())):
			live_spikes.append(sp)
	_active_spikes = live_spikes


## Deterministic boss reward roll: 2 independently rolled potions (duplicates allowed) + 3 Coins.
static func get_valid_potion_ids() -> Array[String]:
	return [
		TreasureLootScript.HEALING_POTION_ID,
		TreasureLootScript.EXPLOSIVE_FLASK_ID,
		TreasureLootScript.SPEED_FLASK_ID,
	]


static func roll_boss_rewards(seed_value: int) -> Dictionary:
	var pool: Array[String] = get_valid_potion_ids()
	var rng := RandomNumberGenerator.new()
	rng.seed = (seed_value ^ WARDEN_REWARD_RNG_SALT) & 0x7FFFFFFF
	var potions: Array[String] = []
	for _i in REWARD_POTION_COUNT:
		potions.append(pool[rng.randi_range(0, pool.size() - 1)])
	return {
		"potions": potions,
		"coins": REWARD_COINS,
	}


## Grants the Crypt Warden's custom boss rewards exactly once via RoomRewardManager.
func grant_custom_boss_rewards(room_reward_manager: Node, drop_cell: Vector2i, last_floor: bool) -> Dictionary:
	if _custom_rewards_granted:
		return {"ok": false, "already_granted": true, "potions": [], "coins": 0}
	_custom_rewards_granted = true
	var rolled: Dictionary = roll_boss_rewards(_encounter_seed)
	var potions: Array = rolled.get("potions", [])
	var coins_amount: int = int(rolled.get("coins", REWARD_COINS))

	if room_reward_manager != null and is_instance_valid(room_reward_manager):
		for item_id in potions:
			room_reward_manager.drop_loot(drop_cell, {
				"kind": room_reward_manager.RoomReward.Kind.POTION,
				"amount": 1,
				"item_id": str(item_id),
			})
		if not last_floor:
			room_reward_manager.drop_loot(drop_cell, {
				"kind": room_reward_manager.RoomReward.Kind.COIN,
				"amount": coins_amount + room_reward_manager.get_boss_coin_bonus(),
			})
		if room_reward_manager.has_method("_queue_coin_room") and room_reward_manager._room_controller != null:
			room_reward_manager._queue_coin_room(room_reward_manager._room_controller.room_at(drop_cell))
	return {
		"ok": true,
		"already_granted": false,
		"potions": potions,
		"coins": coins_amount,
	}


func step_ai(
	delta: float,
	player_override: Node = null,
	combat_manager_override: Node = null,
	occupancy_override: Callable = Callable()
) -> void:
	if not is_alive() or _intro_locked:
		return

	_prune_hazards()
	_step_owned_hazards(delta)

	_move_cooldown = maxf(_move_cooldown - delta, 0.0)
	_slash_cooldown = maxf(_slash_cooldown - delta, 0.0)
	_warden_slam_cooldown = maxf(_warden_slam_cooldown - delta, 0.0)
	_spikes_cooldown = maxf(_spikes_cooldown - delta, 0.0)
	_spirit_cooldown = maxf(_spirit_cooldown - delta, 0.0)
	_special_guard_timer = maxf(_special_guard_timer - delta, 0.0)
	if _slam_wave_timer > 0.0:
		_slam_wave_timer = maxf(_slam_wave_timer - delta, 0.0)
		queue_redraw()

	if _is_transitioning:
		_transition_timer = maxf(_transition_timer - delta, 0.0)
		queue_redraw()
		if _transition_timer <= TICK_TIMER_EPSILON:
			_is_transitioning = false
			_current_attack = AttackKind.NONE
			_attack_stage = AttackStage.IDLE
			_stage_timer = 0.0
			phase_transition_finished.emit()
			queue_redraw()
		return

	var target_player: Node = player_override if player_override != null else _player
	if target_player == null or not is_instance_valid(target_player):
		return
	if target_player.has_method("is_alive") and not bool(target_player.is_alive()):
		return

	var player_cell: Vector2i = _read_entity_cell(target_player)
	var dx: int = player_cell.x - cell.x
	var dy: int = player_cell.y - cell.y
	var manhattan_dist: int = absi(dx) + absi(dy)
	var chebyshev_dist: int = maxi(absi(dx), absi(dy))

	if _state == State.IDLE:
		if manhattan_dist <= BOSS_DETECTION_RANGE:
			_state = State.AGGRO
			queue_redraw()
			aggro_entered.emit(self)
		else:
			return

	# Advance active attack state machine.
	if _current_attack != AttackKind.NONE:
		_step_current_attack(delta, target_player, combat_manager_override)
		return

	# Select next attack using deterministic scheduler.
	if _try_schedule_attack(target_player, player_cell, chebyshev_dist, combat_manager_override):
		return

	# Movement & spacing: approach until within preferred distance (2 tiles).
	# Phase 1: 4-dir at 0.30s/tile. Phase 2: 8-dir at +20% speed (0.25s/tile cardinal, normalized diagonal).
	if chebyshev_dist > PREFERRED_DISTANCE_TILES and _move_cooldown <= TICK_TIMER_EPSILON:
		var occ_checker: Callable = (
			occupancy_override if occupancy_override.is_valid() else _occupancy_checker
		)
		var old_cell := cell
		if is_phase_two():
			var step_dir := _try_step_toward_8dir(player_cell, occ_checker)
			if step_dir != Vector2i.ZERO and cell != old_cell:
				var is_diag := step_dir.x != 0 and step_dir.y != 0
				_move_cooldown = get_phase2_diagonal_move_interval() if is_diag else WARDEN_PHASE2_MOVE_INTERVAL
				sound_requested.emit(&"warden_step")
		else:
			if _try_step_toward(player_cell, occ_checker) and cell != old_cell:
				_move_cooldown = WARDEN_MOVE_INTERVAL
				sound_requested.emit(&"warden_step")


## Phase 2 8-directional step toward `target_cell` with diagonal corner-cutting prevention.
## Returns the Vector2i step taken, or Vector2i.ZERO if blocked.
func _try_step_toward_8dir(target_cell: Vector2i, occ_checker: Callable) -> Vector2i:
	if grid == null:
		return Vector2i.ZERO
	var dx := signi(target_cell.x - cell.x)
	var dy := signi(target_cell.y - cell.y)
	var candidates: Array[Vector2i] = []
	if dx != 0 and dy != 0:
		candidates.append(Vector2i(dx, dy))
	if absi(target_cell.x - cell.x) >= absi(target_cell.y - cell.y):
		if dx != 0:
			candidates.append(Vector2i(dx, 0))
		if dy != 0:
			candidates.append(Vector2i(0, dy))
	else:
		if dy != 0:
			candidates.append(Vector2i(0, dy))
		if dx != 0:
			candidates.append(Vector2i(dx, 0))

	for step in candidates:
		var next_cell := cell + step
		if not _can_enter_cell_8dir(next_cell, step, target_cell, occ_checker):
			continue
		var old_cell := cell
		var old_world := position
		cell = next_cell
		position = grid.cell_center(cell)
		_update_facing(target_cell)
		var is_diag := step.x != 0 and step.y != 0
		var move_dur := get_phase2_diagonal_move_interval() if is_diag else WARDEN_PHASE2_MOVE_INTERVAL
		_start_visual_move(old_world, position, move_dur)
		moved.emit(old_cell, cell)
		queue_redraw()
		return step
	# Greedy 8-dir candidates were blocked (e.g. player directly behind a pillar with dx==0 or dy==0).
	# Fall back to Enemy's deterministic BFS pathfinder so Phase 2 navigates cleanly around pillars.
	var prev_cell := cell
	if _try_step_toward(target_cell, occ_checker) and cell != prev_cell:
		return cell - prev_cell
	return Vector2i.ZERO


func _can_enter_cell_8dir(next_cell: Vector2i, step: Vector2i, player_cell: Vector2i, occ_checker: Callable) -> bool:
	if next_cell == player_cell:
		return false
	if not grid.in_bounds(next_cell) or not grid.is_walkable(next_cell):
		return false
	if _room_bounds.has_area() and not _room_bounds.has_point(next_cell):
		return false
	# Prevent diagonal corner-cutting through walls/obstacles.
	if step.x != 0 and step.y != 0:
		if not grid.is_walkable(cell + Vector2i(step.x, 0)) or not grid.is_walkable(cell + Vector2i(0, step.y)):
			return false
	if occ_checker.is_valid() and bool(occ_checker.call(next_cell)):
		return false
	return true


func _step_owned_hazards(delta: float) -> void:
	if not _active_spirits.is_empty():
		_spirit_chase_sfx_timer -= delta
		if _spirit_chase_sfx_timer <= 0.0:
			_spirit_chase_sfx_timer = 1.1
			sound_requested.emit(&"warden_spirit_chase")
	for spirit in _active_spirits.duplicate():
		if is_instance_valid(spirit) and spirit.has_method("step_tick"):
			spirit.step_tick(delta)
	for spike in _active_spikes.duplicate():
		if is_instance_valid(spike) and spike.has_method("step_tick"):
			spike.step_tick(delta)


func _try_schedule_attack(
	target_player: Node,
	player_cell: Vector2i,
	chebyshev_dist: int,
	combat_manager_override: Node
) -> bool:
	var phase_two := is_phase_two()

	# 1. Slash in close/preferred range (<= 2 tiles)
	if chebyshev_dist <= int(SLASH_RANGE_TILES) and _slash_cooldown <= TICK_TIMER_EPSILON:
		return start_slash(player_cell)

	# 2. Phase 2 specials gated to prevent unfair stacking
	if phase_two and _special_guard_timer <= TICK_TIMER_EPSILON:
		var can_spirits := (
			_spirit_cooldown <= TICK_TIMER_EPSILON
			and not has_active_spirits()
			and _last_special_attack != AttackKind.SPIRIT_SUMMON
		)
		var can_spikes := (
			_spikes_cooldown <= TICK_TIMER_EPSILON
			and _last_special_attack != AttackKind.SPIKES
		)
		var can_slam := (
			_warden_slam_cooldown <= TICK_TIMER_EPSILON
			and chebyshev_dist <= PREFERRED_ATTACK_MAX_TILES + 2
			and _last_special_attack != AttackKind.SLAM
		)
		if can_spikes:
			return start_spikes(target_player, player_cell, combat_manager_override)
		if can_spirits:
			return start_spirit_summon(target_player, combat_manager_override)
		if can_slam:
			return start_warden_slam(player_cell)

	# 3. Slam in preferred band (Phase 1 or Phase 2 fallback)
	if _warden_slam_cooldown <= TICK_TIMER_EPSILON and chebyshev_dist <= PREFERRED_ATTACK_MAX_TILES + 2:
		return start_warden_slam(player_cell)

	# 4. Phase 2 fallback if last_special_attack was the only ready special
	if phase_two and _special_guard_timer <= TICK_TIMER_EPSILON:
		if _spikes_cooldown <= TICK_TIMER_EPSILON:
			return start_spikes(target_player, player_cell, combat_manager_override)
		if _spirit_cooldown <= TICK_TIMER_EPSILON and not has_active_spirits():
			return start_spirit_summon(target_player, combat_manager_override)

	return false


func start_slash(target_cell: Vector2i) -> bool:
	if not is_alive() or _is_transitioning:
		return false
	if _state == State.IDLE:
		_state = State.AGGRO
		aggro_entered.emit(self)
	_current_attack = AttackKind.SLASH
	_attack_stage = AttackStage.WINDUP
	_stage_timer = SLASH_WINDUP_DURATION
	_slash_hit_ids.clear()
	var delta_vec := Vector2(target_cell - cell)
	_slash_dir = delta_vec.normalized() if not delta_vec.is_zero_approx() else Vector2(facing_direction).normalized()
	if _slash_dir.is_zero_approx():
		_slash_dir = Vector2.DOWN
	_update_facing(target_cell)
	slash_windup_started.emit(_slash_dir)
	queue_redraw()
	return true


func start_warden_slam(target_cell: Vector2i) -> bool:
	if not is_alive() or _is_transitioning:
		return false
	if _state == State.IDLE:
		_state = State.AGGRO
		aggro_entered.emit(self)
	_current_attack = AttackKind.SLAM
	_attack_stage = AttackStage.WINDUP
	_stage_timer = SLAM_WINDUP_DURATION
	_slam_impact_fired = false
	_update_facing(target_cell)
	slam_windup_started.emit(cell)
	queue_redraw()
	return true


## Deterministically selects 1 primary cell + 3 secondary cells around it.
## Uses a dedicated per-cast seeded RNG so other systems' RNG streams are never shifted.
func select_spike_cells(primary_cell: Vector2i, cast_index: int) -> Array[Vector2i]:
	var chosen: Array[Vector2i] = [primary_cell]
	if grid == null:
		return chosen

	var rng := RandomNumberGenerator.new()
	rng.seed = ((_encounter_seed ^ SPIKES_RNG_SALT) + cast_index * 997) & 0x7FFFFFFF

	# Ring of candidate cells around primary_cell (radius 2..3 tiles).
	var candidates: Array[Vector2i] = []
	for dy in range(-SPIKES_SECONDARY_MAX_RADIUS, SPIKES_SECONDARY_MAX_RADIUS + 1):
		for dx in range(-SPIKES_SECONDARY_MAX_RADIUS, SPIKES_SECONDARY_MAX_RADIUS + 1):
			var dist := maxi(absi(dx), absi(dy))
			if dist < SPIKES_SECONDARY_MIN_SPACING or dist > SPIKES_SECONDARY_MAX_RADIUS:
				continue
			var c := primary_cell + Vector2i(dx, dy)
			if _is_valid_spike_cell(c):
				candidates.append(c)

	# Deterministic Fisher-Yates shuffle.
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp

	# First pass: enforce minimum spacing (>= 2 Chebyshev) between all chosen spikes.
	for c in candidates:
		if chosen.size() >= SPIKES_PER_CAST:
			break
		var well_spaced := true
		for existing in chosen:
			if maxi(absi(c.x - existing.x), absi(c.y - existing.y)) < SPIKES_SECONDARY_MIN_SPACING:
				well_spaced = false
				break
		if well_spaced:
			chosen.append(c)

	# Bounded deterministic fallback if room geometry is tight: relax spacing to >= 1.
	if chosen.size() < SPIKES_PER_CAST:
		for radius in range(1, SPIKES_SECONDARY_MAX_RADIUS + 2):
			for dy in range(-radius, radius + 1):
				for dx in range(-radius, radius + 1):
					if chosen.size() >= SPIKES_PER_CAST:
						break
					var c := primary_cell + Vector2i(dx, dy)
					if not chosen.has(c) and _is_valid_spike_cell(c):
						chosen.append(c)
				if chosen.size() >= SPIKES_PER_CAST:
					break
			if chosen.size() >= SPIKES_PER_CAST:
				break

	return chosen


func _is_valid_spike_cell(check_cell: Vector2i) -> bool:
	if grid == null or not grid.in_bounds(check_cell) or not grid.is_walkable(check_cell):
		return false
	if _room_bounds.has_area() and not _room_bounds.has_point(check_cell):
		return false
	return true


func start_spikes(target_player: Node, snapshot_cell: Vector2i, combat_manager_override: Node = null) -> bool:
	if not is_alive() or not is_phase_two() or _is_transitioning or grid == null:
		return false
	if not grid.in_bounds(snapshot_cell):
		return false
	var active_combat: Node = combat_manager_override if combat_manager_override != null else _combat_manager
	var spike_cells: Array[Vector2i] = select_spike_cells(snapshot_cell, _spikes_cast_index)
	_spikes_cast_index += 1

	var spawned_spikes: Array[Node] = []
	var parent := get_parent()
	for i in spike_cells.size():
		var spike := CryptSpikesScript.new()
		var res: Dictionary = spike.setup(
			grid,
			spike_cells[i],
			self,
			target_player,
			active_combat,
			get_spikes_damage(),
			i == 0
		)
		if not res.get("ok", false):
			spike.free()
			continue
		spike.set_fixed_tick_managed(true)
		if parent != null:
			parent.add_child(spike)
		_active_spikes.append(spike)
		spawned_spikes.append(spike)

	if spawned_spikes.is_empty():
		return false
	_spikes_cooldown = SPIKES_COOLDOWN
	_special_guard_timer = SPECIAL_OVERLAP_GUARD_SECONDS
	_last_special_attack = AttackKind.SPIKES
	_update_facing(snapshot_cell)
	sound_requested.emit(&"warden_spikes")
	spikes_cast.emit(spawned_spikes[0], snapshot_cell)
	spikes_wave_cast.emit(spawned_spikes, spike_cells)
	queue_redraw()
	return true


func start_spirit_summon(target_player: Node, combat_manager_override: Node = null) -> bool:
	if not is_alive() or not is_phase_two() or _is_transitioning or grid == null:
		return false
	if has_active_spirits():
		return false
	var active_combat: Node = combat_manager_override if combat_manager_override != null else _combat_manager
	var offsets: Array[Vector2i] = [
		Vector2i(-2, -1),
		Vector2i(2, -1),
		Vector2i(-2, 1),
		Vector2i(2, 1),
	]
	var spawned: Array[Node] = []
	var parent := get_parent()
	for offset in offsets:
		var spawn_cell := cell + offset
		if not grid.in_bounds(spawn_cell) or not grid.is_walkable(spawn_cell):
			spawn_cell = cell
		var spirit := CryptSpiritScript.new()
		var res: Dictionary = spirit.setup(grid, spawn_cell, self, target_player, active_combat, get_spirit_damage())
		if res.get("ok", false):
			spirit.set_fixed_tick_managed(true)
			if parent != null:
				parent.add_child(spirit)
			_active_spirits.append(spirit)
			spawned.append(spirit)
		else:
			spirit.free()
	if spawned.is_empty():
		return false
	_spirit_cooldown = SPIRIT_COOLDOWN
	_special_guard_timer = SPECIAL_OVERLAP_GUARD_SECONDS
	_last_special_attack = AttackKind.SPIRIT_SUMMON
	_spirit_chase_sfx_timer = 0.6
	sound_requested.emit(&"warden_spirit_summon")
	spirits_summoned.emit(spawned)
	queue_redraw()
	return true


func _step_current_attack(delta: float, target_player: Node, combat_manager_override: Node) -> void:
	_stage_timer = maxf(_stage_timer - delta, 0.0)
	queue_redraw()

	match _current_attack:
		AttackKind.SLASH:
			if _attack_stage == AttackStage.WINDUP and _stage_timer <= TICK_TIMER_EPSILON:
				_attack_stage = AttackStage.ACTIVE
				_stage_timer = SLASH_ACTIVE_DURATION
				sound_requested.emit(&"warden_slash")
				_apply_slash_hits(target_player, combat_manager_override)
			elif _attack_stage == AttackStage.ACTIVE:
				_apply_slash_hits(target_player, combat_manager_override)
				if _stage_timer <= TICK_TIMER_EPSILON:
					_attack_stage = AttackStage.RECOVERY
					_stage_timer = SLASH_RECOVERY_DURATION
			elif _attack_stage == AttackStage.RECOVERY and _stage_timer <= TICK_TIMER_EPSILON:
				_slash_cooldown = get_slash_cooldown()
				_current_attack = AttackKind.NONE
				_attack_stage = AttackStage.IDLE

		AttackKind.SLAM:
			if _attack_stage == AttackStage.WINDUP and _stage_timer <= TICK_TIMER_EPSILON:
				_attack_stage = AttackStage.ACTIVE
				_stage_timer = SLAM_ACTIVE_DURATION
				_execute_warden_slam(target_player, combat_manager_override)
			elif _attack_stage == AttackStage.ACTIVE and _stage_timer <= TICK_TIMER_EPSILON:
				_attack_stage = AttackStage.RECOVERY
				_stage_timer = SLAM_RECOVERY_DURATION
			elif _attack_stage == AttackStage.RECOVERY and _stage_timer <= TICK_TIMER_EPSILON:
				_warden_slam_cooldown = get_effective_slam_cooldown()
				_special_guard_timer = SPECIAL_OVERLAP_GUARD_SECONDS
				_last_special_attack = AttackKind.SLAM
				_current_attack = AttackKind.NONE
				_attack_stage = AttackStage.IDLE


## Returns true if `target_cell` lies within the 3.5-tile, 180-degree forward arc of Slash.
func is_cell_in_slash_fan(target_cell: Vector2i, fan_dir: Vector2 = _slash_dir) -> bool:
	var offset := Vector2(target_cell - cell)
	var dist := offset.length()
	if dist <= 0.0001:
		return true
	if dist > SLASH_RANGE_TILES + 0.001:
		return false
	var dir_norm := fan_dir.normalized() if not fan_dir.is_zero_approx() else Vector2.DOWN
	var half_angle_rad := deg_to_rad(SLASH_FAN_ANGLE_DEG * 0.5)
	var cos_val := clampf(dir_norm.dot(offset.normalized()), -1.0, 1.0)
	return acos(cos_val) <= half_angle_rad + 0.001


func _apply_slash_hits(target_player: Node, combat_manager_override: Node) -> void:
	var targets: Array[Node] = []
	if target_player != null and is_instance_valid(target_player):
		targets.append(target_player)
	var hit_this_step: Array[Node] = []
	var active_combat: Node = combat_manager_override if combat_manager_override != null else _combat_manager
	var dmg := get_slash_damage()

	for t in targets:
		if _slash_hit_ids.has(t.get_instance_id()):
			continue
		if t.has_method("is_alive") and not bool(t.is_alive()):
			continue
		var t_cell := _read_entity_cell(t)
		if not is_cell_in_slash_fan(t_cell, _slash_dir):
			continue
		_slash_hit_ids[t.get_instance_id()] = true
		_resolving_ability_hit = true
		var res: Dictionary = {}
		if active_combat != null and active_combat.has_method("resolve_attack"):
			res = active_combat.resolve_attack(self, t, dmg)
		elif t.has_method("take_damage"):
			res = t.take_damage(dmg, self)
		_resolving_ability_hit = false
		if res.get("ok", false):
			hit_this_step.append(t)
			attacked.emit(t, int(res.get("damage", dmg)))

	if not hit_this_step.is_empty():
		slash_executed.emit(_slash_dir, hit_this_step)


func _execute_warden_slam(target_player: Node, combat_manager_override: Node) -> void:
	if _slam_impact_fired:
		return
	_slam_impact_fired = true
	_slam_wave_timer = 0.35
	sound_requested.emit(&"warden_slam")

	var active_combat: Node = combat_manager_override if combat_manager_override != null else _combat_manager
	var hit_player := false
	var impact_dmg := get_slam_impact_damage()

	if target_player != null and is_instance_valid(target_player):
		if not target_player.has_method("is_alive") or bool(target_player.is_alive()):
			var p_cell := _read_entity_cell(target_player)
			if Vector2(p_cell - cell).length() <= SLAM_IMPACT_RANGE_TILES:
				_resolving_ability_hit = true
				var res: Dictionary = {}
				if active_combat != null and active_combat.has_method("resolve_attack"):
					res = active_combat.resolve_attack(self, target_player, impact_dmg)
				elif target_player.has_method("take_damage"):
					res = target_player.take_damage(impact_dmg, self)
				_resolving_ability_hit = false
				if res.get("ok", false):
					hit_player = true
					attacked.emit(target_player, int(res.get("damage", impact_dmg)))

	ground_slam_impacted.emit(cell, hit_player, impact_dmg)
	_spawn_slam_projectiles(target_player, active_combat)


func _spawn_slam_projectiles(target_player: Node, active_combat: Node) -> void:
	if grid == null:
		return
	var projectiles: Array = []
	var proj_dmg := get_slam_projectile_damage()
	var parent := get_parent()
	var target_provider := func(check_cell: Vector2i) -> Node:
		if target_player == null or not is_instance_valid(target_player):
			return null
		if target_player.has_method("is_alive") and not bool(target_player.is_alive()):
			return null
		if _read_entity_cell(target_player) == check_cell:
			return target_player
		return null

	for i in SLAM_PROJECTILE_COUNT:
		var angle := (TAU / float(SLAM_PROJECTILE_COUNT)) * float(i)
		var dir_vec := Vector2(cos(angle), sin(angle))
		var proj := ProjectileScript.new()
		var setup_res: Dictionary = proj.setup(
			self,
			dir_vec,
			grid,
			active_combat,
			proj_dmg,
			SLAM_PROJECTILE_RANGE_TILES,
			target_provider,
			Callable(),
			Callable(),
			0,
			SLAM_PROJECTILE_BOUNCES
		)
		if setup_res.get("ok", false):
			proj.speed = SLAM_PROJECTILE_SPEED_TILES * float(DungeonGrid.CELL_SIZE)
			proj.post_bounce_bonus_range_cells = SLAM_PROJECTILE_POST_BOUNCE_BONUS_TILES
			proj.is_enemy_projectile = true
			proj.vfx_style = &"soul_fire"
			proj.set_fixed_tick_managed(_fixed_tick_managed)
			proj.add_to_group(ENEMY_PROJECTILE_GROUP)
			proj.bounced.connect(func(_w: Vector2i, _d: Vector2) -> void:
				sound_requested.emit(&"warden_projectile_bounce")
			)
			if parent != null:
				parent.add_child(proj)
			projectiles.append(proj)
		else:
			proj.free()

	if not projectiles.is_empty():
		sound_requested.emit(&"warden_projectile")
		slam_projectiles_spawned.emit(projectiles)


func _get_current_animation_state() -> Dictionary:
	if _is_transitioning:
		var progress := 1.0 - clampf(_transition_timer / PHASE2_TRANSITION_DURATION, 0.0, 1.0)
		var stage_idx := clampi(int(floor(progress * 6.0)), 0, 5)
		return {"anim": &"transition", "frame": stage_idx}
	var prefix := "p2_" if is_phase_two() else "p1_"
	if _current_attack == AttackKind.SLASH:
		var idx := 0
		if _attack_stage == AttackStage.WINDUP:
			var wp := 1.0 - clampf(_stage_timer / SLASH_WINDUP_DURATION, 0.0, 1.0)
			idx = 0 if wp < 0.55 else 1
		elif _attack_stage == AttackStage.ACTIVE:
			var ap := 1.0 - clampf(_stage_timer / SLASH_ACTIVE_DURATION, 0.0, 1.0)
			idx = clampi(2 + int(floor(ap * 3.0)), 2, 4)
		else:
			idx = 5
		return {"anim": StringName(prefix + "slash"), "frame": idx}
	if _current_attack == AttackKind.SLAM:
		var idx := 0 if _attack_stage == AttackStage.WINDUP else 2
		return {"anim": StringName(prefix + "slam"), "frame": idx}
	var moving := _move_cooldown > 0.0
	return {"anim": StringName(prefix + ("move" if moving else "idle")), "frame": _anim_frame}


func _update_visual_sprite() -> void:
	if _visual_sprite == null or not is_instance_valid(_visual_sprite):
		return
	var anim_state := _get_current_animation_state()
	var tex: ImageTexture = CryptWardenSpritesScript.get_frame(anim_state["anim"], int(anim_state["frame"]))
	if tex == null:
		return
	_visual_sprite.texture = tex
	_visual_sprite.region_enabled = false
	_visual_sprite.flip_h = _facing_left
	var target_px := float(DungeonGrid.CELL_SIZE) * 2.65
	var scale_val := target_px / float(CryptWardenSpritesScript.FRAME_SIZE)
	_visual_sprite.scale = Vector2(scale_val, scale_val)
	_visual_sprite.modulate = Color.WHITE
	var base_position := Vector2(
		0.0,
		float(DungeonGrid.CELL_SIZE) * 0.45 - target_px * 0.5
	)
	_visual_sprite.position = base_position \
		+ (_visual_world_position - position) \
		+ Vector2(0.0, _get_visual_bob_offset())
	_apply_hit_feedback_to_sprite()


func get_active_animation_name() -> StringName:
	return _get_current_animation_state()["anim"]


func _get_boss_tint() -> Color:
	return Color.WHITE


func _get_hit_spark_colors() -> Array[Color]:
	return WARDEN_HIT_SPARK_COLORS


func _draw() -> void:
	if not _initialized or _is_dead:
		return
	var cell_px := float(DungeonGrid.CELL_SIZE)

	# Slash spectral warning telegraph (curved Cursed Crypt energy arcs, not old solid fan)
	if _current_attack == AttackKind.SLASH and _attack_stage == AttackStage.WINDUP:
		var radius := SLASH_RANGE_TILES * cell_px
		var center_angle := _slash_dir.angle()
		var half_rad := deg_to_rad(SLASH_FAN_ANGLE_DEG * 0.5)
		var start_a := center_angle - half_rad
		var end_a := center_angle + half_rad
		var progress := 1.0 - clampf(_stage_timer / SLASH_WINDUP_DURATION, 0.0, 1.0)
		var rim_alpha := 0.32 + 0.48 * progress
		# Outer 180-deg spectral boundary arc (exact 3.5-tile radius)
		draw_arc(Vector2.ZERO, radius, start_a, end_a, 28, Color(SOUL_BLUE_COLOR, rim_alpha), 2.0)
		# Expanding inner spectral ripple arc showing incoming sweep
		var inner_r := lerpf(radius * 0.35, radius * 0.94, progress)
		draw_arc(Vector2.ZERO, inner_r, start_a, end_a, 24, Color(SOUL_FLAME_COLOR, 0.20 + 0.38 * progress), 1.5)
		# Endpoint energy markers at -90 deg and +90 deg
		var p_start := Vector2(cos(start_a), sin(start_a)) * radius
		var p_end := Vector2(cos(end_a), sin(end_a)) * radius
		draw_line(Vector2(cos(start_a), sin(start_a)) * (radius * 0.72), p_start, Color(SOUL_FLAME_COLOR, rim_alpha), 1.6)
		draw_line(Vector2(cos(end_a), sin(end_a)) * (radius * 0.72), p_end, Color(SOUL_FLAME_COLOR, rim_alpha), 1.6)
		draw_circle(p_start, 3.0 + 2.0 * progress, Color(SOUL_FLAME_COLOR, 0.45 + 0.45 * progress))

	# Slash active 180-deg sweeping crescent sword trail (synchronized with sweep progress)
	if _current_attack == AttackKind.SLASH and _attack_stage == AttackStage.ACTIVE:
		var radius := SLASH_RANGE_TILES * cell_px
		var center_angle := _slash_dir.angle()
		var half_rad := deg_to_rad(SLASH_FAN_ANGLE_DEG * 0.5)
		var start_a := center_angle - half_rad
		var sweep_progress := clampf(1.0 - (_stage_timer / SLASH_ACTIVE_DURATION), 0.15, 1.0)
		var current_end_a := start_a + (2.0 * half_rad) * sweep_progress
		var inner_radius := radius * 0.42
		var steps := 18
		var outer_pts: Array[Vector2] = []
		var inner_pts: Array[Vector2] = []
		for i in range(steps + 1):
			var frac := float(i) / float(steps)
			var a := lerpf(start_a, current_end_a, frac)
			var taper := sin(frac * PI)
			outer_pts.append(Vector2(cos(a), sin(a)) * radius)
			inner_pts.append(Vector2(cos(a), sin(a)) * lerpf(radius * 0.86, inner_radius, taper))
		var crescent := PackedVector2Array()
		for pt in outer_pts:
			crescent.append(pt)
		for i in range(inner_pts.size() - 1, -1, -1):
			crescent.append(inner_pts[i])
		var trail_col := Color(0.58, 0.90, 1.0, 0.62) if not is_phase_two() else Color(0.70, 0.94, 1.0, 0.76)
		draw_colored_polygon(crescent, trail_col)
		draw_arc(Vector2.ZERO, radius, start_a, current_end_a, 24, SOUL_FLAME_COLOR, 3.0)
		# Leading blade tip flash along current sweep angle
		var tip := Vector2(cos(current_end_a), sin(current_end_a)) * radius
		draw_line(Vector2(cos(current_end_a), sin(current_end_a)) * (radius * 0.25), tip, Color.WHITE, 2.5)

	# Slam ground telegraph
	if _current_attack == AttackKind.SLAM and _attack_stage == AttackStage.WINDUP:
		var radius := SLAM_IMPACT_RANGE_TILES * cell_px
		draw_circle(Vector2.ZERO, radius, SLAM_TELEGRAPH_COLOR)
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, SOUL_BLUE_COLOR, 2.0)

	# Slam expanding energy wave
	if _slam_wave_timer > 0.0:
		var progress := 1.0 - (_slam_wave_timer / 0.35)
		var wave_r := lerpf(cell_px * 0.6, cell_px * 3.0, progress)
		draw_arc(Vector2.ZERO, wave_r, 0.0, TAU, 28, Color(SLAM_WAVE_COLOR.r, SLAM_WAVE_COLOR.g, SLAM_WAVE_COLOR.b, 1.0 - progress), 2.5)
	_draw_boss_hit_sparks()
