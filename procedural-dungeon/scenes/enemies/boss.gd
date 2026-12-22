class_name Boss
extends Enemy
## Boss actor for the Boss Room encounter (Issue #35, #49).

signal phase_changed(phase: int)
signal melee_telegraph_started(target_cell: Vector2i)
signal ranged_telegraph_started(target_cell: Vector2i)
signal ranged_attack_fired(projectiles: Array)
signal ground_slam_telegraph_started(center_cell: Vector2i)
signal ground_slam_impacted(center_cell: Vector2i, hit_player: bool, damage: int)
signal charge_telegraph_started(direction: Vector2i, path: Array[Vector2i])
signal charge_started(direction: Vector2i)
signal charge_finished(stop_cell: Vector2i)
signal charge_stunned(stop_cell: Vector2i, obstacle_cell: Vector2i, stun_ticks: int)
signal summon_minions_requested(spawn_cells: Array[Vector2i], seed_value: int)

const BOSS_MAX_HP: int = 1500
const BOSS_ATTACK_DAMAGE: int = 15
const BOSS_DETECTION_RANGE: int = 16
const BOSS_RANGED_MIN_RANGE: int = 2
const BOSS_RANGED_MAX_RANGE: int = 7
const BOSS_RANGED_COOLDOWN: float = 2.4
const BOSS_RANGED_TELEGRAPH_DURATION: float = 0.35
const BOSS_RANGED_DAMAGE: int = 12
const BOSS_RANGED_PROJECTILE_RANGE: float = 8.0
const BOSS_SLAM_TELEGRAPH_TICKS: int = 42
const BOSS_SLAM_TELEGRAPH_DURATION: float = float(BOSS_SLAM_TELEGRAPH_TICKS) / 60.0
const BOSS_SLAM_COOLDOWN: float = 4.5
const BOSS_SLAM_INITIAL_COOLDOWN: float = 1.5
const BOSS_SLAM_TRIGGER_RANGE: int = 3
const BOSS_SLAM_DAMAGE: int = 22
const BOSS_SLAM_IMPACT_FLASH_DURATION: float = 0.25
const BOSS_CHARGE_TELEGRAPH_TICKS: int = 30
const BOSS_CHARGE_TELEGRAPH_DURATION: float = float(BOSS_CHARGE_TELEGRAPH_TICKS) / 60.0
const BOSS_CHARGE_STEP_INTERVAL: float = 2.0 / 60.0
const BOSS_CHARGE_COOLDOWN: float = 5.5
const BOSS_CHARGE_INITIAL_COOLDOWN: float = 2.5
const BOSS_CHARGE_MIN_RANGE: int = 2
const BOSS_CHARGE_MAX_CELLS: int = 32
const BOSS_CHARGE_DAMAGE: int = 20
const BOSS_PHASE2_COOLDOWN_SCALE: float = 0.80
const BOSS_PHASE1_RECOVERY_TICKS: int = 60
const BOSS_PHASE2_RECOVERY_TICKS: int = 30
const BOSS_MELEE_TELEGRAPH_TICKS: int = 18
const BOSS_CHARGE_STUN_TICKS: int = 120
const BOSS_PHASE2_MINION_COUNT: int = 2
const BOSS_MINION_RNG_SALT: int = 0x517CC1B7
const TICK_TIMER_EPSILON: float = 0.0001

const BOSS_BODY_COLOR := Color("#ebcb8b")
const BOSS_AGGRO_COLOR := Color("#bf616a")
const BOSS_PHASE2_COLOR := Color("#e04f5f")
const BOSS_PHASE2_AURA_COLOR := Color(1.0, 0.35, 0.2, 0.75)
const BOSS_TELEGRAPH_COLOR := Color("#f0c674")
const BOSS_SLAM_WARNING_COLOR := Color(0.95, 0.2, 0.2, 1.0)
const BOSS_CHARGE_TELEGRAPH_COLOR := Color(0.95, 0.28, 0.22, 1.0)
const BOSS_BORDER_COLOR := Color("#eceff4")

var _phase_two: bool = false
var _phase2_summoned: bool = false
var _encounter_seed: int = 0
var _room_bounds: Rect2i = Rect2i()
var _ranged_cooldown: float = 0.0
var _ranged_telegraph_timer: float = 0.0
var _ranged_telegraph_target_cell: Vector2i = Vector2i(-1, -1)
var _is_telegraphing_ranged: bool = false
var _slam_cooldown: float = 0.0
var _slam_telegraph_timer: float = 0.0
var _slam_target_cell: Vector2i = Vector2i(-1, -1)
var _is_telegraphing_slam: bool = false
var _slam_impact_flash_timer: float = 0.0
var _slam_impact_flash_cell: Vector2i = Vector2i(-1, -1)
var _charge_cooldown: float = 0.0
var _charge_telegraph_timer: float = 0.0
var _charge_telegraph_ticks_remaining: int = 0
var _charge_direction: Vector2i = Vector2i.ZERO
var _is_telegraphing_charge: bool = false
var _is_charging: bool = false
var _charge_hit_player: bool = false
var _resolving_ability_hit: bool = false
var _recovery_ticks_remaining: int = 0
var _stun_ticks_remaining: int = 0
var _is_telegraphing_melee: bool = false
var _melee_telegraph_ticks_remaining: int = 0
var _melee_target_cell: Vector2i = Vector2i(-1, -1)


func _init() -> void:
	_attack_damage = BOSS_ATTACK_DAMAGE


