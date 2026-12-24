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
signal burst_telegraph_started(gap_direction: Vector2i)
signal burst_attack_fired(projectiles: Array)
signal summon_minions_requested(spawn_cells: Array[Vector2i], seed_value: int)

const SeedUtils := preload("res://scripts/generation/seed_utils.gd")
const BOSS_MAX_HP: int = 1600
const BOSS_ATTACK_DAMAGE: int = 15
const BOSS_DETECTION_RANGE: int = 16
const BOSS_RANGED_MIN_RANGE: int = 1
const BOSS_RANGED_MAX_RANGE: int = 7
const BOSS_RANGED_COOLDOWN: float = 2.4
const BOSS_RANGED_TELEGRAPH_DURATION: float = 0.5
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
const BOSS_CHARGE_SPEED_PX_PER_SEC: float = float(DungeonGrid.CELL_SIZE) * 30.0
const BOSS_CHARGE_SUBSTEP_PX: float = 2.0
const BOSS_CHARGE_HIT_RADIUS_PX: float = float(DungeonGrid.CELL_SIZE) * 0.45
const BOSS_CHARGE_COOLDOWN: float = 5.5
const BOSS_CHARGE_INITIAL_COOLDOWN: float = 2.5
const BOSS_CHARGE_MIN_RANGE: int = 2
const BOSS_CHARGE_MAX_CELLS: int = 32
const BOSS_CHARGE_DAMAGE: int = 20
const BOSS_PHASE2_COOLDOWN_SCALE: float = 0.80
const BOSS_PHASE1_RECOVERY_TICKS: int = 45
const BOSS_PHASE2_RECOVERY_TICKS: int = 21
const BOSS_MELEE_TELEGRAPH_TICKS: int = 18
const BOSS_CHARGE_STUN_TICKS: int = 90
const BOSS_BURST_TELEGRAPH_DURATION: float = 1.0
const BOSS_BURST_COOLDOWN: float = 7.0
const BOSS_BURST_INITIAL_COOLDOWN: float = 2.0
const BOSS_BURST_DAMAGE: int = 14
const BOSS_BURST_PROJECTILE_RANGE: float = 7.5
const BOSS_PHASE2_MINION_COUNT: int = 2
const BOSS_MINION_RNG_SALT: int = 0x517CC1B7
const TICK_TIMER_EPSILON: float = 0.0001
const BOSS_VISUAL_SIZE_CELLS: float = 2.25
const BURST_DIRECTIONS: Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.UP + Vector2i.RIGHT,
	Vector2i.RIGHT,
	Vector2i.DOWN + Vector2i.RIGHT,
	Vector2i.DOWN,
	Vector2i.DOWN + Vector2i.LEFT,
	Vector2i.LEFT,
	Vector2i.UP + Vector2i.LEFT,
]

const BOSS_BODY_COLOR := Color("#ebcb8b")
const BOSS_AGGRO_COLOR := Color("#bf616a")
const BOSS_PHASE2_COLOR := Color("#e04f5f")
const BOSS_PHASE2_AURA_COLOR := Color(1.0, 0.35, 0.2, 0.75)
const BOSS_TELEGRAPH_COLOR := Color("#f0c674")
const BOSS_SLAM_WARNING_COLOR := Color(0.95, 0.2, 0.2, 1.0)
const BOSS_CHARGE_TELEGRAPH_COLOR := Color(0.95, 0.28, 0.22, 1.0)
const BOSS_BORDER_COLOR := Color("#eceff4")
const BOSS_HIT_SHAKE_AMPLITUDE_PX: float = 2.5
const BOSS_HIT_SHAKE_MAX_AMPLITUDE_PX: float = 3.0
const BOSS_HIT_SHAKE_DURATION: float = 0.10
const BOSS_SPARK_MIN_COUNT: int = 3
const BOSS_SPARK_MAX_COUNT: int = 5
const BOSS_SPARK_LIFETIME: float = 0.15
const BOSS_SPARK_MAX_ACTIVE: int = 40
const BOSS_HIT_SPARK_COLORS: Array[Color] = [
	Color("#ffd166"),
	Color("#ff8c42"),
	Color("#ff595e"),
]

static var _cosmetic_rng: RandomNumberGenerator = null

var _hitstop_frozen: bool = false
var _boss_hit_shake_timer: float = 0.0
var _boss_hit_shake_dir: Vector2 = Vector2.ZERO
var _boss_hit_shake_amplitude: float = 0.0
var _boss_hit_sparks: Array[Dictionary] = []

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
var _charge_vector: Vector2 = Vector2.ZERO
var _charge_world_pos: Vector2 = Vector2.ZERO
var _charge_last_open_cell: Vector2i = Vector2i.ZERO
var _charge_traveled_px: float = 0.0
var _is_telegraphing_charge: bool = false
var _is_charging: bool = false
var _charge_hit_player: bool = false
var _resolving_ability_hit: bool = false
var _recovery_ticks_remaining: int = 0
var _stun_ticks_remaining: int = 0
var _is_telegraphing_melee: bool = false
var _melee_telegraph_ticks_remaining: int = 0
var _melee_target_cell: Vector2i = Vector2i(-1, -1)
var _burst_cooldown: float = BOSS_BURST_INITIAL_COOLDOWN
var _burst_telegraph_timer: float = 0.0
var _burst_rotation_index: int = 0
var _is_telegraphing_burst: bool = false


