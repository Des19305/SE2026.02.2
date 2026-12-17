class_name Boss
extends Enemy
## Boss actor for the Boss Room encounter (Issue #35, #49).

signal phase_changed(phase: int)
signal ranged_telegraph_started(target_cell: Vector2i)
signal ranged_attack_fired(projectiles: Array)

const BOSS_MAX_HP: int = 100
const BOSS_ATTACK_DAMAGE: int = 15
const BOSS_DETECTION_RANGE: int = 16
const BOSS_RANGED_MIN_RANGE: int = 2
const BOSS_RANGED_MAX_RANGE: int = 7
const BOSS_RANGED_COOLDOWN: float = 2.4
const BOSS_RANGED_TELEGRAPH_DURATION: float = 0.35
const BOSS_RANGED_DAMAGE: int = 12
const BOSS_RANGED_PROJECTILE_RANGE: float = 8.0
const BOSS_PHASE2_COOLDOWN_SCALE: float = 0.72

const BOSS_BODY_COLOR := Color("#ebcb8b")
const BOSS_AGGRO_COLOR := Color("#bf616a")
const BOSS_PHASE2_COLOR := Color("#e04f5f")
const BOSS_PHASE2_AURA_COLOR := Color(1.0, 0.35, 0.2, 0.75)
const BOSS_TELEGRAPH_COLOR := Color("#f0c674")
const BOSS_BORDER_COLOR := Color("#eceff4")

var _phase_two: bool = false
var _ranged_cooldown: float = 0.0
var _ranged_telegraph_timer: float = 0.0
var _ranged_telegraph_target_cell: Vector2i = Vector2i(-1, -1)
var _is_telegraphing_ranged: bool = false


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
		_ranged_cooldown = 0.0
		_ranged_telegraph_timer = 0.0
		_ranged_telegraph_target_cell = Vector2i(-1, -1)
		_is_telegraphing_ranged = false
		if _current_hp > 0 and _current_hp * 2 < _max_hp:
			_phase_two = true
	return result


func get_detection_range() -> int:
	return BOSS_DETECTION_RANGE


func _get_archetype_frames() -> Array[Rect2]:
	return Atlas.BIG_DEMON_RUN_FRAMES if _move_cooldown > 0.0 else Atlas.BIG_DEMON_IDLE_FRAMES


func _get_boss_tint() -> Color:
	if _is_telegraphing_ranged:
		var pulse_on := int(floor(_ranged_telegraph_timer * 18.0)) % 2 == 0
		return Color(1.4, 1.1, 0.65, 1.0) if pulse_on else (Color(1.35, 0.55, 0.55, 1.0) if is_phase_two() else Color.WHITE)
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


func _cooldown_scale() -> float:
	return BOSS_PHASE2_COOLDOWN_SCALE if is_phase_two() else 1.0


func get_effective_move_interval() -> float:
	return _move_interval * _cooldown_scale()


func get_effective_attack_interval() -> float:
	return _attack_interval * _cooldown_scale()


func get_effective_ranged_cooldown() -> float:
	return BOSS_RANGED_COOLDOWN * _cooldown_scale()