func setup(
	new_grid: DungeonGrid,
	target_cell: Vector2i,
	initial_hp: int = BOSS_MAX_HP
) -> Dictionary:
	var result: Dictionary = super.setup(new_grid, target_cell, initial_hp)
	if result.get("ok", false):
		_attack_damage = BOSS_ATTACK_DAMAGE
		_phase_two = false
		_phase2_summoned = false
		_encounter_seed = 0
		_room_bounds = Rect2i()
		_ranged_cooldown = 0.0
		_ranged_telegraph_timer = 0.0
		_ranged_telegraph_target_cell = Vector2i(-1, -1)
		_is_telegraphing_ranged = false
		_slam_cooldown = BOSS_SLAM_INITIAL_COOLDOWN
		_slam_telegraph_timer = 0.0
		_slam_target_cell = Vector2i(-1, -1)
		_is_telegraphing_slam = false
		_slam_impact_flash_timer = 0.0
		_slam_impact_flash_cell = Vector2i(-1, -1)
		_charge_cooldown = BOSS_CHARGE_INITIAL_COOLDOWN
		_charge_telegraph_timer = 0.0
		_charge_telegraph_ticks_remaining = 0
		_charge_direction = Vector2i.ZERO
		_is_telegraphing_charge = false
		_is_charging = false
		_charge_hit_player = false
		_resolving_ability_hit = false
		_recovery_ticks_remaining = 0
		_stun_ticks_remaining = 0
		_is_telegraphing_melee = false
		_melee_telegraph_ticks_remaining = 0
		_melee_target_cell = Vector2i(-1, -1)
		if _current_hp > 0 and _current_hp * 2 < _max_hp:
			_phase_two = true
	return result


func get_detection_range() -> int:
	return BOSS_DETECTION_RANGE


func set_encounter_seed(seed_value: int) -> void:
	_encounter_seed = seed_value


func get_encounter_seed() -> int:
	return _encounter_seed


func set_room_bounds(bounds: Rect2i) -> void:
	_room_bounds = bounds


func get_room_bounds() -> Rect2i:
	return _room_bounds


func _grid_cell_world_position(target_cell: Vector2i) -> Vector2:
	if grid == null:
		return global_position
	var effect_parent := get_parent()
	if effect_parent is Node2D:
		return (effect_parent as Node2D).to_global(grid.cell_center(target_cell))
	return grid.cell_center(target_cell)


func _get_archetype_frames() -> Array[Rect2]:
	var moving := _move_cooldown > 0.0 or _is_charging
	return Atlas.BIG_DEMON_RUN_FRAMES if moving else Atlas.BIG_DEMON_IDLE_FRAMES


func _get_boss_tint() -> Color:
	if is_stunned():
		return Color(0.66, 0.72, 0.94, 1.0)
	if _is_charging:
		return Color(1.5, 0.55, 0.45, 1.0)
	if _is_telegraphing_slam:
		var slam_pulse := int(floor(_slam_telegraph_timer * 18.0)) % 2 == 0
		return Color(1.55, 0.45, 0.45, 1.0) if slam_pulse else (Color(1.35, 0.55, 0.55, 1.0) if is_phase_two() else Color.WHITE)
	if _is_telegraphing_charge:
		var charge_pulse := int(floor(_charge_telegraph_timer * 18.0)) % 2 == 0
		return Color(1.45, 0.65, 0.45, 1.0) if charge_pulse else (Color(1.35, 0.55, 0.55, 1.0) if is_phase_two() else Color.WHITE)
	if _is_telegraphing_melee:
		var melee_pulse := (_melee_telegraph_ticks_remaining / 3) % 2 == 0
		return Color(1.5, 0.75, 0.35, 1.0) if melee_pulse else Color(1.35, 0.55, 0.55, 1.0)
	if _is_telegraphing_ranged:
		var pulse_on := int(floor(_ranged_telegraph_timer * 18.0)) % 2 == 0
		return Color(1.4, 1.1, 0.65, 1.0) if pulse_on else (Color(1.35, 0.55, 0.55, 1.0) if is_phase_two() else Color.WHITE)
	if is_recovering():
		return Color(1.1, 0.62, 0.62, 1.0) if is_phase_two() else Color(0.84, 0.84, 0.90, 1.0)
	if is_phase_two():
		return Color(1.35, 0.55, 0.55, 1.0)
	return Color.WHITE


func _update_visual_sprite() -> void:
	if _visual_sprite == null or not is_instance_valid(_visual_sprite):
		return
	_visual_sprite.texture = _sprite_sheet
	if _sprite_sheet == null:
		return
	var frames := _get_archetype_frames()
	var region: Rect2 = frames[_anim_frame % frames.size()]
	var side := DungeonGrid.CELL_SIZE * 0.85
	var draw_size := region.size * (side / maxf(region.size.x, region.size.y))
	_visual_sprite.region_enabled = true
	_visual_sprite.region_rect = region
	_visual_sprite.flip_h = _facing_left
	_visual_sprite.scale = Vector2(
		draw_size.x / region.size.x,
		draw_size.y / region.size.y
	)
	_visual_sprite.modulate = _get_boss_tint()
	var base_position := Vector2(
		0.0,
		float(DungeonGrid.CELL_SIZE) * 0.45 - draw_size.y * 0.5
	)
	_visual_sprite.position = base_position \
		+ (_visual_world_position - position) \
		+ Vector2(0.0, _get_visual_bob_offset())
	_apply_hit_feedback_to_sprite()


func is_phase_two() -> bool:
	return is_alive() and (_phase_two or _current_hp * 2 < _max_hp)


func is_ranged_telegraphing() -> bool:
	return _is_telegraphing_ranged


func get_ranged_cooldown() -> float:
	return _ranged_cooldown


func is_slam_telegraphing() -> bool:
	return _is_telegraphing_slam


func get_slam_target_cell() -> Vector2i:
	return _slam_target_cell


func get_slam_telegraph_ticks_remaining() -> int:
	if not _is_telegraphing_slam:
		return 0
	return ceili(maxf(_slam_telegraph_timer - 0.0001, 0.0) * 60.0)


func get_slam_cooldown() -> float:
	return _slam_cooldown


func is_charge_telegraphing() -> bool:
	return _is_telegraphing_charge


func is_charging() -> bool:
	return _is_charging


func is_recovering() -> bool:
	return _recovery_ticks_remaining > 0


func get_recovery_ticks_remaining() -> int:
	return _recovery_ticks_remaining


func is_stunned() -> bool:
	return _stun_ticks_remaining > 0