func _init() -> void:
	_attack_damage = BOSS_ATTACK_DAMAGE


func _ready() -> void:
	super._ready()
	if _initialized:
		CombatVfxScript.spawn(
			get_parent(),
			&"phase_burst",
			global_position,
			Vector2.UP,
			BOSS_VISUAL_SIZE_CELLS
		)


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
		_charge_vector = Vector2.ZERO
		_charge_world_pos = Vector2.ZERO
		_charge_last_open_cell = cell
		_charge_traveled_px = 0.0
		_is_telegraphing_charge = false
		_is_charging = false
		_charge_hit_player = false
		_resolving_ability_hit = false
		_recovery_ticks_remaining = 0
		_stun_ticks_remaining = 0
		_is_telegraphing_melee = false
		_melee_telegraph_ticks_remaining = 0
		_melee_target_cell = Vector2i(-1, -1)
		_burst_cooldown = BOSS_BURST_INITIAL_COOLDOWN
		_burst_telegraph_timer = 0.0
		_burst_rotation_index = 0
		_is_telegraphing_burst = false
		_clear_boss_hit_reaction()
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
	var side := DungeonGrid.CELL_SIZE * BOSS_VISUAL_SIZE_CELLS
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


func is_burst_telegraphing() -> bool:
	return _is_telegraphing_burst


func covers_target_cell(target_cell: Vector2i) -> bool:
	var cell_size := float(DungeonGrid.CELL_SIZE)
	var frame_size: Vector2 = _get_archetype_frames()[0].size
	var draw_size := frame_size * (
		cell_size * BOSS_VISUAL_SIZE_CELLS / maxf(frame_size.x, frame_size.y)
	)
	var visual_center_y := cell_size * 0.45 - draw_size.y * 0.5
	var boss_bounds := Rect2(
		Vector2(-draw_size.x * 0.5, visual_center_y - draw_size.y * 0.5),
		draw_size
	)
	var target_cell_center := Vector2(target_cell - cell) * cell_size
	var target_bounds := Rect2(target_cell_center - Vector2.ONE * (cell_size * 0.5), Vector2.ONE * cell_size)
	return boss_bounds.intersects(target_bounds)


## The rendered body is a hurtbox; movement still uses only get_cell().
func get_hurtbox_cells() -> Array[Vector2i]:
	# Prefer the foot cell when equally close, so an adjacent target keeps its aim.
	var cells: Array[Vector2i] = [cell]
	var extent := ceili(BOSS_VISUAL_SIZE_CELLS)
	for y in range(-extent, 1 + extent):
		for x in range(-extent, 1 + extent):
			var candidate := cell + Vector2i(x, y)
			if candidate != cell and covers_target_cell(candidate):
				cells.append(candidate)
	return cells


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


func get_charge_vector() -> Vector2:
	return _charge_vector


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


func get_burst_damage() -> int:
	return int(floor(float(BOSS_BURST_DAMAGE) * _damage_multiplier))


func is_attack_target_in_range(target: Node) -> bool:
	if _resolving_ability_hit:
		return target != null and is_instance_valid(target)
	return super.is_attack_target_in_range(target)


func _can_be_hit_stunned() -> bool:
	return false


static func _get_cosmetic_rng() -> RandomNumberGenerator:
	if _cosmetic_rng == null:
		_cosmetic_rng = RandomNumberGenerator.new()
		_cosmetic_rng.randomize()
	return _cosmetic_rng


func set_hitstop_frozen(frozen: bool) -> void:
	_hitstop_frozen = frozen


func is_hitstop_frozen() -> bool:
	return _hitstop_frozen


func _get_hit_spark_colors() -> Array[Color]:
	return BOSS_HIT_SPARK_COLORS


func get_hit_knockback_offset() -> Vector2:
	return Vector2.ZERO


func get_boss_hit_shake_offset() -> Vector2:
	if _boss_hit_shake_timer <= 0.0 or _boss_hit_shake_amplitude <= 0.0:
		return Vector2.ZERO
	var t: float = clampf(_boss_hit_shake_timer / BOSS_HIT_SHAKE_DURATION, 0.0, 1.0)
	var wave: float = cos((1.0 - t) * PI * 3.0)
	return _boss_hit_shake_dir * (_boss_hit_shake_amplitude * t * wave)


func get_boss_hit_shake_timer() -> float:
	return _boss_hit_shake_timer


func get_boss_hit_spark_count() -> int:
	return _boss_hit_sparks.size()


func get_boss_hit_sparks() -> Array[Dictionary]:
	return _boss_hit_sparks.duplicate(true)


func _apply_hit_feedback_to_sprite() -> void:
	super._apply_hit_feedback_to_sprite()
	if _visual_sprite != null and is_instance_valid(_visual_sprite):
		_visual_sprite.position += get_boss_hit_shake_offset()


func _clear_boss_hit_reaction() -> void:
	_boss_hit_shake_timer = 0.0
	_boss_hit_shake_dir = Vector2.ZERO
	_boss_hit_shake_amplitude = 0.0
	_boss_hit_sparks.clear()


