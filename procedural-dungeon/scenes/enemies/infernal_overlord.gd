class_name InfernalOverlord
extends Boss
## Floor 3 Boss — Infernal Overlord (Infernal Depths).
## Two-phase boss:
## - Phase 1 (Infernal Overlord): 3x3 fire demon with thin burning armor, no weapon,
##   8-dir animations, alternating Infernal Trail Dash and Infernal Wallbreaker.
## - Phase Transition (<= 50% HP / 1750 HP): 1.5s invulnerable transformation, no HP restore,
##   triggers once, cancels Phase 1 actions.
## - Phase 2 (Infernal Fortress): 3x3 stationary living fire fortress, fixed sequence
##   (Infernal Barrage -> Infernal Barrage -> Molten Pursuit -> repeat).
## - Cooldown Scaling: HP Lost Ratio * 0.5 reduction (up to 50%), applied to all attacks
##   including running cooldowns; never scales telegraphs or inter-wave/inter-dash delays.

const InfernalSprites := preload("res://scripts/visuals/infernal_overlord_sprites.gd")
const LavaZoneScript := preload("res://scenes/enemies/lava_zone.gd")
const MoltenOrbScript := preload("res://scenes/enemies/molten_pursuit_orb.gd")

signal phase_transition_started(duration: float)
signal phase_transition_finished()
signal trail_dash_started(direction: Vector2)
signal wallbreaker_impacted(impact_cell: Vector2i, projectiles: Array)
signal barrage_wave_fired(wave_index: int, projectiles: Array)
signal molten_pursuit_spawned(orb: Node)
signal teleported_to_center(from_cell: Vector2i, to_cell: Vector2i)
signal dash_vfx_triggered(world_pos: Vector2, direction: Vector2)
signal wall_impact_vfx_triggered(world_pos: Vector2)

# Core Stats & Transition
const OVERLORD_MAX_HP: int = 3500
const PHASE_TRANSITION_DURATION: float = 1.5
const MAX_COOLDOWN_REDUCTION: float = 0.5
const MOVE_INTERVAL_P1: float = 0.32
const HIT_REACTION_DURATION: float = 0.12

# Phase 1: Infernal Trail Dash
const TRAIL_DASH_BASE_COOLDOWN: float = 5.0
const TRAIL_DASH_TELEGRAPH: float = 0.5
const TRAIL_DASH_SPEED_TILES: float = 11.0
const TRAIL_DASH_DAMAGE: int = 20
const TRAIL_DASH_OVERSHOOT_TILES: float = 2.0
const LAVA_DAMAGE: int = 2
const LAVA_INTERVAL: float = 0.5
const LAVA_DURATION: float = 3.0

# Phase 1: Infernal Wallbreaker
const WALLBREAKER_BASE_COOLDOWN: float = 9.0
const WALLBREAKER_TELEGRAPH: float = 0.65
const WALLBREAKER_SPEED_TILES: float = 13.0
const WALLBREAKER_DASH_COUNT: int = 3
const WALLBREAKER_INTER_DASH_DELAY: float = 0.5
const WALLBREAKER_PROJECTILES_PER_IMPACT: int = 7
const WALLBREAKER_PROJECTILE_SPEED_TILES: float = 4.5
const WALLBREAKER_PROJECTILE_DAMAGE: int = 12
const WALLBREAKER_DIRECT_DAMAGE: int = 20
const WALLBREAKER_PROJECTILE_RANGE_TILES: float = 14.0

# Phase 2: Infernal Barrage
const BARRAGE_BASE_COOLDOWN: float = 4.0
const BARRAGE_TELEGRAPH: float = 0.5
const BARRAGE_WAVES: int = 3
const BARRAGE_PROJECTILES_PER_WAVE: int = 5
const BARRAGE_INTER_WAVE_DELAY: float = 0.5
const BARRAGE_PROJECTILE_SPEED_TILES: float = 4.5
const BARRAGE_DIRECT_DAMAGE: int = 12
const BARRAGE_PROJECTILE_RANGE_TILES: float = 14.0
const BURN_DAMAGE: int = 2
const BURN_TICK_INTERVAL: float = 0.25
const BURN_DURATION: float = 3.0

# Phase 2: Molten Pursuit
const PURSUIT_BASE_COOLDOWN: float = 7.0
const PURSUIT_TELEGRAPH: float = 0.65

# Deterministic RNG salt
const OVERLORD_RNG_SALT: int = 0x6F1A4D29

enum BossState {
	IDLE,
	MOVE,
	TELEGRAPH,
	ATTACK,
	RECOVERY,
	PHASE_TRANSITION,
	PHASE2_COMBAT,
	HIT_REACTION,
	DEATH,
}

enum AttackKind {
	NONE,
	TRAIL_DASH,
	WALLBREAKER,
	INFERNAL_BARRAGE,
	MOLTEN_PURSUIT,
}

const PHASE2_SEQUENCE: Array[AttackKind] = [
	AttackKind.INFERNAL_BARRAGE,
	AttackKind.INFERNAL_BARRAGE,
	AttackKind.MOLTEN_PURSUIT,
]

var _boss_state: BossState = BossState.IDLE
var _current_attack: AttackKind = AttackKind.NONE
var _intro_locked: bool = false
var _aggro_active: bool = false

# Transition tracking
var _is_transitioning: bool = false
var _transition_timer: float = 0.0
var _phase2_triggered: bool = false

# Cooldowns (independent per attack)
var _trail_dash_cd: float = 1.0
var _wallbreaker_cd: float = 2.0
var _barrage_cd: float = 0.5
var _pursuit_cd: float = 1.5
var _last_cooldown_scale: float = 1.0

# Attack sequencing
var _p1_next_attack: AttackKind = AttackKind.TRAIL_DASH
var _p2_sequence_index: int = 0

# Telegraph / Attack / Recovery timers
var _stage_timer: float = 0.0
var _hit_reaction_timer: float = 0.0
var _facing_vec: Vector2 = Vector2.DOWN