func get_stun_ticks_remaining() -> int:
	return _stun_ticks_remaining


func is_melee_telegraphing() -> bool:
	return _is_telegraphing_melee


func get_melee_telegraph_ticks_remaining() -> int:
	return _melee_telegraph_ticks_remaining if _is_telegraphing_melee else 0


func get_charge_direction() -> Vector2i:
	return _charge_direction


func get_charge_cooldown() -> float:
	return _charge_cooldown


func _cooldown_scale() -> float:
	return BOSS_PHASE2_COOLDOWN_SCALE if is_phase_two() else 1.0


func get_effective_move_interval() -> float:
	return _move_interval * _cooldown_scale()


func get_effective_attack_interval() -> float:
	return _attack_interval * _cooldown_scale()


func get_effective_ranged_cooldown() -> float:
	return BOSS_RANGED_COOLDOWN * _cooldown_scale()


func get_effective_slam_cooldown() -> float:
	return BOSS_SLAM_COOLDOWN * _cooldown_scale()


func get_effective_charge_cooldown() -> float:
	return BOSS_CHARGE_COOLDOWN * _cooldown_scale()


func get_ranged_damage() -> int:
	return int(floor(float(BOSS_RANGED_DAMAGE) * _damage_multiplier))


func get_slam_damage() -> int:
	return int(floor(float(BOSS_SLAM_DAMAGE) * _damage_multiplier))


func get_charge_damage() -> int:
	return int(floor(float(BOSS_CHARGE_DAMAGE) * _damage_multiplier))


func is_attack_target_in_range(target: Node) -> bool:
	if _resolving_ability_hit:
		return target != null and is_instance_valid(target)
	return super.is_attack_target_in_range(target)


func _can_be_hit_stunned() -> bool:
	return false


func take_damage(amount: int, source: Node = null) -> Dictionary:
	var result: Dictionary = super.take_damage(amount, source)
	_update_phase_after_damage(result)
	return result


func take_damage_over_time(amount: int, source: Node = null) -> Dictionary:
	var result: Dictionary = super.take_damage_over_time(amount, source)
	_update_phase_after_damage(result)
	return result


func _update_phase_after_damage(result: Dictionary) -> void:
	if result.get("ok", false) and is_alive():
		if not _phase_two and _current_hp * 2 < _max_hp:
			_phase_two = true
			if _recovery_ticks_remaining > BOSS_PHASE2_RECOVERY_TICKS:
				_recovery_ticks_remaining = BOSS_PHASE2_RECOVERY_TICKS
			phase_changed.emit(2)
			if not _phase2_summoned:
				_request_phase2_minions()
			CombatVfxScript.spawn(get_parent(), &"phase_burst", global_position, Vector2.UP, 1.2)
			queue_redraw()


func _start_recovery() -> void:
	_recovery_ticks_remaining = (
		BOSS_PHASE2_RECOVERY_TICKS if is_phase_two() else BOSS_PHASE1_RECOVERY_TICKS
	)


func _is_internal_charge_obstacle(check_cell: Vector2i) -> bool:
	if grid == null or not grid.in_bounds(check_cell):
		return false
	if grid.is_cell_solid(check_cell):
		return true
	if grid.is_floor(check_cell):
		return false
	if _room_bounds.has_area():
		return _room_bounds.grow(-1).has_point(check_cell)
	return (
		check_cell.x > 0
		and check_cell.y > 0
		and check_cell.x < grid.width - 1
		and check_cell.y < grid.height - 1
	)


func _compute_minion_summon_seed() -> int:
	var base_seed: int = _encounter_seed
	if base_seed == 0:
		base_seed = absi(cell.x * 73856093 ^ cell.y * 19349663 ^ _max_hp)
	return (base_seed ^ BOSS_MINION_RNG_SALT) & 0x7FFFFFFF