func _resolve_incoming_hit_direction(source: Node) -> Vector2:
	var attack_dir := Vector2.ZERO
	if source != null and is_instance_valid(source):
		if source is Projectile:
			attack_dir = (source as Projectile).velocity_dir
		elif source is Node2D:
			var src_2d := source as Node2D
			if is_inside_tree() and src_2d.is_inside_tree():
				attack_dir = global_position - src_2d.global_position
			else:
				attack_dir = position - src_2d.position
		elif source.has_method("get_flight_direction"):
			attack_dir = Vector2(source.get_flight_direction())
	if attack_dir.length_squared() < 0.0001:
		attack_dir = Vector2.RIGHT
	return attack_dir.normalized()


func _trigger_boss_hit_reaction(source: Node) -> void:
	var attack_dir := _resolve_incoming_hit_direction(source)
	_boss_hit_shake_dir = attack_dir
	_boss_hit_shake_timer = BOSS_HIT_SHAKE_DURATION
	_boss_hit_shake_amplitude = minf(BOSS_HIT_SHAKE_AMPLITUDE_PX, BOSS_HIT_SHAKE_MAX_AMPLITUDE_PX)

	var rng := _get_cosmetic_rng()
	var spark_count: int = rng.randi_range(BOSS_SPARK_MIN_COUNT, BOSS_SPARK_MAX_COUNT)
	var palette := _get_hit_spark_colors()
	var impact_origin := -attack_dir * (float(DungeonGrid.CELL_SIZE) * 0.45)
	for _i in spark_count:
		if _boss_hit_sparks.size() >= BOSS_SPARK_MAX_ACTIVE:
			_boss_hit_sparks.pop_front()
		var spread_angle: float = rng.randf_range(-1.1, 1.1)
		var base_dir := (-attack_dir).rotated(spread_angle)
		var speed: float = rng.randf_range(55.0, 105.0)
		var color: Color = palette[rng.randi_range(0, palette.size() - 1)] if not palette.is_empty() else Color.WHITE
		_boss_hit_sparks.append({
			"pos": impact_origin + Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-4.0, 4.0)),
			"vel": base_dir * speed,
			"age": 0.0,
			"lifetime": BOSS_SPARK_LIFETIME,
			"size": rng.randf_range(2.0, 3.0),
			"color": color,
		})
	_update_visual_sprite()
	queue_redraw()


func _advance_boss_hit_reaction(delta: float) -> void:
	if _hitstop_frozen or delta <= 0.0:
		return
	var had_effect := _boss_hit_shake_timer > 0.0 or not _boss_hit_sparks.is_empty()
	if _boss_hit_shake_timer > 0.0:
		_boss_hit_shake_timer = maxf(_boss_hit_shake_timer - delta, 0.0)
		if _boss_hit_shake_timer <= 0.0:
			_boss_hit_shake_amplitude = 0.0
			_boss_hit_shake_dir = Vector2.ZERO
	if not _boss_hit_sparks.is_empty():
		var remaining: Array[Dictionary] = []
		for spark in _boss_hit_sparks:
			var age: float = float(spark["age"]) + delta
			var lifetime: float = float(spark["lifetime"])
			if age < lifetime:
				spark["age"] = age
				spark["pos"] = spark["pos"] + spark["vel"] * delta
				remaining.append(spark)
		_boss_hit_sparks = remaining
	if had_effect:
		queue_redraw()


func _draw_boss_hit_sparks() -> void:
	if _boss_hit_sparks.is_empty():
		return
	for spark in _boss_hit_sparks:
		var age: float = float(spark["age"])
		var lifetime: float = maxf(float(spark["lifetime"]), 0.001)
		var alpha: float = clampf(1.0 - (age / lifetime), 0.0, 1.0)
		var col: Color = spark["color"]
		var draw_col := Color(col.r, col.g, col.b, col.a * alpha)
		var sz: float = float(spark["size"])
		var pos: Vector2 = spark["pos"]
		draw_rect(Rect2(pos - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz)), draw_col)


func _process(delta: float) -> void:
	if _hitstop_frozen:
		return
	super._process(delta)
	_advance_boss_hit_reaction(delta)
	_update_visual_sprite()


func take_damage(amount: int, source: Node = null) -> Dictionary:
	var result: Dictionary = super.take_damage(amount, source)
	if result.get("ok", false) and amount > 0:
		if is_alive():
			_trigger_boss_hit_reaction(source)
		else:
			_clear_boss_hit_reaction()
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
			CombatVfxScript.spawn(
				get_parent(),
				&"phase_burst",
				global_position,
				Vector2.UP,
				BOSS_VISUAL_SIZE_CELLS * 0.8
			)
			queue_redraw()


func _start_recovery() -> void:
	_recovery_ticks_remaining = (
		BOSS_PHASE2_RECOVERY_TICKS if is_phase_two() else BOSS_PHASE1_RECOVERY_TICKS
	)


func _is_internal_charge_obstacle(check_cell: Vector2i) -> bool:
	if grid == null or not grid.in_bounds(check_cell):
		return false
	# Only runtime-solid obstacles (pillars/crates) inside the room count as
	# collapsible internal obstacles; permanent WALL tiles (including octagon
	# beveled corners inside _room_bounds.grow(-1)) are exterior room borders.
	if not grid.is_cell_solid(check_cell):
		return false
	if _room_bounds.has_area():
		return _room_bounds.has_point(check_cell)
	return true