func take_damage(amount: int, source: Node = null) -> Dictionary:
	var was_phase_two := _phase_two
	var result: Dictionary = super.take_damage(amount, source)
	if result.get("ok", false) and is_alive():
		if not was_phase_two and _current_hp * 2 < _max_hp:
			_phase_two = true
			phase_changed.emit(2)
			queue_redraw()
	return result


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

	_move_cooldown = maxf(_move_cooldown - delta, 0.0)
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	_ranged_cooldown = maxf(_ranged_cooldown - delta, 0.0)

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

	if _is_telegraphing_ranged:
		_ranged_telegraph_timer = maxf(_ranged_telegraph_timer - delta, 0.0)
		queue_redraw()
		if _ranged_telegraph_timer <= 0.0:
			_is_telegraphing_ranged = false
			_fire_ranged_spread(target_player, _ranged_telegraph_target_cell, combat_manager_override)
			_ranged_cooldown = get_effective_ranged_cooldown()
			queue_redraw()
		return

	if manhattan_distance == ATTACK_RANGE:
		_update_facing(player_cell)
		if player_cell == cell + facing_direction and _attack_cooldown <= 0.0:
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
					_attack_cooldown = get_effective_attack_interval()
					attacked.emit(target_player, int(res.get("damage", get_attack_damage())))
		return

	if (
		chebyshev_distance >= BOSS_RANGED_MIN_RANGE
		and chebyshev_distance <= BOSS_RANGED_MAX_RANGE
		and _ranged_cooldown <= 0.0
		and _has_line_of_sight(player_cell)
	):
		_is_telegraphing_ranged = true
		_ranged_telegraph_timer = BOSS_RANGED_TELEGRAPH_DURATION
		_ranged_telegraph_target_cell = player_cell
		facing_direction = _closest_eight_direction(player_cell)
		queue_redraw()
		ranged_telegraph_started.emit(player_cell)
		return

	if manhattan_distance > ATTACK_RANGE and _move_cooldown <= 0.0:
		var occ_checker: Callable = (
			occupancy_override if occupancy_override.is_valid() else _occupancy_checker
		)
		if _try_step_toward(player_cell, occ_checker):
			_move_cooldown = get_effective_move_interval()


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
		proj.set_fixed_tick_managed(_fixed_tick_managed)
		var setup_res: Dictionary = proj.setup(
			self,
			dir,
			grid,
			active_combat,
			BOSS_RANGED_DAMAGE,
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


func _draw() -> void:
	if not _initialized or _is_dead:
		return
	var side := DungeonGrid.CELL_SIZE * 0.85
	var hp_y := -side * 0.65
	var visual_offset := Vector2.ZERO
	if _visual_sprite != null:
		visual_offset = _get_visual_health_bar_offset()
	if is_phase_two():
		var aura_side := side * 1.18
		var aura_rect := Rect2(Vector2.ONE * (-aura_side * 0.5) + visual_offset, Vector2.ONE * aura_side)
		draw_rect(aura_rect, BOSS_PHASE2_AURA_COLOR, false, 3.0)

	if _sprite_sheet != null:
		var frames := _get_archetype_frames()
		var region: Rect2 = frames[_anim_frame % frames.size()]
		var draw_size := region.size * (side / maxf(region.size.x, region.size.y))
		if _visual_sprite == null:
			hp_y = _draw_atlas_sprite(region, draw_size, _get_boss_tint()) - 3.0
		else:
			hp_y = float(DungeonGrid.CELL_SIZE) * 0.45 - draw_size.y - 3.0
	else:
		var rect := Rect2(Vector2.ONE * (-side * 0.5), Vector2.ONE * side)
		var fill_color := BOSS_BODY_COLOR
		if _is_telegraphing_ranged:
			var pulse_on := int(floor(_ranged_telegraph_timer * 18.0)) % 2 == 0
			fill_color = BOSS_TELEGRAPH_COLOR if pulse_on else (BOSS_PHASE2_COLOR if is_phase_two() else BOSS_AGGRO_COLOR)
		elif is_phase_two():
			fill_color = BOSS_PHASE2_COLOR
		elif _state == State.AGGRO:
			fill_color = BOSS_AGGRO_COLOR
		draw_rect(rect, fill_color)
		draw_rect(rect, BOSS_BORDER_COLOR, false, 2.0)

	var font := ThemeDB.fallback_font
	if font != null:
		draw_string(
			font,
			Vector2(
				-side * 0.5 + visual_offset.x,
				hp_y + visual_offset.y
			),
			"%d" % _current_hp,
			HORIZONTAL_ALIGNMENT_CENTER,
			side,
			12,
			TEXT_COLOR
		)
