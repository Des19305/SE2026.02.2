class_name Player
extends Node2D
## Grid-based player movement with wall collision.
## Add the player as a child of the DungeonRenderer so both share the same local space.

signal moved(cell: Vector2i)
signal cell_changed(old_cell: Vector2i, new_cell: Vector2i)
signal health_changed(current_hp: int, max_hp: int)
signal damaged(amount: int, source: Node)
signal max_hp_changed(max_hp: int)
signal combat_state_changed(is_in_combat: bool)
signal died(source: Node)
signal attack_triggered(direction: Vector2i)
signal projectile_fired(projectile: Node, direction: Vector2i)

const MOVE_INTERVAL: float = 0.12  # seconds between steps while a key is held
const ATTACK_INTERVAL: float = 0.35  # seconds between attacks
const ATTACK_FLASH_DURATION: float = 0.15  # seconds to highlight attacked cell
const BASE_ATTACK_DAMAGE: int = 10
const ATTACK_RANGE: int = 1
const PROJECTILE_RANGE: float = 8.0
const BODY_COLOR := Color("#ebcb8b")
const ATTACK_FLASH_COLOR := Color(1.0, 0.35, 0.25, 0.55)
const FACING_INDICATOR_DISTANCE: float = 18.0
const FACING_INDICATOR_LENGTH: float = 6.0
const FACING_INDICATOR_HALF_WIDTH: float = 4.5
const FACING_INDICATOR_COLOR := Color(1.0, 1.0, 1.0, 0.92)
const FACING_INDICATOR_LOCKED_COLOR := Color(1.0, 0.85, 0.35, 0.96)
const FACING_INDICATOR_OUTLINE_COLOR := Color(0.08, 0.09, 0.12, 0.95)
const LOCK_RETICLE_COLOR := Color(1.0, 0.85, 0.25, 0.95)
const CROSSHAIR_COLOR := Color(0.53, 0.88, 0.96, 0.95)
const CROSSHAIR_OUTLINE_COLOR := Color(0.08, 0.09, 0.12, 0.92)
const CROSSHAIR_Z_INDEX: int = 50
const AIM_VECTOR_QUANTIZE_SCALE: float = 1000000.0
const INVULNERABILITY_BLINK_ALPHA: float = 0.25
const DEFAULT_INVULNERABILITY_DURATION: float = 0.5
const _INITIAL_MAX_HP := 100
const ProjectileScript := preload("res://scenes/combat/projectile.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const IDLE_ANIM_FPS: float = 6.0
const RUN_ANIM_FPS: float = 10.0
const VISUAL_BOB_AMPLITUDE: float = 1.5
const VISUAL_BOB_FREQUENCY: float = 10.0

var grid: DungeonGrid = null
var cell: Vector2i = Vector2i.ZERO
var facing_direction: Vector2i = Vector2i.DOWN
var player_class: String = "ranger"
var auto_target_enabled: bool = false
var invulnerability_duration: float = DEFAULT_INVULNERABILITY_DURATION
var _sprite_sheet: Texture2D = null
var _sprite_region: Rect2 = Rect2()
var _anim_state: String = "idle"
var _anim_time: float = 0.0
var _anim_frame_index: int = 0
var _move_anim_timer: float = 0.0
var _sprite_flip_h: bool = false
var _cooldown: float = 0.0
var _attack_cooldown: float = 0.0
var _attack_flash_timer: float = 0.0
var _attack_flash_dir: Vector2i = Vector2i.ZERO
var _invulnerability_timer: float = 0.0
var _current_hp: int = _INITIAL_MAX_HP
var _max_hp: int = _INITIAL_MAX_HP
var _max_hp_effects: Dictionary = {}
## Run-long boons picked in Treasure Rooms. Cleared by reset_hp() on a new run.
var _attack_damage_bonus: int = 0
var _attack_interval_multiplier: float = 1.0
var _in_combat: bool = false
var _is_dead: bool = false
var _combat_manager: Node = null
var _attack_target_provider: Callable = Callable()
var _target_list_provider: Callable = Callable()
var _target_visibility_checker: Callable = Callable()
var _locked_target: Node = null
var _last_locked_target_cell: Vector2i = Vector2i(-1, -1)
var _aim_direction: Vector2i = Vector2i.DOWN
var _aim_vector: Vector2 = Vector2.DOWN
var _last_tick_aim_vector: Vector2 = Vector2.DOWN
var _live_mouse_aim_enabled: bool = false
var _mouse_aim_override_active: bool = false
var _mouse_aim_world_pos: Vector2 = Vector2.ZERO
var _explicit_aim_vector_active: bool = false
var _explicit_aim_vector: Vector2 = Vector2.ZERO
var _replay_aim_locked: bool = false
var _crosshair_node: Node2D = null
var _last_crosshair_local_pos: Vector2 = Vector2.ZERO
var _last_crosshair_visible: bool = false
var _movement_slow_sources: Dictionary = {}
var _locked_doors: Dictionary = {}
var _is_cell_blocked: Callable = Callable()
var _projectile_boundary_checker: Callable = Callable()
var _fixed_tick_managed: bool = false
var _visual_sprite: Sprite2D = null
var _visual_world_position: Vector2 = Vector2.ZERO
var _visual_move_from: Vector2 = Vector2.ZERO
var _visual_move_to: Vector2 = Vector2.ZERO
var _visual_move_elapsed: float = 0.0
var _visual_move_duration: float = 0.0
var _visual_move_active: bool = false
var _visual_bob_time: float = 0.0
var _redraw_request_count: int = 0


func get_current_hp() -> int:
	return _current_hp


func get_max_hp() -> int:
	return _max_hp


func start_combat() -> void:
	if _in_combat:
		return
	_in_combat = true
	combat_state_changed.emit(true)


func end_combat() -> void:
	if not _in_combat:
		return
	_in_combat = false
	combat_state_changed.emit(false)


func is_in_combat() -> bool:
	return _in_combat


func is_alive() -> bool:
	return not _is_dead and _current_hp > 0


func set_movement_speed_multiplier(source_id: String, value: float) -> Dictionary:
	if source_id.is_empty():
		return {"ok": false, "error": "source_id is empty", "speed_multiplier": get_movement_speed_multiplier()}
	if value <= 0.0 or value > 1.0:
		return {"ok": false, "error": "speed multiplier must be greater than 0 and at most 1", "speed_multiplier": get_movement_speed_multiplier()}
	_movement_slow_sources[source_id] = value
	return {"ok": true, "error": "", "speed_multiplier": get_movement_speed_multiplier()}


func clear_movement_slow(source_id: String) -> Dictionary:
	if source_id.is_empty():
		return {"ok": false, "error": "source_id is empty", "speed_multiplier": get_movement_speed_multiplier()}
	_movement_slow_sources.erase(source_id)
	return {"ok": true, "error": "", "speed_multiplier": get_movement_speed_multiplier()}


func clear_all_movement_slows() -> void:
	_movement_slow_sources.clear()


func get_movement_speed_multiplier() -> float:
	var speed_multiplier: float = 1.0
	for value in _movement_slow_sources.values():
		speed_multiplier = minf(speed_multiplier, float(value))
	return speed_multiplier


func get_attack_damage() -> int:
	return BASE_ATTACK_DAMAGE + _attack_damage_bonus


## Seconds between attacks, after Treasure Room boons.
func get_attack_interval() -> float:
	return ATTACK_INTERVAL * _attack_interval_multiplier


## Adds a run-long boon: "attack_damage" adds [param value] damage,
## "attack_interval" multiplies the time between attacks by [param value]
## (0 < value < 1 means faster attacks, floored at 40% of ATTACK_INTERVAL).
func add_run_boon(stat: String, value: float) -> Dictionary:
	match stat:
		"attack_damage":
			if int(value) <= 0:
				return {"ok": false, "error": "invalid_value"}
			_attack_damage_bonus += int(value)
		"attack_interval":
			if value <= 0.0 or value >= 1.0:
				return {"ok": false, "error": "invalid_value"}
			_attack_interval_multiplier = maxf(_attack_interval_multiplier * value, 0.4)
		_:
			return {"ok": false, "error": "unknown_stat"}
	return {"ok": true, "error": ""}


func get_attack_range() -> int:
	return ATTACK_RANGE


func get_attack_cooldown() -> float:
	return _attack_cooldown


func can_attack() -> bool:
	return is_alive() and _attack_cooldown <= 0.0


func set_facing_direction(direction: Vector2i) -> bool:
	if direction == Vector2i.ZERO or absi(direction.x) > 1 or absi(direction.y) > 1:
		return false
	facing_direction = direction
	if direction.x != 0:
		_sprite_flip_h = direction.x < 0
	_request_redraw()
	return true


func has_sprite_texture() -> bool:
	return _sprite_sheet != null


func is_sprite_flipped_h() -> bool:
	return _sprite_flip_h


func _request_redraw() -> void:
	_redraw_request_count += 1
	queue_redraw()


func get_redraw_request_count() -> int:
	return _redraw_request_count


func get_animation_state() -> String:
	return _anim_state


func get_animation_frame_index() -> int:
	return _anim_frame_index


func _refresh_sprite_texture() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite_sheet = Atlas.get_texture()
	_update_active_sprite_frame()
	_ensure_visual_sprite()
	_update_visual_sprite()


func _ensure_visual_sprite() -> void:
	if _visual_sprite != null and is_instance_valid(_visual_sprite):
		return
	_visual_sprite = Sprite2D.new()
	_visual_sprite.name = "VisualSprite"
	_visual_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_visual_sprite.centered = true
	add_child(_visual_sprite)


func _update_visual_sprite() -> void:
	if _visual_sprite == null or not is_instance_valid(_visual_sprite):
		return
	_visual_sprite.texture = _sprite_sheet
	_visual_sprite.region_enabled = _sprite_region != Rect2()
	_visual_sprite.region_rect = _sprite_region
	_visual_sprite.flip_h = _sprite_flip_h
	var draw_size := _sprite_region.size * 1.45
	var base_position := Vector2(
		0.0,
		float(DungeonGrid.CELL_SIZE) * 0.45 - draw_size.y * 0.5
	)
	var bob_offset := _get_visual_bob_offset()
	_visual_sprite.position = base_position \
		+ (_visual_world_position - position) \
		+ Vector2(0.0, bob_offset)


func _update_active_sprite_frame() -> void:
	var next_state := "idle"
	if _invulnerability_timer > 0.0:
		next_state = "hit"
	elif _move_anim_timer > 0.0:
		next_state = "run"

	if next_state != _anim_state:
		_anim_state = next_state
		_anim_time = 0.0

	var frames: Array[Rect2] = Atlas.PLAYER_IDLE_FRAMES
	var fps: float = IDLE_ANIM_FPS
	if _anim_state == "run":
		frames = Atlas.PLAYER_RUN_FRAMES
		fps = RUN_ANIM_FPS
	elif _anim_state == "hit":
		frames = Atlas.PLAYER_HIT_FRAMES

	_anim_frame_index = int(floor(_anim_time * fps)) % frames.size()
	_sprite_region = frames[_anim_frame_index]


func set_cell_blocked_checker(checker: Callable) -> void:
	_is_cell_blocked = checker


func set_locked_doors(cells: Array) -> void:
	_locked_doors.clear()
	for door_cell in cells:
		if door_cell is Vector2i:
			_locked_doors[door_cell] = true


func is_cell_passable(target_cell: Vector2i) -> bool:
	if grid == null or not grid.is_walkable(target_cell):
		return false
	if _locked_doors.has(target_cell):
		return false
	if _is_cell_blocked.is_valid() and bool(_is_cell_blocked.call(target_cell)):
		return false
	return true


## Line-of-sight passability only blocks on static terrain (walls and locked doors),
## not living entity occupancy, so adjacent enemies do not block diagonal auto-target LOS.
func _is_cell_los_passable(target_cell: Vector2i) -> bool:
	if grid == null or not grid.is_walkable(target_cell):
		return false
	if _locked_doors.has(target_cell):
		return false
	return true


func setup_combat(
	combat_manager: Node,
	target_provider: Callable = Callable()
) -> void:
	_combat_manager = combat_manager
	_attack_target_provider = target_provider


func set_target_provider(provider: Callable) -> void:
	_target_list_provider = provider
	update_aim()
	_request_redraw()


func set_target_visibility_checker(checker: Callable) -> void:
	_target_visibility_checker = checker
	update_aim()
	_request_redraw()


func _is_target_visible_in_fog(target: Node) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not _target_visibility_checker.is_valid():
		return true
	return bool(_target_visibility_checker.call(target))


func set_projectile_boundary_checker(checker: Callable) -> void:
	_projectile_boundary_checker = checker


func set_invulnerability_duration(duration: float) -> void:
	invulnerability_duration = maxf(duration, 0.0)
	if invulnerability_duration == 0.0:
		_invulnerability_timer = 0.0
		modulate.a = 1.0


func is_invulnerable() -> bool:
	return _invulnerability_timer > 0.0


func get_invulnerability_timer() -> float:
	return _invulnerability_timer


func set_auto_target_enabled(enabled: bool) -> void:
	if auto_target_enabled == enabled:
		return
	auto_target_enabled = enabled
	if not auto_target_enabled:
		_locked_target = null
		_last_locked_target_cell = Vector2i(-1, -1)
	update_aim()
	_update_crosshair_visual()
	_request_redraw()


func is_auto_target_enabled() -> bool:
	return auto_target_enabled


func set_live_mouse_aim_enabled(enabled: bool) -> void:
	_live_mouse_aim_enabled = enabled
	update_aim()
	_update_crosshair_visual()
	_request_redraw()


func is_live_mouse_aim_enabled() -> bool:
	return _live_mouse_aim_enabled


func set_mouse_aim_world_position(world_pos: Vector2) -> void:
	_mouse_aim_override_active = true
	_mouse_aim_world_pos = world_pos
	_explicit_aim_vector_active = false
	_explicit_aim_vector = Vector2.ZERO
	update_aim()
	_update_crosshair_visual()
	_request_redraw()


func clear_mouse_aim_override() -> void:
	_mouse_aim_override_active = false
	_mouse_aim_world_pos = Vector2.ZERO
	update_aim()
	_update_crosshair_visual()
	_request_redraw()


func get_mouse_aim_world_position() -> Vector2:
	if _mouse_aim_override_active:
		return _mouse_aim_world_pos
	if _explicit_aim_vector_active and not _explicit_aim_vector.is_zero_approx():
		return position + _explicit_aim_vector.normalized() * (float(DungeonGrid.CELL_SIZE) * 2.5)
	if _live_mouse_aim_enabled and is_inside_tree() and get_viewport() != null:
		return get_global_mouse_position()
	return position + Vector2(facing_direction).normalized() * (float(DungeonGrid.CELL_SIZE) * 2.0)


func set_explicit_aim_vector(aim_input: Variant) -> bool:
	if aim_input is Vector2:
		var vec := aim_input as Vector2
		if vec.is_zero_approx():
			return false
		_explicit_aim_vector_active = true
		_explicit_aim_vector = vec.normalized()
		update_aim()
		_update_crosshair_visual()
		return true
	if aim_input is Vector2i:
		var dir := aim_input as Vector2i
		if dir == Vector2i.ZERO:
			return false
		_explicit_aim_vector_active = true
		_explicit_aim_vector = Vector2(dir).normalized()
		update_aim()
		_update_crosshair_visual()
		return true
	return false


func clear_explicit_aim_vector() -> void:
	if not _explicit_aim_vector_active:
		return
	_explicit_aim_vector_active = false
	_explicit_aim_vector = Vector2.ZERO
	update_aim()
	_update_crosshair_visual()


func get_last_tick_aim_vector() -> Vector2:
	return _last_tick_aim_vector


func set_replay_aim_locked(locked: bool) -> void:
	_replay_aim_locked = locked
	if not locked:
		clear_explicit_aim_vector()


static func quantize_aim_vector(vec: Vector2) -> Vector2:
	if vec.is_zero_approx():
		return Vector2.ZERO
	var norm := vec.normalized()
	var qx := roundf(norm.x * AIM_VECTOR_QUANTIZE_SCALE) / AIM_VECTOR_QUANTIZE_SCALE
	var qy := roundf(norm.y * AIM_VECTOR_QUANTIZE_SCALE) / AIM_VECTOR_QUANTIZE_SCALE
	var q := Vector2(qx, qy)
	if q.is_zero_approx():
		return norm
	return q.normalized()


func _has_active_mouse_aim() -> bool:
	if _mouse_aim_override_active:
		return true
	return _live_mouse_aim_enabled and is_inside_tree() and get_viewport() != null


func has_mouse_crosshair() -> bool:
	return is_alive() and grid != null and not auto_target_enabled


func get_crosshair_world_position() -> Vector2:
	return get_mouse_aim_world_position()


func get_crosshair_node() -> Node2D:
	return _crosshair_node


func get_locked_target() -> Node:
	return _locked_target


func has_lock_on_reticle() -> bool:
	if not auto_target_enabled or not is_alive() or grid == null or _locked_target == null:
		return false
	if not is_instance_valid(_locked_target):
		return false
	if _locked_target.has_method("is_alive") and not bool(_locked_target.is_alive()):
		return false
	if not _is_target_visible_in_fog(_locked_target):
		return false
	var target_cell := _read_node_cell(_locked_target)
	return target_cell != Vector2i(-1, -1)


func get_lock_on_reticle_cell() -> Vector2i:
	if not has_lock_on_reticle():
		return Vector2i(-1, -1)
	return _read_node_cell(_locked_target)


static func ensure_attack_input_action() -> void:
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack", 0.2)
	var events: Array[InputEvent] = InputMap.action_get_events("attack")
	var has_left_click := false
	var has_j_key := false
	var has_space_key := false
	for event in events:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			has_left_click = true
		elif event is InputEventKey:
			var key_event := event as InputEventKey
			if key_event.physical_keycode == KEY_J or key_event.keycode == KEY_J:
				has_j_key = true
			if key_event.physical_keycode == KEY_SPACE or key_event.keycode == KEY_SPACE:
				has_space_key = true
	if not has_left_click:
		var mouse_ev := InputEventMouseButton.new()
		mouse_ev.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", mouse_ev)
	if not has_j_key:
		var j_ev := InputEventKey.new()
		j_ev.physical_keycode = KEY_J
		j_ev.keycode = KEY_J
		InputMap.action_add_event("attack", j_ev)
	if not has_space_key:
		var space_ev := InputEventKey.new()
		space_ev.physical_keycode = KEY_SPACE
		space_ev.keycode = KEY_SPACE
		InputMap.action_add_event("attack", space_ev)


func get_aim_direction() -> Vector2i:
	return update_aim()


static func snap_vector_to_8dir(delta: Vector2) -> Vector2i:
	if delta == Vector2.ZERO:
		return Vector2i.ZERO
	var norm := delta.normalized()
	var best_dir := Vector2i.ZERO
	var best_dot: float = -2.0
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var candidate := Vector2i(dx, dy)
			var dot := norm.dot(Vector2(candidate).normalized())
			if dot > best_dot:
				best_dot = dot
				best_dir = candidate
	return best_dir


func _read_node_cell(node: Node) -> Vector2i:
	if node.has_method("get_cell"):
		var val: Variant = node.get_cell()
		if val is Vector2i:
			return val
	if "cell" in node:
		var prop: Variant = node.get("cell")
		if prop is Vector2i:
			return prop
	return Vector2i(-1, -1)


func _has_line_of_sight(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if grid == null:
		return false
	if from_cell == to_cell:
		return true
	var start_pos := grid.cell_center(from_cell)
	var end_pos := grid.cell_center(to_cell)
	var total_dist := start_pos.distance_to(end_pos)
	if total_dist <= 0.0:
		return true
	var dir_vec := (end_pos - start_pos) / total_dist
	var max_step := 0.25 * float(DungeonGrid.CELL_SIZE)
	var traveled := 0.0
	var prev_cell := from_cell
	while traveled < total_dist:
		var step := minf(max_step, total_dist - traveled)
		traveled += step
		var pos := start_pos + dir_vec * traveled
		var next_cell := Vector2i(
			floori(pos.x / float(DungeonGrid.CELL_SIZE)),
			floori(pos.y / float(DungeonGrid.CELL_SIZE))
		)
		if next_cell != prev_cell:
			if next_cell.x != prev_cell.x and next_cell.y != prev_cell.y:
				var side_x := Vector2i(next_cell.x, prev_cell.y)
				var side_y := Vector2i(prev_cell.x, next_cell.y)
				if not _is_cell_los_passable(side_x) or not _is_cell_los_passable(side_y):
					return false
			if not _is_cell_los_passable(next_cell):
				return false
			prev_cell = next_cell
		if prev_cell == to_cell:
			return true
	return true


func find_nearest_valid_target() -> Node:
	if not auto_target_enabled or grid == null or not _target_list_provider.is_valid():
		return null
	var raw_targets: Variant = _target_list_provider.call()
	if not (raw_targets is Array):
		return null
	var best_target: Node = null
	var best_dist_sq: float = INF
	var max_range_sq: float = PROJECTILE_RANGE * PROJECTILE_RANGE
	for candidate in raw_targets:
		if candidate == null or not (candidate is Node):
			continue
		var target := candidate as Node
		if not is_instance_valid(target) or target == self:
			continue
		if target.has_method("is_alive") and not bool(target.is_alive()):
			continue
		var target_cell := _read_node_cell(target)
		if target_cell == Vector2i(-1, -1) or target_cell == cell:
			continue
		var delta := Vector2(target_cell - cell)
		var dist_sq := delta.length_squared()
		if dist_sq > max_range_sq:
			continue
		if not _is_target_visible_in_fog(target):
			continue
		if not _has_line_of_sight(cell, target_cell):
			continue
		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best_target = target
	return best_target


func update_aim() -> Vector2i:
	if _explicit_aim_vector_active and not _explicit_aim_vector.is_zero_approx():
		if auto_target_enabled:
			_locked_target = find_nearest_valid_target()
			if _locked_target != null and not _is_target_visible_in_fog(_locked_target):
				_locked_target = null
		else:
			_locked_target = null
		_aim_vector = _explicit_aim_vector.normalized()
		var snapped_explicit := snap_vector_to_8dir(_aim_vector)
		_aim_direction = snapped_explicit if snapped_explicit != Vector2i.ZERO else facing_direction
		return _aim_direction

	if auto_target_enabled:
		_locked_target = find_nearest_valid_target()
		if _locked_target != null and not _is_target_visible_in_fog(_locked_target):
			_locked_target = null
		if _locked_target != null:
			var target_cell := _read_node_cell(_locked_target)
			if target_cell != Vector2i(-1, -1) and target_cell != cell and grid != null:
				var delta := grid.cell_center(target_cell) - grid.cell_center(cell)
				if not delta.is_zero_approx():
					_aim_vector = delta.normalized()
					var snapped := snap_vector_to_8dir(_aim_vector)
					if snapped != Vector2i.ZERO:
						_aim_direction = snapped
						return _aim_direction
			var snapped_cell := snap_vector_to_8dir(Vector2(target_cell - cell))
			if snapped_cell != Vector2i.ZERO:
				_aim_direction = snapped_cell
				_aim_vector = Vector2(snapped_cell).normalized()
				return _aim_direction
	else:
		_locked_target = null
		if _has_active_mouse_aim():
			var delta := get_mouse_aim_world_position() - position
			if not delta.is_zero_approx():
				_aim_vector = delta.normalized()
				var snapped_mouse := snap_vector_to_8dir(_aim_vector)
				_aim_direction = snapped_mouse if snapped_mouse != Vector2i.ZERO else facing_direction
				return _aim_direction

	_aim_direction = facing_direction
	_aim_vector = Vector2(facing_direction).normalized()
	return _aim_direction


## Returns the normalized aim vector toward the mouse cursor (free aim),
## the locked target's cell center (auto-aim), or the 8-directional fallback.
func get_aim_vector() -> Vector2:
	update_aim()
	if not _aim_vector.is_zero_approx():
		return _aim_vector
	return Vector2(facing_direction).normalized()


## Applies damage to the player, clamping HP at 0 and emitting died once on defeat.
## Returns {"ok": bool, "hp": int, "defeated": bool, "error": String}.
func take_damage(amount: int, source: Node = null) -> Dictionary:
	if amount <= 0:
		return {
			"ok": false,
			"hp": _current_hp,
			"defeated": _is_dead,
			"error": "Damage amount must be positive",
		}
	if _is_dead or _current_hp <= 0:
		return {
			"ok": false,
			"hp": 0,
			"defeated": true,
			"error": "Player is already defeated",
		}
	if _invulnerability_timer > 0.0:
		return {
			"ok": false,
			"hp": _current_hp,
			"defeated": _is_dead,
			"error": "Player is invulnerable",
		}

	_current_hp = maxi(_current_hp - amount, 0)
	health_changed.emit(_current_hp, _max_hp)
	damaged.emit(amount, source)
	if _current_hp == 0:
		_is_dead = true
		_invulnerability_timer = 0.0
		modulate.a = 1.0
		died.emit(source)
	elif invulnerability_duration > 0.0:
		_invulnerability_timer = invulnerability_duration
		modulate.a = INVULNERABILITY_BLINK_ALPHA
		_request_redraw()

	return {
		"ok": true,
		"hp": _current_hp,
		"defeated": _is_dead,
		"error": "",
	}


func heal(amount: int) -> Dictionary:
	if not is_alive():
		return {"ok": false, "error": "Cannot heal a defeated player"}
	if amount <= 0:
		return {"ok": false, "error": "Healing amount must be positive"}

	var healing_applied: int = min(amount, _max_hp - _current_hp)
	if healing_applied <= 0:
		return {"ok": false, "error": "Healing would not increase Current HP"}

	_current_hp += healing_applied
	health_changed.emit(_current_hp, _max_hp)
	return {"ok": true, "error": ""}


func set_max_hp_effects(effects_by_source: Dictionary) -> Dictionary:
	var validation: Dictionary = validate_max_hp_effects(effects_by_source)
	if not validation["ok"]:
		return validation

	var validated_effects: Dictionary = {}
	for source_id in effects_by_source:
		var effect: Variant = effects_by_source[source_id]
		validated_effects[source_id] = effect.duplicate()

	var previous_effects := _max_hp_effects.duplicate(true)
	var previous_current_hp := _current_hp
	var previous_max_hp := _max_hp
	var newly_added_current_hp := _get_new_current_hp_contribution(
		previous_effects,
		validated_effects
	)

	_max_hp_effects = validated_effects
	_max_hp = _INITIAL_MAX_HP + _get_max_hp_modifier(_max_hp_effects)
	_current_hp = min(_current_hp + newly_added_current_hp, _max_hp)

	if _max_hp != previous_max_hp:
		max_hp_changed.emit(_max_hp)
	if _current_hp != previous_current_hp:
		health_changed.emit(_current_hp, _max_hp)
	return {"ok": true, "error": ""}


func validate_max_hp_effects(effects_by_source: Dictionary) -> Dictionary:
	for source_id in effects_by_source:
		if typeof(source_id) != TYPE_STRING or source_id.is_empty():
			return {"ok": false, "error": "invalid_effect"}
		if not _is_valid_max_hp_effect(effects_by_source[source_id]):
			return {"ok": false, "error": "invalid_effect"}
	return {"ok": true, "error": ""}


func reset_hp(defer_signals: bool = false) -> Dictionary:
	end_combat()
	_movement_slow_sources.clear()
	var previous_current_hp := _current_hp
	var previous_max_hp := _max_hp
	_max_hp_effects.clear()
	_attack_damage_bonus = 0
	_attack_interval_multiplier = 1.0
	_max_hp = _INITIAL_MAX_HP
	_current_hp = _INITIAL_MAX_HP
	_is_dead = false
	_attack_cooldown = 0.0
	_attack_flash_timer = 0.0
	_attack_flash_dir = Vector2i.ZERO
	_invulnerability_timer = 0.0
	modulate.a = 1.0
	_request_redraw()

	var current_hp_changed := _current_hp != previous_current_hp
	var max_value_changed := _max_hp != previous_max_hp
	if defer_signals and (current_hp_changed or max_value_changed):
		call_deferred(
			"_publish_reset_hp_signals",
			current_hp_changed,
			max_value_changed
		)
	else:
		_publish_reset_hp_signals(current_hp_changed, max_value_changed)
	return {"ok": true, "error": ""}


func _publish_reset_hp_signals(
	current_hp_changed: bool,
	max_value_changed: bool
) -> void:
	if max_value_changed:
		max_hp_changed.emit(_max_hp)
	if current_hp_changed:
		health_changed.emit(_current_hp, _max_hp)


func _is_valid_max_hp_effect(effect: Variant) -> bool:
	if not (effect is Dictionary):
		return false
	if effect.keys().size() != 5:
		return false
	if (
		effect.get("type") != "stat"
		or effect.get("stat") != "max_hp"
		or effect.get("operation") != "add"
	):
		return false

	var value: Variant = effect.get("value")
	if typeof(value) != TYPE_INT or value <= 0:
		return false

	var hp_behavior: Variant = effect.get("hp_behavior")
	return (
		hp_behavior == "increase_max_only"
		or hp_behavior == "increase_max_and_current"
	)


func _get_max_hp_modifier(effects_by_source: Dictionary) -> int:
	var modifier := 0
	for effect in effects_by_source.values():
		modifier += effect["value"]
	return modifier


func _get_new_current_hp_contribution(
	previous_effects_by_source: Dictionary,
	new_effects_by_source: Dictionary
) -> int:
	var contribution := 0
	for source_id in new_effects_by_source:
		if previous_effects_by_source.has(source_id):
			continue
		var effect: Dictionary = new_effects_by_source[source_id]
		if effect["hp_behavior"] == "increase_max_and_current":
			contribution += effect["value"]
	return contribution


## Places the player on grid.start_cell. Returns {"ok": bool, "error": String}.
func setup(new_grid: DungeonGrid) -> Dictionary:
	if new_grid == null:
		return {"ok": false, "error": "grid is null"}
	if not new_grid.is_walkable(new_grid.start_cell):
		return {"ok": false, "error": "start cell is not walkable"}
	_movement_slow_sources.clear()
	_cooldown = 0.0
	_attack_cooldown = 0.0
	_attack_flash_timer = 0.0
	_attack_flash_dir = Vector2i.ZERO
	_invulnerability_timer = 0.0
	_move_anim_timer = 0.0
	_anim_time = 0.0
	_anim_frame_index = 0
	grid = new_grid
	cell = grid.start_cell
	_sprite_flip_h = facing_direction.x < 0
	_invulnerability_timer = 0.0
	modulate.a = 1.0
	_locked_target = null
	_last_locked_target_cell = Vector2i(-1, -1)
	_aim_direction = facing_direction
	_aim_vector = Vector2(facing_direction).normalized()
	_last_tick_aim_vector = _aim_vector
	_explicit_aim_vector_active = false
	_explicit_aim_vector = Vector2.ZERO
	_refresh_sprite_texture()
	_ensure_crosshair_node()
	position = grid.cell_center(cell)
	_visual_world_position = position
	_visual_move_active = false
	_visual_move_elapsed = 0.0
	_visual_move_duration = 0.0
	_visual_bob_time = 0.0
	_update_visual_sprite()
	_update_crosshair_visual()
	_request_redraw()
	return {"ok": true, "error": ""}


## Tries to move one grid step. By default only orthogonal steps are accepted
## for backward compatibility; pass allow_diagonal = true (or call try_move_8dir)
## to allow 8-directional steps with diagonal corner-cutting prevention.
## Returns {"ok": bool, "cell": Vector2i, "error": String}; on failure nothing changes.
func try_move(direction: Vector2i, allow_diagonal: bool = false) -> Dictionary:
	if not is_alive():
		return {"ok": false, "cell": cell, "error": "player is defeated"}
	if grid == null:
		return {"ok": false, "cell": cell, "error": "player is not set up"}
	if allow_diagonal:
		if direction == Vector2i.ZERO or absi(direction.x) > 1 or absi(direction.y) > 1:
			return {"ok": false, "cell": cell, "error": "direction must be one 8-directional step"}
	else:
		if absi(direction.x) + absi(direction.y) != 1:
			return {"ok": false, "cell": cell, "error": "direction must be one orthogonal step"}
	facing_direction = direction
	if direction.x != 0:
		_sprite_flip_h = direction.x < 0
	_request_redraw()
	var target := cell + direction
	if not is_cell_passable(target):
		return {"ok": false, "cell": cell, "error": "blocked"}
	if direction.x != 0 and direction.y != 0:
		var side_x := cell + Vector2i(direction.x, 0)
		var side_y := cell + Vector2i(0, direction.y)
		if not is_cell_passable(side_x) or not is_cell_passable(side_y):
			return {"ok": false, "cell": cell, "error": "blocked"}
	var old_cell := cell
	cell = target
	_move_anim_timer = MOVE_INTERVAL * 1.1
	_update_active_sprite_frame()
	var from_visual_world := _get_rendered_movement_world_position()
	position = grid.cell_center(cell)
	_start_visual_move(from_visual_world, position, MOVE_INTERVAL / get_movement_speed_multiplier())
	moved.emit(cell)
	cell_changed.emit(old_cell, cell)
	update_aim()
	return {"ok": true, "cell": cell, "error": ""}


## Convenience wrapper for 8-directional movement with corner-cutting prevention.
func try_move_8dir(direction: Vector2i) -> Dictionary:
	return try_move(direction, true)


## Attempts a basic attack against an explicit target or the target at the faced cell.
## Cooldown is only started when attacking a valid target.
## Returns {"ok": bool, "error": String, "damage": int, "target_hp": int}.
func try_attack(
	target: Node = null,
	combat_manager: Node = null
) -> Dictionary:
	if not is_alive():
		return _attack_failure("player is defeated")
	if _attack_cooldown > 0.0:
		return _attack_failure("attack_on_cooldown")

	var active_combat: Node = (
		combat_manager if combat_manager != null else _combat_manager
	)
	if active_combat == null or not active_combat.has_method("resolve_attack"):
		return _attack_failure("combat_manager_missing")

	var resolved_target: Node = target
	if resolved_target == null and _attack_target_provider.is_valid():
		resolved_target = _attack_target_provider.call(cell + facing_direction)
	if resolved_target == null:
		_trigger_attack_flash(facing_direction)
		attack_triggered.emit(facing_direction)
		return _attack_failure("no_target")

	var result: Dictionary = active_combat.resolve_attack(
		self,
		resolved_target,
		get_attack_damage()
	)
	if result.get("ok", false):
		_attack_cooldown = get_attack_interval()
		_trigger_attack_flash(facing_direction)
		attack_triggered.emit(facing_direction)
	return result


func _trigger_attack_flash(direction: Vector2i) -> void:
	_attack_flash_dir = direction
	_attack_flash_timer = ATTACK_FLASH_DURATION
	_request_redraw()


func _attack_failure(error: String) -> Dictionary:
	return {
		"ok": false,
		"error": error,
		"damage": 0,
		"target_hp": 0,
	}


## Fires an 8-directional projectile along facing_direction, respecting attack cooldown.
## Returns {"ok": bool, "error": String, "projectile": Projectile or null}.
func fire_projectile(
	combat_manager: Node = null,
	target_provider: Callable = Callable(),
	projectile_parent: Node = null
) -> Dictionary:
	if not is_alive():
		return {"ok": false, "error": "player is defeated", "projectile": null}
	if _attack_cooldown > 0.0:
		return {"ok": false, "error": "attack_on_cooldown", "projectile": null}
	if grid == null:
		return {"ok": false, "error": "player is not set up", "projectile": null}
	var fire_dir: Vector2i = update_aim()
	if fire_dir == Vector2i.ZERO or absi(fire_dir.x) > 1 or absi(fire_dir.y) > 1:
		return {"ok": false, "error": "invalid_direction", "projectile": null}
	var fire_vector: Vector2 = get_aim_vector()

	var active_combat: Node = (
		combat_manager if combat_manager != null else _combat_manager
	)
	var active_provider: Callable = (
		target_provider if target_provider.is_valid() else _attack_target_provider
	)

	var projectile = ProjectileScript.new()
	var setup_res: Dictionary = projectile.setup(
		self,
		fire_vector,
		grid,
		active_combat,
		get_attack_damage(),
		PROJECTILE_RANGE,
		active_provider,
		Callable(self, "is_cell_passable"),
		_projectile_boundary_checker
	)
	if not setup_res.get("ok", false):
		projectile.free()
		return {"ok": false, "error": str(setup_res.get("error", "projectile_setup_failed")), "projectile": null}

	projectile.set_fixed_tick_managed(true)
	var parent_node: Node = projectile_parent if projectile_parent != null else get_parent()
	if parent_node != null:
		parent_node.add_child(projectile)

	_attack_cooldown = get_attack_interval()
	attack_triggered.emit(fire_dir)
	projectile_fired.emit(projectile, fire_dir)
	return {"ok": true, "error": "", "projectile": projectile}


func _input(event: InputEvent) -> void:
	if _replay_aim_locked or auto_target_enabled:
		return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		if not _live_mouse_aim_enabled:
			_live_mouse_aim_enabled = true
		update_aim()
		_update_crosshair_visual()


func _process(delta: float) -> void:
	if not _fixed_tick_managed:
		_cooldown = maxf(_cooldown - delta, 0.0)
		_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
		if _attack_flash_timer > 0.0:
			_attack_flash_timer = maxf(_attack_flash_timer - delta, 0.0)
		if _invulnerability_timer > 0.0:
			_invulnerability_timer = maxf(_invulnerability_timer - delta, 0.0)
			modulate.a = INVULNERABILITY_BLINK_ALPHA if (_invulnerability_timer > 0.0 and int(floor(_invulnerability_timer * 16.0)) % 2 == 0) else 1.0
			queue_redraw()
		else:
			modulate.a = 1.0
		if _move_anim_timer > 0.0:
			_move_anim_timer = maxf(_move_anim_timer - delta, 0.0)

	# Gameplay timers and movement run from Main.fixed ticks. This callback is visual-only.
	_sync_visual_position_after_external_reset()
	_update_visual_move(delta)
	var previous_region := _sprite_region
	_anim_time += delta
	_update_active_sprite_frame()
	if _sprite_sheet != null and _sprite_region != previous_region:
		_request_redraw()
	_update_visual_sprite()
	var prev_target := _locked_target
	var prev_aim := _aim_direction
	var prev_aim_vec := _aim_vector
	update_aim()
	if not auto_target_enabled and _has_active_mouse_aim() and absf(_aim_vector.x) > 0.05:
		var next_flip := _aim_vector.x < 0.0
		if next_flip != _sprite_flip_h:
			_sprite_flip_h = next_flip
			_update_visual_sprite()
			_request_redraw()
	_update_crosshair_visual()
	if _locked_target != prev_target or _aim_direction != prev_aim or not _aim_vector.is_equal_approx(prev_aim_vec):
		_request_redraw()
	if not _fixed_tick_managed and _cooldown <= 0.0 and is_alive():
		var direction := _read_direction()
		if direction != Vector2i.ZERO:
			try_move(direction, true)
			_cooldown = MOVE_INTERVAL / get_movement_speed_multiplier()


func set_fixed_tick_managed(enabled: bool) -> void:
	_fixed_tick_managed = enabled


func _start_visual_move(from_world: Vector2, target_world: Vector2, duration: float) -> void:
	_visual_move_from = from_world - Vector2(0.0, _get_visual_bob_offset())
	_visual_move_to = target_world
	_visual_move_elapsed = 0.0
	_visual_move_duration = maxf(duration, 0.001)
	_visual_move_active = true
	_visual_world_position = _visual_move_from
	_update_visual_sprite()


func _update_visual_move(delta: float) -> void:
	if _visual_move_active:
		_visual_move_elapsed = minf(_visual_move_elapsed + delta, _visual_move_duration)
		var ratio := _visual_move_elapsed / _visual_move_duration
		_visual_world_position = _visual_move_from.lerp(_visual_move_to, ratio)
		if ratio >= 1.0:
			_visual_world_position = _visual_move_to
			_visual_move_active = false
			_visual_bob_time = 0.0
	if _visual_move_active or _move_anim_timer > 0.0:
		_visual_bob_time += delta
	elif _visual_bob_time != 0.0:
		_visual_bob_time = 0.0


func _get_visual_bob_offset() -> float:
	if _visual_move_active or _move_anim_timer > 0.0:
		return sin(_visual_bob_time * TAU * VISUAL_BOB_FREQUENCY) * VISUAL_BOB_AMPLITUDE
	return 0.0


func _get_rendered_movement_world_position() -> Vector2:
	return _visual_world_position + Vector2(0.0, _get_visual_bob_offset())


func _sync_visual_position_after_external_reset() -> void:
	if _visual_move_active:
		if position != _visual_move_to:
			_visual_world_position = position
			_visual_move_active = false
			_visual_move_elapsed = 0.0
			_visual_move_duration = 0.0
			_visual_bob_time = 0.0
	elif _visual_world_position != position:
		_visual_world_position = position
		_visual_bob_time = 0.0


## Advances gameplay state once for a fixed tick.
func step_tick(
	delta: float,
	direction: Vector2i = Vector2i.ZERO,
	attack_pressed: bool = false,
	aim_input: Variant = null
) -> Dictionary:
	if delta <= 0.0:
		return {"ok": false, "error": "invalid_tick_delta"}

	_fixed_tick_managed = true
	if aim_input != null:
		set_explicit_aim_vector(aim_input)
	_cooldown = maxf(_cooldown - delta, 0.0)
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	if _attack_flash_timer > 0.0:
		_attack_flash_timer = maxf(_attack_flash_timer - delta, 0.0)
		_request_redraw()
	if _invulnerability_timer > 0.0:
		_invulnerability_timer = maxf(_invulnerability_timer - delta, 0.0)
		modulate.a = INVULNERABILITY_BLINK_ALPHA if (_invulnerability_timer > 0.0 and int(floor(_invulnerability_timer * 16.0)) % 2 == 0) else 1.0
		_request_redraw()
	if _move_anim_timer > 0.0:
		_move_anim_timer = maxf(_move_anim_timer - delta, 0.0)
	var previous_region := _sprite_region
	_anim_time += delta
	_update_active_sprite_frame()
	if _sprite_sheet != null and _sprite_region != previous_region:
		_request_redraw()
	if not is_alive():
		_update_crosshair_visual()
		return {"ok": false, "error": "player is defeated"}

	var prev_target := _locked_target
	var prev_target_cell := _last_locked_target_cell
	var prev_aim := _aim_direction
	var prev_aim_vec := _aim_vector
	update_aim()

	var moved := false
	if _cooldown <= 0.0 and direction != Vector2i.ZERO:
		var move_result: Dictionary = try_move(direction, true)
		moved = bool(move_result.get("ok", false))
		if moved:
			_cooldown = MOVE_INTERVAL / get_movement_speed_multiplier()

	var resolved_vec := get_aim_vector()
	if not _explicit_aim_vector_active:
		var quantized := quantize_aim_vector(resolved_vec)
		if not quantized.is_zero_approx():
			_aim_vector = quantized
			resolved_vec = quantized
	_last_tick_aim_vector = resolved_vec

	var current_target_cell := get_lock_on_reticle_cell()
	_last_locked_target_cell = current_target_cell
	if (
		_locked_target != prev_target
		or _aim_direction != prev_aim
		or not _aim_vector.is_equal_approx(prev_aim_vec)
		or current_target_cell != prev_target_cell
	):
		_request_redraw()
	_update_crosshair_visual()

	var attack_result: Dictionary = {}
	if attack_pressed and _attack_cooldown <= 0.0:
		var was_explicit := _explicit_aim_vector_active
		var prev_explicit := _explicit_aim_vector
		if not was_explicit and not resolved_vec.is_zero_approx():
			_explicit_aim_vector_active = true
			_explicit_aim_vector = resolved_vec
		attack_result = fire_projectile()
		if not was_explicit:
			_explicit_aim_vector_active = false
			_explicit_aim_vector = prev_explicit

	return {
		"ok": true,
		"error": "",
		"moved": moved,
		"attack": attack_result,
	}


func _read_direction() -> Vector2i:
	var up := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var down := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	return combine_direction_inputs(up, down, left, right)


## Combines directional input flags into an 8-directional Vector2i step.
static func combine_direction_inputs(
	up: bool,
	down: bool,
	left: bool,
	right: bool
) -> Vector2i:
	var dx := 0
	if left:
		dx -= 1
	if right:
		dx += 1
	var dy := 0
	if up:
		dy -= 1
	if down:
		dy += 1
	return Vector2i(dx, dy)


func _ready() -> void:
	ensure_attack_input_action()
	_refresh_sprite_texture()
	_ensure_crosshair_node()
	_update_crosshair_visual()


func _ensure_crosshair_node() -> void:
	if _crosshair_node != null and is_instance_valid(_crosshair_node):
		return
	_crosshair_node = Node2D.new()
	_crosshair_node.name = "MouseCrosshair"
	_crosshair_node.z_as_relative = false
	_crosshair_node.z_index = CROSSHAIR_Z_INDEX
	_crosshair_node.draw.connect(_draw_crosshair)
	add_child(_crosshair_node)


func _update_crosshair_visual() -> void:
	if _crosshair_node == null or not is_instance_valid(_crosshair_node):
		return
	var should_show := has_mouse_crosshair()
	var local_pos := get_crosshair_world_position() - position if should_show else Vector2.ZERO
	_crosshair_node.visible = should_show
	_crosshair_node.position = local_pos
	if should_show != _last_crosshair_visible or not local_pos.is_equal_approx(_last_crosshair_local_pos):
		_last_crosshair_visible = should_show
		_last_crosshair_local_pos = local_pos
		_crosshair_node.queue_redraw()


func _draw_crosshair() -> void:
	if not has_mouse_crosshair() or _crosshair_node == null or not is_instance_valid(_crosshair_node):
		return
	var radius := 7.0
	var inner := 3.5
	var outer := 11.0
	_crosshair_node.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, CROSSHAIR_OUTLINE_COLOR, 3.0, true)
	_crosshair_node.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, CROSSHAIR_COLOR, 1.6, true)
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_crosshair_node.draw_line(dir * inner, dir * outer, CROSSHAIR_OUTLINE_COLOR, 3.0, true)
		_crosshair_node.draw_line(dir * inner, dir * outer, CROSSHAIR_COLOR, 1.6, true)
	_crosshair_node.draw_circle(Vector2.ZERO, 2.0, CROSSHAIR_OUTLINE_COLOR)
	_crosshair_node.draw_circle(Vector2.ZERO, 1.2, CROSSHAIR_COLOR)