func _compute_minion_summon_seed() -> int:
	return (_encounter_seed ^ BOSS_MINION_RNG_SALT) & 0x7FFFFFFF


func _select_minion_spawn_cells(count: int, seed_value: int) -> Array[Vector2i]:
	var chosen: Array[Vector2i] = []
	if grid == null or count <= 0 or not _room_bounds.has_area():
		return chosen

	var player_cell := Vector2i(-999, -999)
	if _player != null and is_instance_valid(_player):
		player_cell = _read_entity_cell(_player)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for candidate in SeedUtils.shuffled_cells(_room_bounds, rng):
		if chosen.size() >= count:
			break
		if candidate == cell or candidate == player_cell:
			continue
		if not grid.is_walkable(candidate):
			continue
		if _occupancy_checker.is_valid() and bool(_occupancy_checker.call(candidate)):
			continue
		chosen.append(candidate)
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
	_burst_cooldown = maxf(_burst_cooldown - delta, 0.0)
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
			_charge_world_pos = _read_entity_local_position(self)
			_charge_last_open_cell = cell
			_charge_traveled_px = 0.0
			_move_cooldown = 0.0
			charge_started.emit(_charge_direction)
			queue_redraw()
		return

	if _is_charging:
		var step_delta: float = (1.0 / 60.0) if _fixed_tick_managed else delta
		_step_room_charge(step_delta, target_player, combat_manager_override, occupancy_override)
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

	if _is_telegraphing_burst:
		_burst_telegraph_timer = maxf(_burst_telegraph_timer - delta, 0.0)
		queue_redraw()
		if _burst_telegraph_timer <= TICK_TIMER_EPSILON:
			_fire_energy_burst(target_player, combat_manager_override)
		return

	var phase_two := is_phase_two()
	var player_world_pos := _read_entity_local_position(target_player)
	if (
		phase_two
		and chebyshev_distance >= 3
		and _charge_cooldown <= TICK_TIMER_EPSILON
		and _can_trigger_room_charge_toward(player_world_pos)
	):
		var aim_vec := (player_world_pos - _read_entity_local_position(self)).normalized()
		if start_room_charge(Vector2i.ZERO, aim_vec):
			return

	if chebyshev_distance <= BOSS_SLAM_TRIGGER_RANGE and _slam_cooldown <= TICK_TIMER_EPSILON:
		if start_ground_slam(player_cell):
			return

	if phase_two and _burst_cooldown <= TICK_TIMER_EPSILON and chebyshev_distance >= 3:
		if start_energy_burst():
			return

	if phase_two and manhattan_distance == ATTACK_RANGE:
		_update_facing(player_cell)
		if _attack_cooldown <= TICK_TIMER_EPSILON:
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
		and _can_trigger_room_charge_toward(player_world_pos)
	):
		var fallback_aim_vec := (player_world_pos - _read_entity_local_position(self)).normalized()
		if start_room_charge(Vector2i.ZERO, fallback_aim_vec):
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
	if not is_alive() or grid == null or _is_telegraphing_burst:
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
	_charge_vector = Vector2.ZERO
	_charge_traveled_px = 0.0
	_charge_hit_player = false
	_recovery_ticks_remaining = 0
	_stun_ticks_remaining = 0
	_update_facing(target_cell)
	queue_redraw()
	ground_slam_telegraph_started.emit(target_cell)
	return true


func start_energy_burst() -> bool:
	if not is_alive() or not is_phase_two() or grid == null:
		return false
	if is_recovering() or is_stunned() or _burst_cooldown > TICK_TIMER_EPSILON \
			or _is_telegraphing_slam or _is_telegraphing_charge or _is_telegraphing_ranged \
			or _is_telegraphing_melee or _is_telegraphing_burst or _is_charging:
		return false
	if _state == State.IDLE:
		_state = State.AGGRO
		aggro_entered.emit(self)
	_is_telegraphing_burst = true
	_burst_telegraph_timer = BOSS_BURST_TELEGRAPH_DURATION
	queue_redraw()
	var gap_direction: Vector2i = BURST_DIRECTIONS[_burst_gap_start()]
	burst_telegraph_started.emit(gap_direction)
	return true


func _burst_gap_start() -> int:
	return posmod(_encounter_seed + _burst_rotation_index * 3, BURST_DIRECTIONS.size())


func get_burst_danger_directions() -> Array[Vector2i]:
	var gap_start := _burst_gap_start()
	var directions: Array[Vector2i] = []
	for i in BURST_DIRECTIONS.size():
		if i == gap_start or i == (gap_start + 1) % BURST_DIRECTIONS.size():
			continue
		directions.append(BURST_DIRECTIONS[i])
	return directions