# Dash state (Trail Dash & Wallbreaker)
var _dash_dir: Vector2 = Vector2.DOWN
var _dash_world_pos: Vector2 = Vector2.ZERO
var _dash_target_dist_px: float = 0.0
var _dash_traveled_px: float = 0.0
var _dash_hit_player: bool = false
var _dash_lava_cells_placed: Dictionary = {}
var _wallbreaker_dashes_done: int = 0
var _wallbreaker_waiting_inter_dash: bool = false

# Phase 2 Barrage wave state
var _barrage_waves_fired: int = 0
var _barrage_wave_timer: float = 0.0

# Deterministic RNG for projectiles
var _attack_rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Owned hazards / projectiles for cleanup on death
var _owned_projectiles: Array[Node] = []
var _owned_lava_zones: Array[Node] = []
var _owned_orbs: Array[Node] = []

# Teleport VFX & visual interpolation state
var _teleport_vfx_timer: float = 0.0
var _teleport_departure_pos: Vector2 = Vector2.ZERO
var _teleport_arrival_pos: Vector2 = Vector2.ZERO
const VISUAL_INTERP_SPEED: float = 18.0
const TELEPORT_VFX_DURATION: float = 0.45

# Dash trajectory telegraph (visual-only, derived from actual 3x3 dash trajectory)
var _telegraph_active: bool = false
var _telegraph_end_pos: Vector2 = Vector2.ZERO

# Visual-only dash burst & wall impact explosion/shockwave VFX (zero damage)
var _vfx_bursts: Array[Dictionary] = []
const MAX_VFX_BURSTS: int = 12


func _init() -> void:
	super._init()
	_attack_damage = TRAIL_DASH_DAMAGE
	_move_interval = MOVE_INTERVAL_P1


func _ready() -> void:
	super._ready()
	if _initialized:
		_visual_world_position = position
		_update_visual_sprite()
		sound_requested.emit(&"infernal_spawn")


func _process(delta: float) -> void:
	if not _initialized:
		return
	var v_delta := HitstopControllerScript.visual_delta(delta)
	if _teleport_vfx_timer > 0.0:
		_teleport_vfx_timer = maxf(_teleport_vfx_timer - v_delta, 0.0)
	_step_vfx_bursts(v_delta)
	advance_hit_feedback(v_delta)
	_advance_boss_hit_reaction(v_delta)
	if not _fixed_tick_managed and is_alive():
		step_tick(delta)
	# Smooth visual interpolation only; never modifies logical position, cell, or RNG
	var interp_alpha := clampf(VISUAL_INTERP_SPEED * v_delta, 0.0, 1.0)
	_visual_world_position = _visual_world_position.lerp(position, interp_alpha)
	_update_visual_sprite()
	queue_redraw()


func setup(
	new_grid: DungeonGrid,
	target_cell: Vector2i,
	initial_hp: int = OVERLORD_MAX_HP
) -> Dictionary:
	var result: Dictionary = super.setup(new_grid, target_cell, initial_hp)
	if result.get("ok", false):
		_attack_damage = TRAIL_DASH_DAMAGE
		_move_interval = MOVE_INTERVAL_P1
		_boss_state = BossState.IDLE
		_current_attack = AttackKind.NONE
		_intro_locked = false
		_aggro_active = false
		_is_transitioning = false
		_transition_timer = 0.0
		_phase2_triggered = false
		_phase_two = false
		_phase2_summoned = true
		_last_cooldown_scale = get_cooldown_scale()
		_trail_dash_cd = 1.0 * _last_cooldown_scale
		_wallbreaker_cd = 2.0 * _last_cooldown_scale
		_barrage_cd = 0.5 * _last_cooldown_scale
		_pursuit_cd = 1.5 * _last_cooldown_scale
		_p1_next_attack = AttackKind.TRAIL_DASH
		_p2_sequence_index = 0
		_stage_timer = 0.0
		_hit_reaction_timer = 0.0
		_facing_vec = Vector2.DOWN
		_dash_world_pos = position
		_dash_hit_player = false
		_dash_lava_cells_placed.clear()
		_wallbreaker_dashes_done = 0
		_wallbreaker_waiting_inter_dash = false
		_barrage_waves_fired = 0
		_barrage_wave_timer = 0.0
		_owned_projectiles.clear()
		_owned_lava_zones.clear()
		_owned_orbs.clear()
		_reseed_attack_rng()
		_visual_world_position = position
		_teleport_vfx_timer = 0.0
		_telegraph_active = false
		_telegraph_end_pos = position
		_vfx_bursts.clear()
		z_index = 2
		_update_visual_sprite()
		sound_requested.emit(&"infernal_spawn")
		queue_redraw()
	return result


func set_encounter_seed(seed_value: int) -> void:
	super.set_encounter_seed(seed_value)
	_reseed_attack_rng()


func _reseed_attack_rng() -> void:
	_attack_rng = RandomNumberGenerator.new()
	_attack_rng.seed = int(_encounter_seed) ^ OVERLORD_RNG_SALT


func get_boss_state() -> BossState:
	return _boss_state


func get_current_attack() -> AttackKind:
	return _current_attack


func get_next_phase1_attack() -> AttackKind:
	return _p1_next_attack


func get_next_phase2_attack() -> AttackKind:
	return PHASE2_SEQUENCE[_p2_sequence_index]


func get_phase() -> int:
	return 2 if is_phase_two() else 1


func get_phase_label() -> String:
	return "Phase 2" if is_phase_two() else "Phase 1"


## The fortress never leaves its spot, so the camera can make room for it.
func is_rooted() -> bool:
	return _phase2_triggered and is_alive()


func is_transitioning_phase() -> bool:
	return _is_transitioning


func is_invulnerable() -> bool:
	return _is_transitioning


func set_intro_locked(locked: bool) -> void:
	_intro_locked = locked


func is_intro_locked() -> bool:
	return _intro_locked


## 3x3 footprint centered on `cell`.
func covers_target_cell(target_cell: Vector2i) -> bool:
	return maxi(absi(target_cell.x - cell.x), absi(target_cell.y - cell.y)) <= 1


func get_hurtbox_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			cells.append(cell + Vector2i(dx, dy))
	return cells