func get_facing_indicator_points(dir: Vector2i = facing_direction) -> PackedVector2Array:
	if dir == Vector2i.ZERO:
		return PackedVector2Array()
	return get_facing_indicator_points_vec(Vector2(dir))


func get_facing_indicator_points_vec(forward_vec: Vector2) -> PackedVector2Array:
	if forward_vec.is_zero_approx():
		return PackedVector2Array()
	var forward := forward_vec.normalized()
	var right := Vector2(-forward.y, forward.x)
	var tip := forward * (FACING_INDICATOR_DISTANCE + FACING_INDICATOR_LENGTH * 0.5)
	var base_center := forward * (FACING_INDICATOR_DISTANCE - FACING_INDICATOR_LENGTH * 0.5)
	var left_pt := base_center - right * FACING_INDICATOR_HALF_WIDTH
	var right_pt := base_center + right * FACING_INDICATOR_HALF_WIDTH
	return PackedVector2Array([tip, right_pt, left_pt])


func _draw_facing_indicator() -> void:
	var aim_vec := get_aim_vector()
	var points := (
		get_facing_indicator_points_vec(aim_vec)
		if (not auto_target_enabled or _explicit_aim_vector_active)
		else get_facing_indicator_points(_aim_direction)
	)
	if points.size() != 3:
		return
	var fill_color := (
		FACING_INDICATOR_LOCKED_COLOR if _locked_target != null else FACING_INDICATOR_COLOR
	)
	draw_colored_polygon(points, fill_color)
	var outline := PackedVector2Array([points[0], points[1], points[2], points[0]])
	draw_polyline(outline, FACING_INDICATOR_OUTLINE_COLOR, 1.5, true)