func _fire_energy_burst(target_player: Node, combat_manager_override: Node) -> void:
	_is_telegraphing_burst = false
	_burst_telegraph_timer = 0.0
	_burst_cooldown = BOSS_BURST_COOLDOWN * _cooldown_scale()
	var danger_directions := get_burst_danger_directions()
	_burst_rotation_index += 1
	var spawned: Array = []
	var active_combat: Node = (
		combat_manager_override if combat_manager_override != null else _combat_manager
	)
	var target_provider := func(check_cell: Vector2i) -> Node:
		if target_player == null or not is_instance_valid(target_player):
			return null
		if target_player.has_method("is_alive") and not bool(target_player.is_alive()):
			return null
		return target_player if _read_entity_cell(target_player) == check_cell else null
	var passable_checker := func(check_cell: Vector2i) -> bool:
		return grid != null and grid.is_walkable(check_cell)
	var parent_node := get_parent()
	for direction in danger_directions:
		var projectile := ProjectileScript.new()
		projectile.is_enemy_projectile = true
		projectile.vfx_style = &"boss"
		projectile.set_fixed_tick_managed(_fixed_tick_managed)
		var setup_result: Dictionary = projectile.setup(
			self,
			direction,
			grid,
			active_combat,
			get_burst_damage(),
			BOSS_BURST_PROJECTILE_RANGE,
			target_provider,
			passable_checker
		)
		if not setup_result.get("ok", false):
			projectile.free()
			continue
		if parent_node != null:
			parent_node.add_child(projectile)
		spawned.append(projectile)
	_start_recovery()
	burst_attack_fired.emit(spawned)
	queue_redraw()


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
			1.6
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


static func _world_to_cell(world_pos: Vector2) -> Vector2i:
	return Vector2i(
		int(floor(world_pos.x / float(DungeonGrid.CELL_SIZE))),
		int(floor(world_pos.y / float(DungeonGrid.CELL_SIZE)))
	)


func _read_entity_local_position(entity: Node) -> Vector2:
	if entity == null or not is_instance_valid(entity):
		return Vector2.ZERO
	if grid == null:
		return (entity as Node2D).position if entity is Node2D else Vector2.ZERO
	var fallback_cell: Vector2i = cell if entity == self else _read_entity_cell(entity)
	var cell_pos: Vector2 = grid.cell_center(fallback_cell)
	if entity is Node2D:
		var node2d := entity as Node2D
		var local_pos := node2d.position
		if is_inside_tree() and node2d.is_inside_tree():
			var parent_node := get_parent()
			if parent_node is Node2D:
				local_pos = (parent_node as Node2D).to_local(node2d.global_position)
		if local_pos.distance_to(cell_pos) <= float(DungeonGrid.CELL_SIZE) * 0.5:
			return local_pos
	return cell_pos


static func _quantize_charge_direction(vec: Vector2) -> Vector2i:
	if vec.length_squared() <= 0.0001:
		return Vector2i.ZERO
	if absf(vec.x) >= absf(vec.y):
		return Vector2i(1 if vec.x >= 0.0 else -1, 0)
	return Vector2i(0, 1 if vec.y >= 0.0 else -1)


func _is_room_interior_floor(check_cell: Vector2i) -> bool:
	if grid == null or not grid.in_bounds(check_cell) or not grid.is_floor(check_cell):
		return false
	if _room_bounds.size != Vector2i.ZERO and not _room_bounds.has_point(check_cell):
		return false
	return true


func _can_trigger_room_charge_toward(player_world_pos: Vector2) -> bool:
	if grid == null:
		return false
	var boss_pos := _read_entity_local_position(self)
	var delta_pos := player_world_pos - boss_pos
	var player_dist := delta_pos.length()
	if player_dist <= 0.0001:
		return false
	var dir_vec := delta_pos / player_dist
	# Internal pillars/crates along the ray must NOT block Room Charge from
	# triggering (baiting behind a pillar is intended). Permanent room walls
	# or out-of-bounds cells between Boss and player still block it.
	var prev_cell := _world_to_cell(boss_pos)
	var traveled := 0.0
	while traveled < player_dist - 0.0001:
		traveled = minf(traveled + BOSS_CHARGE_SUBSTEP_PX, player_dist)
		var sample_cell := _world_to_cell(boss_pos + dir_vec * traveled)
		if sample_cell != prev_cell:
			if sample_cell.x != prev_cell.x and sample_cell.y != prev_cell.y:
				for corner in [
					Vector2i(sample_cell.x, prev_cell.y),
					Vector2i(prev_cell.x, sample_cell.y),
				]:
					if not _is_room_interior_floor(corner):
						return false
			if not _is_room_interior_floor(sample_cell):
				return false
			prev_cell = sample_cell
	var trace := _trace_charge_ray(boss_pos, dir_vec, _occupancy_checker)
	return not (trace["path"] as Array).is_empty()


func _is_charge_cell_passable(check_cell: Vector2i) -> bool:
	if grid == null or not grid.is_walkable(check_cell):
		return false
	if _room_bounds.size != Vector2i.ZERO and not _room_bounds.has_point(check_cell):
		return false
	return true