## Cooldown Scaling formula:
## HP Lost Ratio = 1 - Current HP / Max HP
## Cooldown Reduction = min(HP Lost Ratio * 0.5, 0.5)
## Current Cooldown = Base Cooldown * (1 - Cooldown Reduction)
func get_hp_lost_ratio() -> float:
	if _max_hp <= 0:
		return 0.0
	return clampf(1.0 - float(_current_hp) / float(_max_hp), 0.0, 1.0)


func get_cooldown_reduction() -> float:
	return minf(get_hp_lost_ratio() * 0.5, MAX_COOLDOWN_REDUCTION)


func get_cooldown_scale() -> float:
	return 1.0 - get_cooldown_reduction()


func get_scaled_cooldown(base_cooldown: float) -> float:
	return base_cooldown * get_cooldown_scale()


func get_attack_cooldown_remaining(kind: AttackKind) -> float:
	match kind:
		AttackKind.TRAIL_DASH:
			return _trail_dash_cd
		AttackKind.WALLBREAKER:
			return _wallbreaker_cd
		AttackKind.INFERNAL_BARRAGE:
			return _barrage_cd
		AttackKind.MOLTEN_PURSUIT:
			return _pursuit_cd
		_:
			return 0.0


func _rescale_running_cooldowns() -> void:
	var new_scale := get_cooldown_scale()
	if _last_cooldown_scale > 0.0001 and not is_equal_approx(new_scale, _last_cooldown_scale):
		var ratio := new_scale / _last_cooldown_scale
		_trail_dash_cd *= ratio
		_wallbreaker_cd *= ratio
		_barrage_cd *= ratio
		_pursuit_cd *= ratio
	_last_cooldown_scale = new_scale


func take_damage(amount: int, source: Node = null) -> Dictionary:
	if not _initialized or not is_alive():
		return {"ok": false, "error": "not alive", "hp": _current_hp, "defeated": not is_alive()}
	if is_invulnerable():
		return {"ok": false, "error": "invulnerable", "hp": _current_hp, "defeated": false}
	if amount <= 0:
		return {"ok": false, "error": "invalid damage", "hp": _current_hp, "defeated": false}

	var result := super.take_damage(amount, source)
	if not result.get("ok", false):
		return result

	_sync_aggro_after_damage()
	_rescale_running_cooldowns()

	if not is_alive():
		_enter_death_state()
		return result

	_hit_reaction_timer = HIT_REACTION_DURATION
	if _boss_state == BossState.IDLE or _boss_state == BossState.MOVE:
		_boss_state = BossState.HIT_REACTION

	# Trigger Phase 2 transition at or below 50% HP (1750 HP), at most once
	if not _phase2_triggered and _current_hp > 0 and _current_hp * 2 <= _max_hp:
		_start_phase_transition()

	queue_redraw()
	return result


## Syncs _aggro_active when Enemy._apply_damage() transitions IDLE -> AGGRO on ranged hits.
func _sync_aggro_after_damage() -> void:
	if _state == State.AGGRO and not _aggro_active:
		_aggro_active = true


## Disable inherited Floor 1 Boss phase-2 minion summoning completely.
func _update_phase_after_damage(_result: Dictionary) -> void:
	pass


func take_damage_over_time(amount: int, source: Node = null) -> Dictionary:
	if not _initialized or not is_alive():
		return {"ok": false, "error": "not alive", "hp": _current_hp, "defeated": not is_alive()}
	if is_invulnerable():
		return {"ok": false, "error": "invulnerable", "hp": _current_hp, "defeated": false}
	var result := super.take_damage_over_time(amount, source)
	if not result.get("ok", false):
		return result
	_sync_aggro_after_damage()
	_rescale_running_cooldowns()
	if not is_alive():
		_enter_death_state()
		return result
	if not _phase2_triggered and _current_hp > 0 and _current_hp * 2 <= _max_hp:
		_start_phase_transition()
	return result


func _start_phase_transition() -> void:
	_clear_boss_hit_reaction()
	_phase2_triggered = true
	_is_transitioning = true
	_transition_timer = PHASE_TRANSITION_DURATION
	_boss_state = BossState.PHASE_TRANSITION
	_current_attack = AttackKind.NONE
	_stage_timer = 0.0
	_telegraph_active = false
	_wallbreaker_waiting_inter_dash = false
	_dash_lava_cells_placed.clear()
	# Snap cleanly to current cell center so Phase 2 Fortress is anchored
	if grid != null:
		position = grid.cell_center(cell)
	sound_requested.emit(&"infernal_transition")
	phase_transition_started.emit(PHASE_TRANSITION_DURATION)
	queue_redraw()


func _finish_phase_transition() -> void:
	_is_transitioning = false
	_transition_timer = 0.0
	_phase_two = true
	_boss_state = BossState.PHASE2_COMBAT
	_current_attack = AttackKind.NONE
	_p2_sequence_index = 0
	_barrage_cd = 0.4 * get_cooldown_scale()
	_pursuit_cd = 1.0 * get_cooldown_scale()

	# Teleport to the actual Boss Room center with departure & arrival effects (zero damage)
	var old_cell := cell
	var old_pos := position
	var dest_cell := _find_valid_boss_room_center()
	_teleport_departure_pos = old_pos
	_set_logical_cell(dest_cell)
	if grid != null:
		position = grid.cell_center(dest_cell)
	_teleport_arrival_pos = position
	_teleport_vfx_timer = TELEPORT_VFX_DURATION
	# Snap visual position instantaneously so boss does not interpolate across the room
	_visual_world_position = position
	_update_visual_sprite()
	teleported_to_center.emit(old_cell, dest_cell)

	phase_changed.emit(2)
	phase_transition_finished.emit()
	queue_redraw()


func _set_logical_cell(new_cell: Vector2i) -> void:
	if new_cell == cell:
		return
	var old_cell := cell
	cell = new_cell
	moved.emit(old_cell, cell)


func _is_footprint_walkable(center_cell: Vector2i) -> bool:
	if grid == null:
		return false
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := center_cell + Vector2i(dx, dy)
			if not grid.in_bounds(c) or not grid.is_walkable(c):
				return false
	return true