func _draw_lock_on_reticle() -> void:
	if not has_lock_on_reticle():
		return
	var target_cell := get_lock_on_reticle_cell()
	var offset := grid.cell_center(target_cell) - position
	var radius := float(DungeonGrid.CELL_SIZE) * 0.46
	draw_arc(offset, radius, 0.0, TAU, 32, LOCK_RETICLE_COLOR, 2.0, true)
	var tick_inner := radius - 3.0
	var tick_outer := radius + 4.0
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(offset + dir * tick_inner, offset + dir * tick_outer, LOCK_RETICLE_COLOR, 2.0, true)


func _draw() -> void:
	if _visual_sprite == null:
		if _sprite_sheet != null:
			var draw_size := _sprite_region.size * 1.45
			var draw_position := Vector2(
				-draw_size.x * 0.5,
				float(DungeonGrid.CELL_SIZE) * 0.45 - draw_size.y
			)
			var rect := Rect2(draw_position, draw_size)
			if _sprite_flip_h:
				draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0, 1.0))
			draw_texture_rect_region(_sprite_sheet, rect, _sprite_region)
			if _sprite_flip_h:
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			var side := DungeonGrid.CELL_SIZE * 0.6
			draw_rect(Rect2(Vector2.ONE * (-side * 0.5), Vector2.ONE * side), BODY_COLOR)
	_draw_facing_indicator()
	_draw_lock_on_reticle()
	if _attack_flash_timer > 0.0 and _attack_flash_dir != Vector2i.ZERO:
		var offset := Vector2(_attack_flash_dir) * float(DungeonGrid.CELL_SIZE)
		var flash_side := DungeonGrid.CELL_SIZE * 0.8
		draw_rect(
			Rect2(offset - Vector2.ONE * (flash_side * 0.5), Vector2.ONE * flash_side),
			ATTACK_FLASH_COLOR
		)