func _sweep_charge_segment(
	start_pos: Vector2,
	dir_vec: Vector2,
	max_distance_px: float,
	occ_checker: Callable,
	initial_open_cell: Vector2i,
	target_player: Node = null,
	player_cell: Vector2i = Vector2i(-999, -999),
	player_pos: Vector2 = Vector2.ZERO,
	allow_player_hit: bool = false
) -> Dictionary:
	var visited_cells: Array[Vector2i] = []
	var visited_map := {}
	var prev_sample_cell := _world_to_cell(start_pos)
	var last_open_cell := initial_open_cell
	var last_open_pos := start_pos
	var blocker_cell := Vector2i(-1, -1)
	var blocker_pos := start_pos + dir_vec * max_distance_px
	var blocked := false
	var blocked_by_occupant := false
	var hit_player := false
	if allow_player_hit and target_player != null:
		if prev_sample_cell == player_cell or start_pos.distance_to(player_pos) <= BOSS_CHARGE_HIT_RADIUS_PX:
			hit_player = true
	var end_pos := start_pos
	var traveled := 0.0

	while traveled < max_distance_px - 0.0001:
		traveled = minf(traveled + BOSS_CHARGE_SUBSTEP_PX, max_distance_px)
		var sample_pos := start_pos + dir_vec * traveled
		var sample_cell := _world_to_cell(sample_pos)

		if sample_cell != prev_sample_cell:
			var corner_blocker := Vector2i(-1, -1)
			var corner_occ := false
			if sample_cell.x != prev_sample_cell.x and sample_cell.y != prev_sample_cell.y:
				for corner in [
					Vector2i(sample_cell.x, prev_sample_cell.y),
					Vector2i(prev_sample_cell.x, sample_cell.y),
				]:
					var occ_c := _is_cell_occupied(corner, occ_checker)
					if not _is_charge_cell_passable(corner) or occ_c:
						corner_blocker = corner
						corner_occ = occ_c
						break
			if corner_blocker != Vector2i(-1, -1):
				blocked = true
				blocker_cell = corner_blocker
				blocker_pos = sample_pos
				blocked_by_occupant = corner_occ
				break

			var occ_hit := _is_cell_occupied(sample_cell, occ_checker)
			if not _is_charge_cell_passable(sample_cell) or occ_hit:
				blocked = true
				blocker_cell = sample_cell
				blocker_pos = sample_pos
				blocked_by_occupant = occ_hit
				break

			if sample_cell != initial_open_cell and not visited_map.has(sample_cell):
				visited_map[sample_cell] = true
				visited_cells.append(sample_cell)
			prev_sample_cell = sample_cell
			last_open_cell = sample_cell

		if allow_player_hit and not hit_player and target_player != null:
			if sample_cell == player_cell or sample_pos.distance_to(player_pos) <= BOSS_CHARGE_HIT_RADIUS_PX:
				hit_player = true

		end_pos = sample_pos
		last_open_pos = sample_pos

	return {
		"visited_cells": visited_cells,
		"last_open_cell": last_open_cell,
		"last_open_pos": last_open_pos,
		"end_pos": end_pos,
		"blocked": blocked,
		"blocker_cell": blocker_cell,
		"blocker_pos": blocker_pos,
		"blocked_by_occupant": blocked_by_occupant,
		"hit_player": hit_player,
	}


func _trace_charge_ray(start_pos: Vector2, dir_vec: Vector2, occ_checker: Callable) -> Dictionary:
	var max_dist_px: float = float(BOSS_CHARGE_MAX_CELLS * DungeonGrid.CELL_SIZE)
	var sweep := _sweep_charge_segment(
		start_pos,
		dir_vec,
		max_dist_px,
		occ_checker,
		_world_to_cell(start_pos)
	)
	return {
		"path": sweep["visited_cells"],
		"stop_cell": sweep["last_open_cell"],
		"stop_pos": sweep["last_open_pos"],
		"blocker_cell": sweep["blocker_cell"],
		"blocker_pos": sweep["blocker_pos"],
		"blocked": sweep["blocked"],
		"blocked_by_occupant": sweep["blocked_by_occupant"],
	}


## Starts an across-room charge telegraph along a locked vector (or cardinal override).
func start_room_charge(
	direction: Vector2i = Vector2i.ZERO,
	aim_vector: Vector2 = Vector2.ZERO
) -> bool:
	if not is_alive() or grid == null or _is_telegraphing_burst:
		return false
	var start_pos := _read_entity_local_position(self)
	var vec := Vector2.ZERO
	if aim_vector.length_squared() > 0.0001:
		vec = aim_vector.normalized()
	elif direction != Vector2i.ZERO:
		vec = Vector2(direction).normalized()
	elif _player != null and is_instance_valid(_player):
		var delta_pos := _read_entity_local_position(_player) - start_pos
		if delta_pos.length_squared() > 0.0001:
			vec = delta_pos.normalized()
	if vec.length_squared() <= 0.0001:
		var fallback := Vector2(facing_direction)
		if fallback.length_squared() <= 0.0001:
			return false
		vec = fallback.normalized()

	var trace := _trace_charge_ray(start_pos, vec, _occupancy_checker)
	var path: Array[Vector2i] = trace["path"]
	if path.is_empty():
		return false
	var cardinal_dir: Vector2i = (
		direction if absi(direction.x) + absi(direction.y) == 1 and aim_vector.length_squared() <= 0.0001
		else _quantize_charge_direction(vec)
	)
	if _state == State.IDLE:
		_state = State.AGGRO
		aggro_entered.emit(self)
	_charge_vector = vec
	_charge_direction = cardinal_dir
	_charge_world_pos = start_pos
	_charge_last_open_cell = cell
	_charge_traveled_px = 0.0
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
	_set_facing(cardinal_dir)
	queue_redraw()
	charge_telegraph_started.emit(cardinal_dir, path)
	return true