func _is_cell_in_boss_room(c: Vector2i) -> bool:
	if _room_bounds.size == Vector2i.ZERO:
		return true
	return _room_bounds.has_point(c)


func _find_valid_boss_room_center() -> Vector2i:
	if grid == null:
		return cell
	var target_center: Vector2i = cell
	if _room_bounds.size != Vector2i.ZERO:
		target_center = _room_bounds.position + _room_bounds.size / 2
	else:
		target_center = Vector2i(grid.width / 2, grid.height / 2)

	if _is_footprint_walkable(target_center) and _is_cell_in_boss_room(target_center):
		return target_center

	# Deterministic spiral search around center for nearest valid 3x3 cell inside Boss Room
	var max_radius := maxi(_room_bounds.size.x, _room_bounds.size.y) if _room_bounds.size != Vector2i.ZERO else maxi(grid.width, grid.height)
	for r in range(1, max_radius + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var candidate := target_center + Vector2i(dx, dy)
				if _is_cell_in_boss_room(candidate) and _is_footprint_walkable(candidate):
					return candidate
	return cell


func _enter_death_state() -> void:
	_boss_state = BossState.DEATH
	_current_attack = AttackKind.NONE
	_is_transitioning = false
	_stage_timer = 0.0
	_telegraph_active = false
	_vfx_bursts.clear()
	cleanup_owned_effects()
	sound_requested.emit(&"infernal_death")
	queue_redraw()


func cleanup_owned_effects() -> void:
	for proj in _owned_projectiles:
		if is_instance_valid(proj):
			if proj.has_method("queue_free"):
				proj.queue_free()
	_owned_projectiles.clear()

	for lava in _owned_lava_zones:
		if is_instance_valid(lava):
			if lava.has_method("clear_and_free"):
				lava.clear_and_free()
			else:
				lava.queue_free()
	_owned_lava_zones.clear()

	for orb in _owned_orbs:
		if is_instance_valid(orb):
			if orb.has_method("clear_and_free"):
				orb.clear_and_free()
			else:
				orb.queue_free()
	_owned_orbs.clear()

	if _player != null and is_instance_valid(_player) and _player.has_method("clear_burn"):
		_player.clear_burn(self)


func _exit_tree() -> void:
	cleanup_owned_effects()


func step_tick(delta: float) -> void:
	_fixed_tick_managed = true
	if not _initialized or not is_alive() or _boss_state == BossState.DEATH:
		return
	if _intro_locked:
		queue_redraw()
		return

	_anim_time += delta
	if _hit_reaction_timer > 0.0:
		_hit_reaction_timer = maxf(_hit_reaction_timer - delta, 0.0)
		if _hit_reaction_timer <= 0.0 and _boss_state == BossState.HIT_REACTION:
			_boss_state = BossState.PHASE2_COMBAT if is_phase_two() else BossState.IDLE

	# Phase transition takes priority and locks all combat
	if _is_transitioning:
		_transition_timer = maxf(_transition_timer - delta, 0.0)
		if _transition_timer <= 0.0:
			_finish_phase_transition()
		queue_redraw()
		return

	# Tick cooldowns
	_trail_dash_cd = maxf(_trail_dash_cd - delta, 0.0)
	_wallbreaker_cd = maxf(_wallbreaker_cd - delta, 0.0)
	_barrage_cd = maxf(_barrage_cd - delta, 0.0)
	_pursuit_cd = maxf(_pursuit_cd - delta, 0.0)
	if _move_cooldown > 0.0:
		_move_cooldown = maxf(_move_cooldown - delta, 0.0)

	if _player == null or not is_instance_valid(_player):
		queue_redraw()
		return
	if _player.has_method("is_alive") and not _player.is_alive():
		queue_redraw()
		return

	# Check aggro
	if not _aggro_active:
		var dist := _chebyshev_to_target()
		if dist <= get_detection_range():
			_aggro_active = true
			aggro_entered.emit(self)
		else:
			queue_redraw()
			return

	if is_phase_two():
		_step_phase2(delta)
	else:
		_step_phase1(delta)

	queue_redraw()


func _step_phase1(delta: float) -> void:
	# Active attack state machine
	if _current_attack == AttackKind.TRAIL_DASH:
		_step_trail_dash(delta)
		return
	if _current_attack == AttackKind.WALLBREAKER:
		_step_wallbreaker(delta)
		return
	if _boss_state == BossState.RECOVERY:
		_stage_timer = maxf(_stage_timer - delta, 0.0)
		if _stage_timer <= 0.0:
			_boss_state = BossState.IDLE
		return

	# Update facing toward player
	_update_facing_to_target()

	# Strictly alternate between Trail Dash and Wallbreaker; wait if next is on cooldown
	if _p1_next_attack == AttackKind.TRAIL_DASH:
		if _trail_dash_cd <= 0.0:
			_begin_trail_dash()
			return
	elif _p1_next_attack == AttackKind.WALLBREAKER:
		if _wallbreaker_cd <= 0.0:
			_begin_wallbreaker()
			return

	# Move slowly toward player while waiting for cooldown
	if _move_cooldown <= 0.0:
		var moved := _step_toward_target_p1()
		_boss_state = BossState.MOVE if moved else BossState.IDLE
		_move_cooldown = _move_interval


func compute_dash_trajectory(start_pos: Vector2, dir: Vector2, max_dist_px: float = -1.0) -> Vector2:
	if grid == null or dir.is_zero_approx():
		return start_pos
	var norm_dir := dir.normalized()
	var step_px := 4.0
	var max_px := max_dist_px if max_dist_px > 0.0 else float(maxi(grid.width, grid.height) * DungeonGrid.CELL_SIZE)
	var cur_pos := start_pos
	var traveled := 0.0
	while traveled < max_px:
		var next_step := minf(step_px, max_px - traveled)
		var probe := cur_pos + norm_dir * next_step
		if not _is_footprint_walkable(_pos_to_cell(probe)):
			break
		cur_pos = probe
		traveled += next_step
	return cur_pos


func get_telegraph_end_position() -> Vector2:
	return _telegraph_end_pos


func is_telegraph_active() -> bool:
	return _telegraph_active


func _spawn_vfx_burst(kind: StringName, world_pos: Vector2, dir: Vector2, duration: float) -> void:
	if _vfx_bursts.size() >= MAX_VFX_BURSTS:
		_vfx_bursts.pop_front()
	_vfx_bursts.append({
		"kind": kind,
		"pos": world_pos,
		"dir": dir.normalized() if not dir.is_zero_approx() else Vector2.DOWN,
		"age": 0.0,
		"duration": duration,
	})
	if kind == &"dash_burst":
		dash_vfx_triggered.emit(world_pos, dir)
	elif kind == &"wall_impact":
		wall_impact_vfx_triggered.emit(world_pos)


func _step_vfx_bursts(v_delta: float) -> void:
	if _vfx_bursts.is_empty():
		return
	var kept: Array[Dictionary] = []
	for b in _vfx_bursts:
		b["age"] = float(b["age"]) + v_delta
		if float(b["age"]) < float(b["duration"]):
			kept.append(b)
	_vfx_bursts = kept


func _begin_trail_dash() -> void:
	_current_attack = AttackKind.TRAIL_DASH
	_boss_state = BossState.TELEGRAPH
	_stage_timer = TRAIL_DASH_TELEGRAPH
	# Lock player position before beginning dash
	var target_pos := _get_target_world_pos()
	var diff := target_pos - position
	_dash_dir = diff.normalized() if not diff.is_zero_approx() else Vector2.DOWN
	_facing_vec = _dash_dir
	_dash_target_dist_px = diff.length() + TRAIL_DASH_OVERSHOOT_TILES * float(DungeonGrid.CELL_SIZE)
	_telegraph_end_pos = compute_dash_trajectory(position, _dash_dir, _dash_target_dist_px)
	_telegraph_active = true
	_dash_traveled_px = 0.0
	_dash_world_pos = position
	_dash_hit_player = false
	_dash_lava_cells_placed.clear()
	sound_requested.emit(&"infernal_dash_windup")


func _step_trail_dash(delta: float) -> void:
	if _boss_state == BossState.TELEGRAPH:
		_stage_timer = maxf(_stage_timer - delta, 0.0)
		if _stage_timer <= 0.0:
			_boss_state = BossState.ATTACK
			_telegraph_active = false
			_dash_world_pos = position
			_spawn_footprint_lava(cell)
			_spawn_vfx_burst(&"dash_burst", position, _dash_dir, 0.28)
			sound_requested.emit(&"infernal_dash")
			trail_dash_started.emit(_dash_dir)
		return

	if _boss_state == BossState.ATTACK:
		var step_px := TRAIL_DASH_SPEED_TILES * float(DungeonGrid.CELL_SIZE) * delta
		var next_pos := _dash_world_pos + _dash_dir * step_px
		var next_cell := _pos_to_cell(next_pos)
		if grid == null or not _is_footprint_walkable(next_cell):
			_spawn_vfx_burst(&"wall_impact", position, _dash_dir, 0.36)
			sound_requested.emit(&"infernal_wall_impact")
			_finish_trail_dash()
			return

		_dash_world_pos = next_pos
		position = _dash_world_pos
		_dash_traveled_px += step_px
		_set_logical_cell(next_cell)
		_spawn_footprint_lava(cell)
		_check_dash_player_hit(TRAIL_DASH_DAMAGE)

		if _dash_traveled_px >= _dash_target_dist_px:
			_finish_trail_dash()


func _finish_trail_dash() -> void:
	if grid != null:
		position = grid.cell_center(cell)
	_current_attack = AttackKind.NONE
	_trail_dash_cd = get_scaled_cooldown(TRAIL_DASH_BASE_COOLDOWN)
	_p1_next_attack = AttackKind.WALLBREAKER
	_boss_state = BossState.RECOVERY
	_stage_timer = 0.25


func _begin_wallbreaker() -> void:
	_current_attack = AttackKind.WALLBREAKER
	_boss_state = BossState.TELEGRAPH
	_stage_timer = WALLBREAKER_TELEGRAPH
	_wallbreaker_dashes_done = 0
	_wallbreaker_waiting_inter_dash = false
	_lock_wallbreaker_dash_direction()
	sound_requested.emit(&"infernal_dash_windup")


func _lock_wallbreaker_dash_direction() -> void:
	var target_pos := _get_target_world_pos()
	var diff := target_pos - position
	_dash_dir = diff.normalized() if not diff.is_zero_approx() else Vector2.DOWN
	_facing_vec = _dash_dir
	_dash_world_pos = position
	_dash_hit_player = false
	_telegraph_end_pos = compute_dash_trajectory(position, _dash_dir)
	_telegraph_active = true


func _step_wallbreaker(delta: float) -> void:
	if _boss_state == BossState.TELEGRAPH:
		_stage_timer = maxf(_stage_timer - delta, 0.0)
		if _stage_timer <= 0.0:
			_telegraph_active = false
			_boss_state = BossState.ATTACK
			_spawn_vfx_burst(&"dash_burst", position, _dash_dir, 0.28)
			sound_requested.emit(&"infernal_dash")
		return

	if _wallbreaker_waiting_inter_dash:
		_stage_timer = maxf(_stage_timer - delta, 0.0)
		if _stage_timer <= 0.0:
			_wallbreaker_waiting_inter_dash = false
			_telegraph_active = false
			_boss_state = BossState.ATTACK
			_spawn_vfx_burst(&"dash_burst", position, _dash_dir, 0.28)
			sound_requested.emit(&"infernal_dash")
		return

	if _boss_state == BossState.ATTACK:
		var step_px := WALLBREAKER_SPEED_TILES * float(DungeonGrid.CELL_SIZE) * delta
		var next_pos := _dash_world_pos + _dash_dir * step_px
		var next_cell := _pos_to_cell(next_pos)
		if grid == null or not _is_footprint_walkable(next_cell):
			# Wall collision reached with full 3x3 footprint!
			if grid != null:
				position = grid.cell_center(cell)
			var spawned := _emit_wallbreaker_wave(cell, -_dash_dir)
			_spawn_vfx_burst(&"wall_impact", position, _dash_dir, 0.38)
			sound_requested.emit(&"infernal_wall_impact")
			wallbreaker_impacted.emit(cell, spawned)
			_wallbreaker_dashes_done += 1
			if _wallbreaker_dashes_done >= WALLBREAKER_DASH_COUNT:
				_finish_wallbreaker()
			else:
				_wallbreaker_waiting_inter_dash = true
				_stage_timer = WALLBREAKER_INTER_DASH_DELAY
				_lock_wallbreaker_dash_direction()
			return

		_dash_world_pos = next_pos
		position = _dash_world_pos
		_set_logical_cell(next_cell)
		_check_dash_player_hit(WALLBREAKER_DIRECT_DAMAGE)


func _finish_wallbreaker() -> void:
	_current_attack = AttackKind.NONE
	_wallbreaker_waiting_inter_dash = false
	_wallbreaker_cd = get_scaled_cooldown(WALLBREAKER_BASE_COOLDOWN)
	_p1_next_attack = AttackKind.TRAIL_DASH
	_boss_state = BossState.RECOVERY
	_stage_timer = 0.30


func _emit_wallbreaker_wave(origin_cell: Vector2i, opposite_dir: Vector2) -> Array:
	var base_angle := opposite_dir.angle()
	var spawned: Array = []
	for _i in WALLBREAKER_PROJECTILES_PER_IMPACT:
		var offset := _attack_rng.randf_range(-PI * 0.5, PI * 0.5)
		var dir_vec := Vector2.from_angle(base_angle + offset)
		var proj := _spawn_boss_projectile(
			origin_cell,
			dir_vec,
			WALLBREAKER_PROJECTILE_SPEED_TILES,
			WALLBREAKER_PROJECTILE_DAMAGE,
			WALLBREAKER_PROJECTILE_RANGE_TILES,
			false
		)
		if proj != null:
			spawned.append(proj)
	return spawned


func _step_phase2(delta: float) -> void:
	# Boss is completely stationary in Phase 2
	if _current_attack == AttackKind.INFERNAL_BARRAGE:
		_step_barrage(delta)
		return
	if _current_attack == AttackKind.MOLTEN_PURSUIT:
		_step_molten_pursuit(delta)
		return
	if _boss_state == BossState.RECOVERY:
		_stage_timer = maxf(_stage_timer - delta, 0.0)
		if _stage_timer <= 0.0:
			_boss_state = BossState.PHASE2_COMBAT
		return

	_boss_state = BossState.PHASE2_COMBAT
	var next_attack: AttackKind = PHASE2_SEQUENCE[_p2_sequence_index]
	if next_attack == AttackKind.INFERNAL_BARRAGE:
		if _barrage_cd <= 0.0:
			_begin_barrage()
	elif next_attack == AttackKind.MOLTEN_PURSUIT:
		if _pursuit_cd <= 0.0:
			_begin_molten_pursuit()


func _begin_barrage() -> void:
	_current_attack = AttackKind.INFERNAL_BARRAGE
	_boss_state = BossState.TELEGRAPH
	_stage_timer = BARRAGE_TELEGRAPH
	_barrage_waves_fired = 0
	_barrage_wave_timer = 0.0


func _step_barrage(delta: float) -> void:
	if _boss_state == BossState.TELEGRAPH:
		_stage_timer = maxf(_stage_timer - delta, 0.0)
		if _stage_timer <= 0.0:
			_boss_state = BossState.ATTACK
			_fire_barrage_wave()
		return

	if _boss_state == BossState.ATTACK:
		_barrage_wave_timer = maxf(_barrage_wave_timer - delta, 0.0)
		if _barrage_wave_timer <= 0.0:
			_fire_barrage_wave()


func _fire_barrage_wave() -> void:
	var spawned: Array = []
	for _i in BARRAGE_PROJECTILES_PER_WAVE:
		var angle := _attack_rng.randf_range(0.0, TAU)
		var dir_vec := Vector2.from_angle(angle)
		var proj := _spawn_boss_projectile(
			cell,
			dir_vec,
			BARRAGE_PROJECTILE_SPEED_TILES,
			BARRAGE_DIRECT_DAMAGE,
			BARRAGE_PROJECTILE_RANGE_TILES,
			true
		)
		if proj != null:
			spawned.append(proj)
	sound_requested.emit(&"infernal_barrage")
	barrage_wave_fired.emit(_barrage_waves_fired, spawned)
	_barrage_waves_fired += 1
	if _barrage_waves_fired >= BARRAGE_WAVES:
		_current_attack = AttackKind.NONE
		_barrage_cd = get_scaled_cooldown(BARRAGE_BASE_COOLDOWN)
		_p2_sequence_index = (_p2_sequence_index + 1) % PHASE2_SEQUENCE.size()
		_boss_state = BossState.RECOVERY
		_stage_timer = 0.20
	else:
		_barrage_wave_timer = BARRAGE_INTER_WAVE_DELAY


func _begin_molten_pursuit() -> void:
	_current_attack = AttackKind.MOLTEN_PURSUIT
	_boss_state = BossState.TELEGRAPH
	_stage_timer = PURSUIT_TELEGRAPH


func _step_molten_pursuit(delta: float) -> void:
	if _boss_state == BossState.TELEGRAPH:
		_stage_timer = maxf(_stage_timer - delta, 0.0)
		if _stage_timer <= 0.0:
			_boss_state = BossState.ATTACK
			_spawn_molten_orb()
			_current_attack = AttackKind.NONE
			_pursuit_cd = get_scaled_cooldown(PURSUIT_BASE_COOLDOWN)
			_p2_sequence_index = (_p2_sequence_index + 1) % PHASE2_SEQUENCE.size()
			_boss_state = BossState.RECOVERY
			_stage_timer = 0.25


func _spawn_molten_orb() -> void:
	var parent_node := get_parent()
	if parent_node == null or grid == null or _player == null:
		return
	var orb: MoltenPursuitOrb = MoltenOrbScript.new()
	var init_dir := (_get_target_world_pos() - position).normalized()
	var res := orb.setup(grid, position, _player, self, init_dir)
	if not res.get("ok", false):
		return
	orb.set_fixed_tick_managed(_fixed_tick_managed)
	orb.lava_spawned.connect(func(lava_node: Node, _c: Vector2i): _owned_lava_zones.append(lava_node))
	parent_node.add_child(orb)
	_owned_orbs.append(orb)
	sound_requested.emit(&"infernal_pursuit")
	molten_pursuit_spawned.emit(orb)


func _spawn_boss_projectile(
	origin_cell: Vector2i,
	dir_vec: Vector2,
	speed_tiles: float,
	dmg: int,
	range_tiles: float,
	applies_burn: bool
) -> Projectile:
	var parent_node := get_parent()
	if parent_node == null or grid == null:
		return null
	var proj := Projectile.new()
	var res := proj.setup(
		self,
		dir_vec,
		grid,
		_combat_manager,
		dmg,
		range_tiles,
		_get_target_for_projectile
	)
	if not res.get("ok", false):
		return null
	proj.cell = origin_cell
	proj.position = grid.cell_center(origin_cell)
	proj.speed = speed_tiles * float(DungeonGrid.CELL_SIZE)
	proj.is_enemy_projectile = true
	proj.vfx_style = &"infernal_fire"
	if applies_burn:
		proj.burn_duration = BURN_DURATION
		proj.burn_damage = BURN_DAMAGE
		proj.burn_tick_interval = BURN_TICK_INTERVAL
	proj.set_fixed_tick_managed(_fixed_tick_managed)
	parent_node.add_child(proj)
	_owned_projectiles.append(proj)
	return proj


func _get_target_for_projectile(check_cell: Vector2i) -> Node:
	if _player == null or not is_instance_valid(_player):
		return null
	if _player.has_method("is_alive") and not _player.is_alive():
		return null
	var t_cell := _get_target_cell()
	if t_cell == check_cell:
		return _player
	return null


func _spawn_footprint_lava(center_cell: Vector2i) -> void:
	var parent_node := get_parent()
	if parent_node == null or grid == null or _player == null:
		return
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := center_cell + Vector2i(dx, dy)
			if _dash_lava_cells_placed.has(c):
				continue
			if not grid.in_bounds(c) or not grid.is_walkable(c):
				continue
			_dash_lava_cells_placed[c] = true
			var lava: LavaZone = LavaZoneScript.new()
			var res := lava.setup(grid, c, _player, self, LAVA_DURATION, LAVA_DAMAGE, LAVA_INTERVAL)
			if res.get("ok", false):
				lava.set_fixed_tick_managed(_fixed_tick_managed)
				parent_node.add_child(lava)
				_owned_lava_zones.append(lava)


func _check_dash_player_hit(dmg: int) -> void:
	if _dash_hit_player or _player == null or not is_instance_valid(_player):
		return
	var target_pos := _get_target_world_pos()
	var hit_radius := float(DungeonGrid.CELL_SIZE) * 1.45
	if position.distance_to(target_pos) <= hit_radius:
		_dash_hit_player = true
		if _combat_manager != null and is_instance_valid(_combat_manager) and _combat_manager.has_method("resolve_attack"):
			_combat_manager.resolve_attack(self, _player, dmg)
		elif _player.has_method("take_damage"):
			_player.take_damage(dmg, self)


func _step_toward_target_p1() -> bool:
	if grid == null or _player == null:
		return false
	var t_cell := _get_target_cell()
	var delta_cell := t_cell - cell
	var step := Vector2i(signi(delta_cell.x), signi(delta_cell.y))
	if step == Vector2i.ZERO:
		return false
	var next_cell := cell + step
	if _is_footprint_walkable(next_cell):
		_set_logical_cell(next_cell)
		position = grid.cell_center(cell)
		return true
	return false


func _update_facing_to_target() -> void:
	var diff := _get_target_world_pos() - position
	if not diff.is_zero_approx():
		_facing_vec = diff.normalized()


func _get_target_cell() -> Vector2i:
	if _player != null and _player.has_method("get_cell"):
		return _player.get_cell()
	if _player != null and "cell" in _player:
		return _player.get("cell")
	return cell


func _get_target_world_pos() -> Vector2:
	if _player is Node2D:
		return (_player as Node2D).position
	if grid != null:
		return grid.cell_center(_get_target_cell())
	return position


func _pos_to_cell(world_pos: Vector2) -> Vector2i:
	var cs := float(DungeonGrid.CELL_SIZE)
	return Vector2i(int(floor(world_pos.x / cs)), int(floor(world_pos.y / cs)))


func _chebyshev_to_target() -> int:
	var t := _get_target_cell()
	return maxi(absi(t.x - cell.x), absi(t.y - cell.y))


func get_visual_sprite() -> Sprite2D:
	return _visual_sprite


func _get_current_sprite_texture() -> Texture2D:
	var frame_idx := int(floor(_anim_time * 8.0))
	if _is_transitioning:
		var progress := 1.0 - (_transition_timer / PHASE_TRANSITION_DURATION)
		return InfernalSprites.get_transition_frame(progress)
	if is_phase_two():
		var action := &"idle"
		if _boss_state == BossState.DEATH:
			action = &"death"
		elif _hit_reaction_timer > 0.0:
			action = &"hit"
		elif _current_attack == AttackKind.INFERNAL_BARRAGE:
			action = &"barrage_windup" if _boss_state == BossState.TELEGRAPH else &"barrage_cast"
		elif _current_attack == AttackKind.MOLTEN_PURSUIT:
			action = &"pursuit_windup" if _boss_state == BossState.TELEGRAPH else &"pursuit_cast"
		return InfernalSprites.get_phase2_frame(action, frame_idx)
	var dir_name := InfernalSprites.dir_to_name(_facing_vec)
	var p1_action := &"idle"
	if _boss_state == BossState.DEATH:
		p1_action = &"death"
	elif _hit_reaction_timer > 0.0:
		p1_action = &"hit"
	elif _boss_state == BossState.TELEGRAPH:
		p1_action = &"windup"
	elif _current_attack == AttackKind.TRAIL_DASH and _boss_state == BossState.ATTACK:
		p1_action = &"trail_dash"
	elif _current_attack == AttackKind.WALLBREAKER and _boss_state == BossState.ATTACK:
		p1_action = &"wallbreaker"
	elif _boss_state == BossState.MOVE:
		p1_action = &"move"
	return InfernalSprites.get_phase1_frame(p1_action, dir_name, frame_idx)


## Overrides Boss._update_visual_sprite() so the inherited Floor 1 Big Demon atlas
## sprite is NEVER rendered; _visual_sprite exclusively displays InfernalOverlordSprites.
func _update_visual_sprite() -> void:
	if _visual_sprite == null or not is_instance_valid(_visual_sprite):
		return
	var tex := _get_current_sprite_texture()
	if tex == null:
		return
	_visual_sprite.texture = tex
	_visual_sprite.region_enabled = false
	_visual_sprite.region_rect = Rect2(Vector2.ZERO, tex.get_size())
	_visual_sprite.flip_h = false
	var target_px := float(DungeonGrid.CELL_SIZE) * 3.0
	var scale_val := target_px / float(InfernalSprites.FRAME_SIZE)
	_visual_sprite.scale = Vector2(scale_val, scale_val)
	_visual_sprite.modulate = Color.WHITE
	_visual_sprite.position = _visual_world_position - position
	_apply_hit_feedback_to_sprite()


## Sparks are drawn under the sprite, so they start at the edge of this larger body,
## about one cell from its centre.
func _get_hit_spark_distance() -> float:
	return float(DungeonGrid.CELL_SIZE)


func _draw() -> void:
	if not _initialized:
		return
	var cs := float(DungeonGrid.CELL_SIZE)
	var visual_offset := _visual_world_position - position

	# Dash trajectory telegraph (exact 3x3 trajectory line to wall boundary)
	if _telegraph_active and (_current_attack == AttackKind.TRAIL_DASH or _current_attack == AttackKind.WALLBREAKER):
		var end_local := _telegraph_end_pos - position
		var pulse := 0.72 + 0.28 * sin(_anim_time * 16.0)
		var is_wb := _current_attack == AttackKind.WALLBREAKER
		var corridor_col := Color(1.0, 0.22, 0.08, 0.22 * pulse) if is_wb else Color(1.0, 0.44, 0.10, 0.20 * pulse)
		var beam_col := Color(1.0, 0.85, 0.25, 0.85 * pulse) if is_wb else Color(1.0, 0.68, 0.18, 0.80 * pulse)
		draw_line(visual_offset, end_local, corridor_col, cs * 2.6)
		draw_line(visual_offset, end_local, beam_col, 4.0)
		draw_arc(end_local, cs * 0.7, 0.0, TAU, 20, beam_col, 2.5)
	elif _boss_state == BossState.TELEGRAPH:
		if _current_attack == AttackKind.INFERNAL_BARRAGE:
			draw_arc(visual_offset, cs * 1.75, 0.0, TAU, 32, Color(1.0, 0.55, 0.12, 0.65), 3.0)
		elif _current_attack == AttackKind.MOLTEN_PURSUIT:
			draw_arc(visual_offset, cs * 1.9, 0.0, TAU, 32, Color(1.0, 0.85, 0.25, 0.72), 4.0)

	# Visual-only dash bursts and wall-impact explosions/shockwaves (zero damage)
	for b in _vfx_bursts:
		var prog := clampf(float(b["age"]) / maxf(float(b["duration"]), 0.01), 0.0, 1.0)
		var alpha := 1.0 - prog
		var local_pos: Vector2 = (b["pos"] as Vector2) - position
		var b_dir: Vector2 = b["dir"]
		if b["kind"] == &"dash_burst":
			var r := cs * (0.8 + prog * 1.4)
			draw_arc(local_pos, r, 0.0, TAU, 20, Color(1.0, 0.52, 0.12, alpha * 0.75), 3.0)
			var perp := Vector2(-b_dir.y, b_dir.x)
			for s: float in [-1.0, 0.0, 1.0]:
				var start_p: Vector2 = local_pos + perp * (s * cs * 0.55)
				draw_line(start_p, start_p - b_dir * cs * (1.2 + prog * 1.0), Color(1.0, 0.78, 0.24, alpha * 0.85), 3.0)
		elif b["kind"] == &"wall_impact":
			var shock_r := cs * (0.9 + prog * 2.4)
			draw_circle(local_pos, cs * (1.1 * (1.0 - prog * 0.5)), Color(1.0, 0.32, 0.08, alpha * 0.55))
			draw_circle(local_pos, cs * (0.65 * (1.0 - prog * 0.4)), Color(1.0, 0.86, 0.28, alpha * 0.80))
			draw_arc(local_pos, shock_r, 0.0, TAU, 28, Color(1.0, 0.58, 0.14, alpha * 0.90), 4.5)
			for e in 6:
				var ea := TAU * float(e) / 6.0 + prog * 0.8
				var ep := local_pos + Vector2(cos(ea), sin(ea)) * (shock_r * 0.85)
				draw_circle(ep, 2.5 * alpha + 1.0, Color(1.0, 0.90, 0.45, alpha))

	# Teleport departure & arrival VFX (visual-only, zero damage)
	if _teleport_vfx_timer > 0.0:
		var t := clampf(_teleport_vfx_timer / TELEPORT_VFX_DURATION, 0.0, 1.0)
		var dep_local := _teleport_departure_pos - position
		var arr_local := _teleport_arrival_pos - position
		draw_arc(dep_local, cs * (1.2 + (1.0 - t) * 1.4), 0.0, TAU, 24, Color(1.0, 0.45, 0.10, t * 0.85), 4.0)
		draw_circle(arr_local, cs * (0.6 + t * 1.1), Color(1.0, 0.68, 0.18, t * 0.45))
		draw_arc(arr_local, cs * (1.0 + (1.0 - t) * 1.5), 0.0, TAU, 28, Color(1.0, 0.88, 0.35, t * 0.90), 4.0)

	_draw_boss_hit_sparks()