func _select_minion_spawn_cells(count: int, seed_value: int) -> Array[Vector2i]:
	var chosen: Array[Vector2i] = []
	if grid == null or count <= 0 or not _room_bounds.has_area():
		return chosen

	var min_x: int = maxi(_room_bounds.position.x, 0)
	var min_y: int = maxi(_room_bounds.position.y, 0)
	var max_x: int = mini(_room_bounds.end.x, grid.width)
	var max_y: int = mini(_room_bounds.end.y, grid.height)

	var player_cell := Vector2i(-999, -999)
	if _player != null and is_instance_valid(_player):
		player_cell = _read_entity_cell(_player)

	var candidates: Array[Vector2i] = []
	for y in range(min_y, max_y):
		for x in range(min_x, max_x):
			var candidate := Vector2i(x, y)
			if candidate == cell or candidate == player_cell:
				continue
			if not grid.is_walkable(candidate):
				continue
			if _occupancy_checker.is_valid() and bool(_occupancy_checker.call(candidate)):
				continue
			candidates.append(candidate)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in range(candidates.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp

	var limit: int = mini(count, candidates.size())
	for i in range(limit):
		chosen.append(candidates[i])
	return chosen


func _request_phase2_minions() -> void:
	_phase2_summoned = true
	var summon_seed: int = _compute_minion_summon_seed()
	var spawn_cells: Array[Vector2i] = _select_minion_spawn_cells(
		BOSS_PHASE2_MINION_COUNT,
		summon_seed
	)
	summon_minions_requested.emit(spawn_cells, summon_seed)


func _has_line_of_sight(target_cell: Vector2i) -> bool:
	if grid == null:
		return false

	var dx: int = target_cell.x - cell.x
	var dy: int = target_cell.y - cell.y
	var abs_dx: int = absi(dx)
	var abs_dy: int = absi(dy)
	var sx: int = signi(dx)
	var sy: int = signi(dy)
	var x: int = cell.x
	var y: int = cell.y
	var error: int = abs_dx - abs_dy

	while x != target_cell.x or y != target_cell.y:
		var prev_x: int = x
		var prev_y: int = y
		var doubled_error: int = 2 * error
		if doubled_error > -abs_dy:
			error -= abs_dy
			x += sx
		if doubled_error < abs_dx:
			error += abs_dx
			y += sy

		if x != prev_x and y != prev_y:
			if not grid.is_walkable(Vector2i(x, prev_y)) or not grid.is_walkable(Vector2i(prev_x, y)):
				return false

		var step := Vector2i(x, y)
		if step == target_cell:
			return true
		if not grid.is_walkable(step):
			return false
	return true


func step_ai(
	delta: float,
	player_override: Node = null,
	combat_manager_override: Node = null,
	occupancy_override: Callable = Callable()
) -> void:
	if not is_alive():
		return

	var ticks: int = 1 if _fixed_tick_managed else maxi(int(round(delta * 60.0)), 1)
	_move_cooldown = maxf(_move_cooldown - delta, 0.0)
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	_ranged_cooldown = maxf(_ranged_cooldown - delta, 0.0)
	_slam_cooldown = maxf(_slam_cooldown - delta, 0.0)
	_charge_cooldown = maxf(_charge_cooldown - delta, 0.0)
	if _slam_impact_flash_timer > 0.0:
		_slam_impact_flash_timer = maxf(_slam_impact_flash_timer - delta, 0.0)
		queue_redraw()

	var target_player: Node = player_override if player_override != null else _player
	if target_player == null or not is_instance_valid(target_player):
		return
	if target_player.has_method("is_alive") and not bool(target_player.is_alive()):
		return

	var player_cell: Vector2i = _read_entity_cell(target_player)
	var dx: int = player_cell.x - cell.x
	var dy: int = player_cell.y - cell.y
	var manhattan_distance: int = absi(dx) + absi(dy)
	var chebyshev_distance: int = maxi(absi(dx), absi(dy))

	if _state == State.IDLE:
		if manhattan_distance <= BOSS_DETECTION_RANGE:
			_state = State.AGGRO
			queue_redraw()
			aggro_entered.emit(self)
		else:
			return

	if _stun_ticks_remaining > 0:
		_stun_ticks_remaining = maxi(_stun_ticks_remaining - ticks, 0)
		queue_redraw()
		return

	if _recovery_ticks_remaining > 0:
		_recovery_ticks_remaining = maxi(_recovery_ticks_remaining - ticks, 0)
		queue_redraw()
		return

	if _is_telegraphing_slam:
		_slam_telegraph_timer = maxf(_slam_telegraph_timer - delta, 0.0)
		queue_redraw()
		if _slam_telegraph_timer <= TICK_TIMER_EPSILON:
			_execute_ground_slam(target_player, combat_manager_override)
		return

	if _is_telegraphing_charge:
		_charge_telegraph_ticks_remaining = maxi(_charge_telegraph_ticks_remaining - ticks, 0)
		_charge_telegraph_timer = float(_charge_telegraph_ticks_remaining) / 60.0
		queue_redraw()
		if _charge_telegraph_ticks_remaining <= 0:
			_is_telegraphing_charge = false
			_is_charging = true
			_charge_hit_player = false
			_move_cooldown = 0.0
			charge_started.emit(_charge_direction)
			queue_redraw()
		return

	if _is_charging:
		_step_room_charge(target_player, combat_manager_override, occupancy_override)
		return

	if _is_telegraphing_ranged:
		_ranged_telegraph_timer = maxf(_ranged_telegraph_timer - delta, 0.0)
		queue_redraw()
		if _ranged_telegraph_timer <= TICK_TIMER_EPSILON:
			_is_telegraphing_ranged = false
			_fire_ranged_spread(target_player, _ranged_telegraph_target_cell, combat_manager_override)
			_ranged_cooldown = get_effective_ranged_cooldown()
			_start_recovery()
			queue_redraw()
		return

	if _is_telegraphing_melee:
		_melee_telegraph_ticks_remaining = maxi(_melee_telegraph_ticks_remaining - ticks, 0)
		queue_redraw()
		if _melee_telegraph_ticks_remaining <= 0:
			_execute_melee_attack(target_player, combat_manager_override)
		return

	var phase_two := is_phase_two()
	if (
		phase_two
		and chebyshev_distance >= 3
		and _charge_cooldown <= TICK_TIMER_EPSILON
		and _can_trigger_room_charge_toward(player_cell)
	):
		if start_room_charge(_direction_toward(player_cell)):
			return

	if chebyshev_distance <= BOSS_SLAM_TRIGGER_RANGE and _slam_cooldown <= TICK_TIMER_EPSILON:
		if start_ground_slam(player_cell):
			return

	if manhattan_distance == ATTACK_RANGE:
		_update_facing(player_cell)
		if phase_two and _attack_cooldown <= TICK_TIMER_EPSILON:
			_is_telegraphing_melee = true
			_melee_telegraph_ticks_remaining = BOSS_MELEE_TELEGRAPH_TICKS
			_melee_target_cell = player_cell
			queue_redraw()
			melee_telegraph_started.emit(player_cell)
		return

	if (
		phase_two
		and chebyshev_distance >= BOSS_CHARGE_MIN_RANGE
		and _charge_cooldown <= TICK_TIMER_EPSILON
		and _can_trigger_room_charge_toward(player_cell)
	):
		if start_room_charge(_direction_toward(player_cell)):
			return

	if (
		chebyshev_distance >= BOSS_RANGED_MIN_RANGE
		and chebyshev_distance <= BOSS_RANGED_MAX_RANGE
		and _ranged_cooldown <= TICK_TIMER_EPSILON
		and _has_line_of_sight(player_cell)
	):
		_is_telegraphing_ranged = true
		_ranged_telegraph_timer = BOSS_RANGED_TELEGRAPH_DURATION
		_ranged_telegraph_target_cell = player_cell
		facing_direction = _closest_eight_direction(player_cell)
		queue_redraw()
		ranged_telegraph_started.emit(player_cell)
		return

	if manhattan_distance > ATTACK_RANGE and _move_cooldown <= TICK_TIMER_EPSILON:
		var occ_checker: Callable = (
			occupancy_override if occupancy_override.is_valid() else _occupancy_checker
		)
		if _try_step_toward(player_cell, occ_checker):
			_move_cooldown = get_effective_move_interval()


func _execute_melee_attack(
	target_player: Node,
	combat_manager_override: Node
) -> void:
	_is_telegraphing_melee = false
	_melee_telegraph_ticks_remaining = 0
	if target_player != null and is_instance_valid(target_player):
		var player_cell := _read_entity_cell(target_player)
		var manhattan := absi(player_cell.x - cell.x) + absi(player_cell.y - cell.y)
		if manhattan == ATTACK_RANGE:
			_update_facing(player_cell)
			var active_combat: Node = (
				combat_manager_override if combat_manager_override != null else _combat_manager
			)
			if active_combat != null and active_combat.has_method("resolve_attack"):
				var res: Dictionary = active_combat.resolve_attack(
					self,
					target_player,
					get_attack_damage()
				)
				if res.get("ok", false):
					attacked.emit(target_player, int(res.get("damage", get_attack_damage())))
	_attack_cooldown = get_effective_attack_interval()
	_start_recovery()
	queue_redraw()


## Starts a 42-tick (0.7s) 3x3 Ground Slam telegraph centered on [param target_cell].
func start_ground_slam(target_cell: Vector2i) -> bool:
	if not is_alive() or grid == null:
		return false
	if _state == State.IDLE:
		_state = State.AGGRO
		aggro_entered.emit(self)
	_slam_target_cell = target_cell
	_slam_telegraph_timer = BOSS_SLAM_TELEGRAPH_DURATION
	_is_telegraphing_slam = true
	_is_telegraphing_melee = false
	_melee_telegraph_ticks_remaining = 0
	_is_telegraphing_ranged = false
	_is_telegraphing_charge = false
	_is_charging = false
	_charge_direction = Vector2i.ZERO
	_charge_hit_player = false
	_recovery_ticks_remaining = 0
	_stun_ticks_remaining = 0
	_update_facing(target_cell)
	queue_redraw()
	ground_slam_telegraph_started.emit(target_cell)
	return true


func _execute_ground_slam(
	target_player: Node,
	combat_manager_override: Node
) -> void:
	_is_telegraphing_slam = false
	_slam_telegraph_timer = 0.0
	_slam_cooldown = get_effective_slam_cooldown()
	_slam_impact_flash_timer = BOSS_SLAM_IMPACT_FLASH_DURATION
	_slam_impact_flash_cell = _slam_target_cell
	if grid != null:
		CombatVfxScript.spawn(
			get_parent(),
			&"slam",
			_grid_cell_world_position(_slam_target_cell),
			Vector2(_slam_target_cell - cell),
			1.2
		)

	var hit_player := false
	var dealt_damage := 0
	if target_player != null and is_instance_valid(target_player):
		var player_alive := not target_player.has_method("is_alive") or bool(target_player.is_alive())
		var p_cell := _read_entity_cell(target_player)
		var in_slam_zone := (
			absi(p_cell.x - _slam_target_cell.x) <= 1
			and absi(p_cell.y - _slam_target_cell.y) <= 1
		)
		var player_invuln := (
			target_player.has_method("is_invulnerable")
			and bool(target_player.is_invulnerable())
		)
		if player_alive and in_slam_zone and not player_invuln:
			var slam_damage := get_slam_damage()
			var res := _deal_ability_damage(target_player, slam_damage, combat_manager_override)
			if res.get("ok", false):
				hit_player = true
				dealt_damage = int(res.get("damage", slam_damage))
				attacked.emit(target_player, dealt_damage)

	_start_recovery()
	queue_redraw()
	ground_slam_impacted.emit(_slam_target_cell, hit_player, dealt_damage)


func _can_trigger_room_charge_toward(player_cell: Vector2i) -> bool:
	if grid == null:
		return false
	var dx: int = player_cell.x - cell.x
	var dy: int = player_cell.y - cell.y
	if mini(absi(dx), absi(dy)) > 1:
		return false
	var dir := _direction_toward(player_cell)
	if dir == Vector2i.ZERO:
		return false
	# Internal obstacles (pillars/crates) along the charge line must NOT block
	# Room Charge from triggering — standing behind a pillar is a core bait.
	# Permanent walls/borders between Boss and player still block it.
	var steps: int = maxi(absi(dx), absi(dy))
	for step_idx in range(1, steps + 1):
		var check_cell: Vector2i = cell + dir * step_idx
		if not grid.in_bounds(check_cell) or not grid.is_floor(check_cell):
			return false
		if _room_bounds.size != Vector2i.ZERO and not _room_bounds.has_point(check_cell):
			return false
	return true


func _is_charge_cell_passable(check_cell: Vector2i) -> bool:
	if grid == null or not grid.is_walkable(check_cell):
		return false
	if _room_bounds.size != Vector2i.ZERO and not _room_bounds.has_point(check_cell):
		return false
	return true


## Starts an across-room charge telegraph along a cardinal direction.
func start_room_charge(direction: Vector2i = Vector2i.ZERO) -> bool:
	if not is_alive() or grid == null:
		return false
	var dir := direction
	if dir == Vector2i.ZERO:
		if _player != null and is_instance_valid(_player):
			dir = _direction_toward(_read_entity_cell(_player))
		else:
			dir = facing_direction
	if absi(dir.x) + absi(dir.y) != 1:
		dir = _direction_toward(cell + dir)
	if absi(dir.x) + absi(dir.y) != 1:
		return false
	if not _is_charge_cell_passable(cell + dir) or _is_cell_occupied(cell + dir, _occupancy_checker):
		return false
	if _state == State.IDLE:
		_state = State.AGGRO
		aggro_entered.emit(self)
	_charge_direction = dir
	_charge_telegraph_ticks_remaining = BOSS_CHARGE_TELEGRAPH_TICKS
	_charge_telegraph_timer = BOSS_CHARGE_TELEGRAPH_DURATION
	_is_telegraphing_charge = true
	_is_telegraphing_slam = false
	_is_telegraphing_melee = false
	_melee_telegraph_ticks_remaining = 0
	_is_telegraphing_ranged = false
	_is_charging = false
	_charge_hit_player = false
	_recovery_ticks_remaining = 0
	_stun_ticks_remaining = 0
	_set_facing(dir)
	queue_redraw()
	charge_telegraph_started.emit(dir, get_charge_telegraph_path())
	return true


## Returns all walkable cells from the Boss along its current charge direction up to a wall/locked door/room bound/occupied enemy.
func get_charge_telegraph_path() -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if grid == null or _charge_direction == Vector2i.ZERO:
		return path
	var next_cell: Vector2i = cell + _charge_direction
	while path.size() < BOSS_CHARGE_MAX_CELLS:
		if not _is_charge_cell_passable(next_cell) or _is_cell_occupied(next_cell, _occupancy_checker):
			break
		path.append(next_cell)
		next_cell += _charge_direction
	return path


func _step_room_charge(
	target_player: Node,
	combat_manager_override: Node,
	occupancy_override: Callable
) -> void:
	if _move_cooldown > TICK_TIMER_EPSILON:
		return
	var occ_checker: Callable = (
		occupancy_override if occupancy_override.is_valid() else _occupancy_checker
	)
	if grid == null or _charge_direction == Vector2i.ZERO:
		_finish_room_charge(target_player, occ_checker)
		return

	var next_cell: Vector2i = cell + _charge_direction
	var has_player := target_player != null and is_instance_valid(target_player)
	var player_cell := _read_entity_cell(target_player) if has_player else Vector2i(-999, -999)

	if has_player and not _charge_hit_player and (next_cell == player_cell or cell == player_cell):
		_try_deal_charge_contact_damage(target_player, combat_manager_override)

	var occ_blocked := _is_cell_occupied(next_cell, occ_checker)
	if not _is_charge_cell_passable(next_cell) or occ_blocked:
		var obstacle_cell := Vector2i(-1, -1)
		if not occ_blocked and _is_internal_charge_obstacle(next_cell):
			obstacle_cell = next_cell
		_finish_room_charge(target_player, occ_checker, obstacle_cell)
		return

	var old_cell := cell
	cell = next_cell
	_set_facing(_charge_direction)
	var from_visual_world := _get_rendered_movement_world_position()
	var effect_parent := get_parent()
	var trail_world_position := (
		(effect_parent as Node2D).to_global(from_visual_world)
		if effect_parent is Node2D else from_visual_world
	)
	CombatVfxScript.spawn(
		effect_parent,
		&"charge_trail",
		trail_world_position,
		Vector2(_charge_direction),
		1.5
	)
	position = grid.cell_center(cell)
	_start_visual_move(from_visual_world, position, BOSS_CHARGE_STEP_INTERVAL)
	_move_cooldown = BOSS_CHARGE_STEP_INTERVAL
	queue_redraw()
	moved.emit(old_cell, cell)


func _try_deal_charge_contact_damage(
	target_player: Node,
	combat_manager_override: Node
) -> void:
	if target_player == null or not is_instance_valid(target_player):
		return
	if target_player.has_method("is_alive") and not bool(target_player.is_alive()):
		return
	if target_player.has_method("is_invulnerable") and bool(target_player.is_invulnerable()):
		return
	var charge_damage := get_charge_damage()
	var res := _deal_ability_damage(target_player, charge_damage, combat_manager_override)
	if res.get("ok", false):
		_charge_hit_player = true
		attacked.emit(target_player, int(res.get("damage", charge_damage)))


func _finish_room_charge(
	target_player: Node,
	occ_checker: Callable,
	obstacle_cell: Vector2i = Vector2i(-1, -1)
) -> void:
	if grid != null and _charge_direction != Vector2i.ZERO:
		var has_player := (
			target_player != null
			and is_instance_valid(target_player)
			and (not target_player.has_method("is_alive") or bool(target_player.is_alive()))
		)
		var player_cell := _read_entity_cell(target_player) if has_player else Vector2i(-999, -999)
		var overlapping_at_stop := (
			(has_player and cell == player_cell)
			or _is_cell_occupied(cell, occ_checker)
		)
		if overlapping_at_stop:
			var back: Vector2i = -_charge_direction
			var candidate: Vector2i = cell + back
			for _step in BOSS_CHARGE_MAX_CELLS:
				if not _is_charge_cell_passable(candidate):
					break
				if (not has_player or candidate != player_cell) and not _is_cell_occupied(candidate, occ_checker):
					var old_cell := cell
					cell = candidate
					position = grid.cell_center(cell)
					_visual_world_position = position
					_visual_move_active = false
					_visual_move_elapsed = 0.0
					_visual_move_duration = 0.0
					_visual_bob_time = 0.0
					_update_visual_sprite()
					moved.emit(old_cell, cell)
					break
				candidate += back
		CombatVfxScript.spawn(
			get_parent(),
			&"charge_impact",
			_grid_cell_world_position(cell),
			Vector2(_charge_direction),
			1.4
		)
	_is_charging = false
	_charge_direction = Vector2i.ZERO
	_charge_cooldown = get_effective_charge_cooldown()
	_move_cooldown = get_effective_move_interval()
	if obstacle_cell != Vector2i(-1, -1) and is_alive():
		_stun_ticks_remaining = BOSS_CHARGE_STUN_TICKS
		_recovery_ticks_remaining = 0
		charge_stunned.emit(cell, obstacle_cell, BOSS_CHARGE_STUN_TICKS)
	else:
		_start_recovery()
	queue_redraw()
	charge_finished.emit(cell)


func _deal_ability_damage(
	target_player: Node,
	amount: int,
	combat_manager_override: Node
) -> Dictionary:
	var active_combat: Node = (
		combat_manager_override if combat_manager_override != null else _combat_manager
	)
	if active_combat != null and active_combat.has_method("resolve_attack"):
		_resolving_ability_hit = true
		var res: Dictionary = active_combat.resolve_attack(self, target_player, amount)
		_resolving_ability_hit = false
		return res
	if target_player.has_method("take_damage"):
		var direct_res: Variant = target_player.take_damage(amount, self)
		if direct_res is Dictionary and direct_res.get("ok", false):
			return {"ok": true, "damage": amount}
	return {"ok": false, "damage": 0}


func _fire_ranged_spread(
	target_player: Node,
	target_cell: Vector2i,
	combat_manager_override: Node
) -> Array:
	var spawned: Array = []
	if grid == null:
		return spawned
	var active_combat: Node = (
		combat_manager_override if combat_manager_override != null else _combat_manager
	)
	var center_dir: Vector2i = _closest_eight_direction(target_cell)
	var idx: int = EIGHT_DIRECTIONS.find(center_dir)
	if idx == -1:
		idx = 0
	var spread_dirs: Array[Vector2i] = [
		EIGHT_DIRECTIONS[(idx - 1 + EIGHT_DIRECTIONS.size()) % EIGHT_DIRECTIONS.size()],
		EIGHT_DIRECTIONS[idx],
		EIGHT_DIRECTIONS[(idx + 1) % EIGHT_DIRECTIONS.size()],
	]
	var target_provider := func(check_cell: Vector2i) -> Node:
		if target_player == null or not is_instance_valid(target_player):
			return null
		if target_player.has_method("is_alive") and not bool(target_player.is_alive()):
			return null
		if _read_entity_cell(target_player) == check_cell:
			return target_player
		return null
	var passable_checker := func(check_cell: Vector2i) -> bool:
		return grid != null and grid.is_walkable(check_cell)

	var parent_node := get_parent()
	for dir in spread_dirs:
		var proj := ProjectileScript.new()
		proj.is_enemy_projectile = true
		proj.vfx_style = &"boss"
		proj.set_fixed_tick_managed(_fixed_tick_managed)
		var setup_res: Dictionary = proj.setup(
			self,
			dir,
			grid,
			active_combat,
			get_ranged_damage(),
			BOSS_RANGED_PROJECTILE_RANGE,
			target_provider,
			passable_checker
		)
		if not setup_res.get("ok", false):
			proj.free()
			continue
		if parent_node != null:
			parent_node.add_child(proj)
		spawned.append(proj)

	ranged_attack_fired.emit(spawned)
	return spawned


## Boss HP is shown by the BossHealthBanner on the HUD, not above the sprite.
func is_health_bar_visible() -> bool:
	return false


func _draw_ground_slam_telegraph() -> void:
	var cell_size := float(DungeonGrid.CELL_SIZE)
	var center_offset := Vector2(_slam_target_cell - cell) * cell_size
	var progress: float = 1.0 - clampf(_slam_telegraph_timer / BOSS_SLAM_TELEGRAPH_DURATION, 0.0, 1.0)
	var crack_color := Color(1.0, 0.38, 0.26, lerpf(0.35, 0.95, progress))
	var half_extent := cell_size * 1.42
	for i in 8:
		var ray := Vector2.from_angle(TAU * float(i) / 8.0 + 0.13)
		var perpendicular := Vector2(-ray.y, ray.x)
		var start := center_offset + ray * 4.0
		var joint := center_offset + ray * half_extent * 0.55 + perpendicular * (4.0 if i % 2 == 0 else -4.0)
		var end := center_offset + ray * half_extent
		draw_line(start, joint, crack_color, 2.0)
		draw_line(joint, end, crack_color, 1.4)
		draw_line(joint, joint + perpendicular * 7.0, Color(crack_color, 0.8), 1.2)
	var ring_color := Color(1.0, 0.62, 0.32, 0.9)
	draw_arc(center_offset, cell_size * 0.42 + cell_size * 0.88 * progress,
		0.0, TAU, 32, ring_color, 2.0, true)
	draw_arc(center_offset, cell_size * 1.38, 0.0, TAU, 32,
		Color(ring_color, 0.32), 1.0, true)
	draw_arc(
		center_offset,
		cell_size * 0.25 + cell_size * 0.35 * progress,
		0.0,
		TAU,
		32,
		Color(1.0, 0.85, 0.55, 0.95),
		2.0
	)


func _draw_slam_impact_flash() -> void:
	var cell_size := float(DungeonGrid.CELL_SIZE)
	var center_offset := Vector2(_slam_impact_flash_cell - cell) * cell_size
	var ratio: float = clampf(_slam_impact_flash_timer / BOSS_SLAM_IMPACT_FLASH_DURATION, 0.0, 1.0)
	var area := Rect2(
		center_offset - Vector2.ONE * (cell_size * 1.5),
		Vector2.ONE * (cell_size * 3.0)
	)
	draw_arc(center_offset, cell_size * 1.48 * (1.0 - ratio * 0.45), 0.0, TAU, 32,
		Color(1.0, 0.45, 0.25, 0.95 * ratio), 3.0)
	draw_line(area.position, area.position + Vector2(area.size.x, area.size.y), Color(1.0, 0.55, 0.3, ratio * 0.45), 1.0)


func _draw_charge_telegraph() -> void:
	var path: Array[Vector2i] = get_charge_telegraph_path()
	if path.is_empty():
		return
	var progress: float = 1.0 - clampf(_charge_telegraph_timer / BOSS_CHARGE_TELEGRAPH_DURATION, 0.0, 1.0)
	var alpha: float = lerpf(0.35, 0.95, progress)
	var cell_size := float(DungeonGrid.CELL_SIZE)
	var direction := Vector2(_charge_direction)
	var perpendicular := Vector2(-direction.y, direction.x)
	var lane_color := Color(1.0, 0.52, 0.28, alpha * 0.7)
	var start := direction * (cell_size * 0.4)
	for path_cell in path:
		var center := Vector2(path_cell - cell) * cell_size
		var travel := direction.dot(center - start)
		var wave := sin(travel * 0.11 - _charge_telegraph_timer * 22.0)
		var wave_center := center + perpendicular * wave * 3.0
		draw_circle(wave_center, 2.5 + progress * 1.5, lane_color)
		draw_line(wave_center - perpendicular * 5.0, wave_center + perpendicular * 5.0, Color(lane_color, 0.75), 1.3)
	var line_color := Color(1.0, 0.76, 0.4, alpha)
	var tip := Vector2(path[path.size() - 1] - cell) * cell_size
	draw_line(start, tip, Color(line_color, 0.38), 1.2)
	var blocker_cell: Vector2i = path[path.size() - 1] + _charge_direction
	if _is_internal_charge_obstacle(blocker_cell):
		var blocker_offset := Vector2(blocker_cell - cell) * cell_size
		draw_arc(blocker_offset, cell_size * 0.46, 0.0, TAU, 24, Color(STUN_COLOR, alpha), 2.0)
	draw_arc(Vector2.ZERO, 9.0 + progress * 8.0, 0.0, TAU, 24, line_color, 2.2)


func _draw_melee_telegraph() -> void:
	if _melee_target_cell == Vector2i(-1, -1):
		return
	var cell_size := float(DungeonGrid.CELL_SIZE)
	var target_offset := Vector2(_melee_target_cell - cell) * cell_size
	var progress: float = 1.0 - clampf(
		float(_melee_telegraph_ticks_remaining) / float(BOSS_MELEE_TELEGRAPH_TICKS),
		0.0,
		1.0
	)
	var warn_color := Color(1.0, 0.48, 0.22, lerpf(0.45, 0.95, progress))
	var half := cell_size * 0.42
	draw_rect(
		Rect2(target_offset - Vector2.ONE * half, Vector2.ONE * (half * 2.0)),
		Color(warn_color, 0.22)
	)
	draw_rect(
		Rect2(target_offset - Vector2.ONE * half, Vector2.ONE * (half * 2.0)),
		warn_color,
		false,
		2.0
	)
	draw_arc(target_offset, cell_size * (0.22 + 0.2 * progress), 0.0, TAU, 20, warn_color, 1.8)


func _draw() -> void:
	if not _initialized or _is_dead:
		return
	var shadow_center := _visual_world_position - position + Vector2(
		0.0,
		DungeonGrid.CELL_SIZE * 0.34 + _get_visual_bob_offset()
	)
	CombatVfxScript.draw_shadow(self, shadow_center, DungeonGrid.CELL_SIZE * 0.72, 10.0)
	if _is_telegraphing_slam:
		_draw_ground_slam_telegraph()
	if _slam_impact_flash_timer > 0.0:
		_draw_slam_impact_flash()
	if _is_telegraphing_charge:
		_draw_charge_telegraph()
	if _is_telegraphing_melee:
		_draw_melee_telegraph()
	var side := DungeonGrid.CELL_SIZE * 0.85
	var visual_offset := Vector2.ZERO
	if _visual_sprite != null:
		visual_offset = _get_visual_health_bar_offset()
	if is_phase_two():
		var aura_radius := side * (0.66 + 0.05 * sin(_anim_time * 7.0))
		draw_arc(visual_offset + Vector2(0.0, side * 0.05), aura_radius, 0.0, TAU, 36,
			BOSS_PHASE2_AURA_COLOR, 2.2, true)
		draw_arc(visual_offset + Vector2(0.0, side * 0.05), aura_radius * 0.82, 0.3, TAU - 0.3,
			36, Color(1.0, 0.72, 0.36, 0.42), 1.0, true)
	if _is_telegraphing_ranged:
		var charge_progress := 1.0 - clampf(_ranged_telegraph_timer / BOSS_RANGED_TELEGRAPH_DURATION, 0.0, 1.0)
		for i in 5:
			var angle := TAU * float(i) / 5.0 + _anim_time * 2.0
			var orbit := Vector2.from_angle(angle) * (22.0 - charge_progress * 12.0)
			draw_circle(visual_offset + orbit, 1.5 + charge_progress * 1.2, Color(1.0, 0.89, 0.48, 0.9))

	if _sprite_sheet != null:
		var frames := _get_archetype_frames()
		var region: Rect2 = frames[_anim_frame % frames.size()]
		var draw_size := region.size * (side / maxf(region.size.x, region.size.y))
		if _visual_sprite == null:
			_draw_atlas_sprite(region, draw_size, _get_boss_tint())
	else:
		var rect := Rect2(Vector2.ONE * (-side * 0.5), Vector2.ONE * side)
		var fill_color := BOSS_BODY_COLOR
		if is_stunned():
			fill_color = STUNNED_BODY_COLOR
		elif _is_telegraphing_slam:
			var slam_pulse := int(floor(_slam_telegraph_timer * 18.0)) % 2 == 0
			fill_color = BOSS_SLAM_WARNING_COLOR if slam_pulse else (BOSS_PHASE2_COLOR if is_phase_two() else BOSS_AGGRO_COLOR)
		elif _is_telegraphing_charge or _is_charging:
			fill_color = BOSS_CHARGE_TELEGRAPH_COLOR
		elif _is_telegraphing_melee:
			fill_color = BOSS_TELEGRAPH_COLOR
		elif _is_telegraphing_ranged:
			var pulse_on := int(floor(_ranged_telegraph_timer * 18.0)) % 2 == 0
			fill_color = BOSS_TELEGRAPH_COLOR if pulse_on else (BOSS_PHASE2_COLOR if is_phase_two() else BOSS_AGGRO_COLOR)
		elif is_phase_two():
			fill_color = BOSS_PHASE2_COLOR
		elif _state == State.AGGRO:
			fill_color = BOSS_AGGRO_COLOR
		draw_rect(rect, fill_color)
		draw_rect(rect, BOSS_BORDER_COLOR, false, 2.0)
	if is_stunned():
		draw_arc(visual_offset, side * 0.56, 0.0, TAU, 24, Color(STUN_COLOR, 0.85), 2.0, true)
		_draw_stun_effect(side)