## Returns all walkable cells along the Boss's current locked charge vector up to the first blocker.
func get_charge_telegraph_path() -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if grid == null or _charge_vector.length_squared() <= 0.0001:
		return path
	var trace := _trace_charge_ray(_read_entity_local_position(self), _charge_vector, _occupancy_checker)
	return trace["path"]


func _step_room_charge(
	step_delta: float,
	target_player: Node,
	combat_manager_override: Node,
	occupancy_override: Callable
) -> void:
	var occ_checker: Callable = (
		occupancy_override if occupancy_override.is_valid() else _occupancy_checker
	)
	if grid == null or _charge_vector.length_squared() <= 0.0001:
		_finish_room_charge(target_player, occ_checker)
		return

	var max_range_px: float = float(BOSS_CHARGE_MAX_CELLS * DungeonGrid.CELL_SIZE)
	var remaining_px: float = maxf(max_range_px - _charge_traveled_px, 0.0)
	if remaining_px <= 0.0001:
		_finish_room_charge(target_player, occ_checker)
		return

	var step_distance: float = minf(BOSS_CHARGE_SPEED_PX_PER_SEC * step_delta, remaining_px)
	var has_player := target_player != null and is_instance_valid(target_player)
	var player_cell := _read_entity_cell(target_player) if has_player else Vector2i(-999, -999)
	var player_pos := _read_entity_local_position(target_player) if has_player else Vector2.ZERO
	var sweep := _sweep_charge_segment(
		_charge_world_pos,
		_charge_vector,
		step_distance,
		occ_checker,
		_charge_last_open_cell,
		target_player,
		player_cell,
		player_pos,
		has_player and not _charge_hit_player
	)

	var visited_cells: Array[Vector2i] = sweep["visited_cells"]
	for step_cell in visited_cells:
		if step_cell != cell:
			var old_step_cell := cell
			cell = step_cell
			moved.emit(old_step_cell, cell)

	if sweep["hit_player"] and not _charge_hit_player:
		_try_deal_charge_contact_damage(target_player, combat_manager_override)

	_charge_last_open_cell = sweep["last_open_cell"]

	if sweep["blocked"]:
		var snap_cell: Vector2i = sweep["last_open_cell"]
		if snap_cell != cell:
			var old_snap_cell := cell
			cell = snap_cell
			moved.emit(old_snap_cell, cell)
		var blocker_cell: Vector2i = sweep["blocker_cell"]
		var obstacle_cell := Vector2i(-1, -1)
		if not sweep["blocked_by_occupant"] and _is_internal_charge_obstacle(blocker_cell):
			obstacle_cell = blocker_cell
		_finish_room_charge(target_player, occ_checker, obstacle_cell)
		return

	_charge_world_pos = sweep["end_pos"]
	_charge_traveled_px += step_distance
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
		_charge_vector,
		1.8
	)
	position = _charge_world_pos
	_start_visual_move(from_visual_world, position, maxf(step_delta, 1.0 / 60.0))
	queue_redraw()
	if _charge_traveled_px >= max_range_px - 0.0001:
		_finish_room_charge(target_player, occ_checker)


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
	if grid != null and _charge_vector.length_squared() > 0.0001:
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
		var settled_cell := cell
		if overlapping_at_stop:
			var back_vec := -_charge_vector
			var start_back_pos := grid.cell_center(cell)
			var back_dist := float(DungeonGrid.CELL_SIZE) * 0.25
			var max_back_dist := float(BOSS_CHARGE_MAX_CELLS * DungeonGrid.CELL_SIZE)
			var seen_back := {cell: true}
			var traveled := back_dist
			while traveled <= max_back_dist:
				var candidate := _world_to_cell(start_back_pos + back_vec * traveled)
				traveled += back_dist
				if seen_back.has(candidate):
					continue
				seen_back[candidate] = true
				if not _is_charge_cell_passable(candidate):
					break
				if (not has_player or candidate != player_cell) and not _is_cell_occupied(candidate, occ_checker):
					settled_cell = candidate
					break
		var prev_cell := cell
		cell = settled_cell
		position = grid.cell_center(cell)
		_visual_world_position = position
		_visual_move_active = false
		_visual_move_elapsed = 0.0
		_visual_move_duration = 0.0
		_visual_bob_time = 0.0
		_update_visual_sprite()
		if cell != prev_cell:
			moved.emit(prev_cell, cell)
		CombatVfxScript.spawn(
			get_parent(),
			&"charge_impact",
			_grid_cell_world_position(cell),
			_charge_vector,
			1.4
		)
	_is_charging = false
	_charge_direction = Vector2i.ZERO
	_charge_vector = Vector2.ZERO
	_charge_traveled_px = 0.0
	_charge_cooldown = get_effective_charge_cooldown()
	_move_cooldown = get_effective_move_interval()
	if obstacle_cell != Vector2i(-1, -1) and is_alive():
		_stun_ticks_remaining = BOSS_CHARGE_STUN_TICKS
		_recovery_ticks_remaining = 0
		charge_stunned.emit(cell, obstacle_cell, BOSS_CHARGE_STUN_TICKS)
		# Main._on_boss_charge_stunned owns grid & visual collapse when connected;
		# fall back to clearing the solid cell for standalone Boss usage.
		if grid != null and grid.is_cell_solid(obstacle_cell):
			grid.set_cell_solid(obstacle_cell, false)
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
	if grid == null or _charge_vector.length_squared() <= 0.0001:
		return
	var start_world := _read_entity_local_position(self)
	var trace := _trace_charge_ray(start_world, _charge_vector, _occupancy_checker)
	var path: Array[Vector2i] = trace["path"]
	if path.is_empty():
		return
	var progress: float = 1.0 - clampf(_charge_telegraph_timer / BOSS_CHARGE_TELEGRAPH_DURATION, 0.0, 1.0)
	var alpha: float = lerpf(0.35, 0.95, progress)
	var cell_size := float(DungeonGrid.CELL_SIZE)
	var direction := _charge_vector
	var perpendicular := Vector2(-direction.y, direction.x)
	var lane_color := Color(1.0, 0.52, 0.28, alpha * 0.7)
	var start := direction * (cell_size * 0.4)
	var ray_end_local: Vector2 = (trace["blocker_pos"] if trace["blocked"] else trace["stop_pos"]) - start_world
	var ray_length: float = direction.dot(ray_end_local)
	var step_px: float = cell_size * 0.75
	var travel := step_px
	while travel < ray_length:
		var marker_center := direction * travel
		var wave := sin(travel * 0.11 - _charge_telegraph_timer * 22.0)
		var wave_center := marker_center + perpendicular * wave * 3.0
		draw_circle(wave_center, 2.5 + progress * 1.5, lane_color)
		draw_line(wave_center - perpendicular * 5.0, wave_center + perpendicular * 5.0, Color(lane_color, 0.75), 1.3)
		travel += step_px
	var line_color := Color(1.0, 0.76, 0.4, alpha)
	draw_line(start, ray_end_local, Color(line_color, 0.45), 1.4)
	var blocker_cell: Vector2i = trace["blocker_cell"]
	if not trace["blocked_by_occupant"] and _is_internal_charge_obstacle(blocker_cell):
		var blocker_offset := grid.cell_center(blocker_cell) - start_world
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


func _draw_burst_telegraph() -> void:
	var progress := 1.0 - clampf(_burst_telegraph_timer / BOSS_BURST_TELEGRAPH_DURATION, 0.0, 1.0)
	var distance := BOSS_BURST_PROJECTILE_RANGE * float(DungeonGrid.CELL_SIZE)
	var origin := Vector2.ZERO
	for direction in get_burst_danger_directions():
		var ray := Vector2(direction).normalized()
		draw_line(
			origin + ray * 7.0,
			origin + ray * distance,
			Color(1.0, 0.3, 0.18, lerpf(0.28, 0.88, progress)),
			lerpf(1.2, 2.6, progress),
			true
		)
	var gap_start := _burst_gap_start()
	for gap_offset in 2:
		var gap_direction: Vector2 = Vector2(BURST_DIRECTIONS[(gap_start + gap_offset) % BURST_DIRECTIONS.size()]).normalized()
		draw_line(
			origin + gap_direction * 7.0,
			origin + gap_direction * distance,
			Color(0.45, 0.95, 0.72, lerpf(0.5, 0.95, progress)),
			2.0,
			true
		)
	var ring_radius := float(DungeonGrid.CELL_SIZE) * (0.65 + progress * 0.35)
	draw_arc(origin, ring_radius, 0.0, TAU, 32, Color(1.0, 0.74, 0.38, 0.9), 2.0, true)


func _draw() -> void:
	if not _initialized or _is_dead:
		return
	var shadow_center := _visual_world_position - position + Vector2(
		0.0,
		DungeonGrid.CELL_SIZE * 0.34 + _get_visual_bob_offset()
	)
	CombatVfxScript.draw_shadow(self, shadow_center, DungeonGrid.CELL_SIZE * 1.9, 16.0)
	if _is_telegraphing_slam:
		_draw_ground_slam_telegraph()
	if _slam_impact_flash_timer > 0.0:
		_draw_slam_impact_flash()
	if _is_telegraphing_charge:
		_draw_charge_telegraph()
	if _is_telegraphing_melee:
		_draw_melee_telegraph()
	if _is_telegraphing_burst:
		_draw_burst_telegraph()
	var side := DungeonGrid.CELL_SIZE * BOSS_VISUAL_SIZE_CELLS
	var visual_offset := Vector2.ZERO
	if _visual_sprite != null:
		visual_offset = _get_visual_health_bar_offset()
	if is_phase_two():
		var aura_radius := side * (0.62 + 0.04 * sin(_anim_time * 7.0))
		draw_arc(visual_offset + Vector2(0.0, side * 0.05), aura_radius, 0.0, TAU, 36,
			BOSS_PHASE2_AURA_COLOR, 2.2, true)
		draw_arc(visual_offset + Vector2(0.0, side * 0.05), aura_radius * 0.82, 0.3, TAU - 0.3,
			36, Color(1.0, 0.72, 0.36, 0.42), 1.0, true)
	if _is_telegraphing_ranged:
		var charge_progress := 1.0 - clampf(_ranged_telegraph_timer / BOSS_RANGED_TELEGRAPH_DURATION, 0.0, 1.0)
		for i in 5:
			var angle := TAU * float(i) / 5.0 + _anim_time * 2.0
			var orbit := Vector2.from_angle(angle) * (side * 0.48 - charge_progress * side * 0.24)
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
	_draw_boss_hit_sparks()
