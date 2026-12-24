class_name DashVisuals
extends Node2D
## Dedicated visual helper for smooth dash motion, 5-frame dash poses,
## afterimage ghosts, and start/stop dust puffs (Issue #150).
##
## Listens to Player.dash_started without altering gameplay logic, dash distance,
## 9-tick i-frames, 48-tick cooldown, or replay determinism.

const DASH_DURATION: float = 9.0 / 60.0  # Matches Player.DASH_ACTIVE_TICKS (0.15s)
const RECOVERY_BLEND_DURATION: float = 0.06
const GHOST_LIFETIME: float = 0.22
const REDUCED_GHOST_LIFETIME: float = 0.14
const DUST_LIFETIME: float = 0.26
const TRAIL_LIFETIME: float = 0.20

const POSE_NAMES: Array[String] = ["windup", "launch", "streak", "brace", "landing"]
const POSE_THRESHOLDS: Array[float] = [0.0, 0.16, 0.36, 0.62, 0.84]

const GHOST_SPAWN_PROGRESS: Array[float] = [0.0, 0.26, 0.52, 0.78]
const REDUCED_GHOST_SPAWN_PROGRESS: Array[float] = [0.0]

const START_DUST_COUNT: int = 5
const STOP_DUST_COUNT: int = 5
const REDUCED_DUST_COUNT: int = 2

const RANGER_TINT := Color(0.55, 0.85, 1.0, 1.0)
const WARRIOR_TINT := Color(0.88, 0.94, 1.0, 1.0)
const DUST_COLOR := Color(0.82, 0.78, 0.71, 1.0)

var _player: Node2D = null
var _reduced_motion: bool = false
var _active: bool = false
var _elapsed: float = 0.0
var _duration: float = DASH_DURATION
var _direction: Vector2i = Vector2i.DOWN
var _is_melee: bool = false
var _in_place_lunge: bool = false
var _recovery_remaining: float = 0.0
var _recovery_from_scale: Vector2 = Vector2.ONE
var _recovery_from_rotation: float = 0.0

var _spawned_ghost_indices: Array[bool] = []
var _total_ghosts_this_dash: int = 0
var _start_dust_this_dash: int = 0
var _stop_dust_this_dash: int = 0
var _stop_dust_spawned: bool = false

var _ghosts: Array[Dictionary] = []
var _dust: Array[Dictionary] = []
var _trails: Array[Dictionary] = []


func _init() -> void:
	z_index = -1
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## Cubic ease-out curve in [0, 1]: fast burst out of windup, smooth deceleration.
static func ease_out_cubic(t: float) -> float:
	var inv := 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - inv * inv * inv


func attach(player_node: Node2D) -> void:
	if _player == player_node:
		return
	if is_instance_valid(_player) and _player.has_signal("dash_started"):
		var prev_cb := Callable(self, "_on_dash_started")
		if _player.dash_started.is_connected(prev_cb):
			_player.dash_started.disconnect(prev_cb)
	_player = player_node
	if is_instance_valid(_player) and _player.has_signal("dash_started"):
		var cb := Callable(self, "_on_dash_started")
		if not _player.dash_started.is_connected(cb):
			_player.dash_started.connect(cb)


func set_reduced_motion(enabled: bool) -> void:
	_reduced_motion = enabled


func is_reduced_motion() -> bool:
	return _reduced_motion


func is_dash_active() -> bool:
	return _active


func is_recovering() -> bool:
	return _recovery_remaining > 0.0


func get_elapsed() -> float:
	return _elapsed


func get_duration() -> float:
	return _duration


func get_dash_direction() -> Vector2i:
	return _direction


func get_progress() -> float:
	if not _active or _duration <= 0.0:
		return 1.0
	return clampf(_elapsed / _duration, 0.0, 1.0)


func get_pose_index() -> int:
	if not _active:
		return -1
	var p := get_progress()
	for i in range(POSE_THRESHOLDS.size() - 1, -1, -1):
		if p >= POSE_THRESHOLDS[i]:
			return i
	return 0


func get_pose_name() -> String:
	var idx := get_pose_index()
	if idx < 0 or idx >= POSE_NAMES.size():
		return ""
	return POSE_NAMES[idx]


func get_ghost_count() -> int:
	return _ghosts.size()


func get_total_ghosts_spawned_this_dash() -> int:
	return _total_ghosts_this_dash


func get_dust_count() -> int:
	return _dust.size()


func get_start_dust_count() -> int:
	return _start_dust_this_dash


func get_stop_dust_count() -> int:
	return _stop_dust_this_dash


func get_trail_count() -> int:
	return _trails.size()


func reset() -> void:
	_active = false
	_elapsed = 0.0
	_in_place_lunge = false
	_recovery_remaining = 0.0
	_recovery_from_scale = Vector2.ONE
	_recovery_from_rotation = 0.0
	_spawned_ghost_indices.clear()
	_total_ghosts_this_dash = 0
	_start_dust_this_dash = 0
	_stop_dust_this_dash = 0
	_stop_dust_spawned = false
	_ghosts.clear()
	_dust.clear()
	_trails.clear()
	queue_redraw()


## Smoothly blends any remaining dash squash/lean into the run cycle when movement is held.
func transition_to_run() -> void:
	if not _active:
		return
	var pose := get_pose_transform()
	_recovery_from_scale = pose["scale"]
	_recovery_from_rotation = pose["rotation"]
	_recovery_remaining = RECOVERY_BLEND_DURATION
	_spawn_stop_effects()
	_active = false
	queue_redraw()


## Completes the active dash pose if simulation ticks finished before _process caught up.
func finish() -> void:
	if not _active:
		return
	_elapsed = _duration
	_check_scheduled_ghosts()
	_spawn_stop_effects()
	_active = false
	_recovery_remaining = 0.0
	queue_redraw()


func _on_dash_started(direction: Vector2i) -> void:
	if not is_instance_valid(_player):
		return
	_direction = direction
	_is_melee = _player.is_melee() if _player.has_method("is_melee") else false
	_active = true
	_elapsed = 0.0
	_duration = DASH_DURATION
	_recovery_remaining = 0.0
	_total_ghosts_this_dash = 0
	_start_dust_this_dash = 0
	_stop_dust_this_dash = 0
	_stop_dust_spawned = false

	var start_world := _current_player_visual_world()
	var end_world := _player.position
	_in_place_lunge = start_world.distance_squared_to(end_world) < 1.0

	if _player.has_method("begin_dash_visual_move"):
		_player.begin_dash_visual_move(_duration)

	var schedule := _ghost_schedule()
	_spawned_ghost_indices.clear()
	for _i in schedule.size():
		_spawned_ghost_indices.append(false)

	_spawn_start_effects(start_world, end_world)
	_check_scheduled_ghosts()
	queue_redraw()


func advance(delta: float) -> void:
	delta = maxf(delta, 0.0)
	if _active:
		_elapsed = minf(_elapsed + delta, _duration)
		_check_scheduled_ghosts()
		if _elapsed >= _duration:
			var pose := get_pose_transform()
			_recovery_from_scale = pose["scale"]
			_recovery_from_rotation = pose["rotation"]
			_recovery_remaining = RECOVERY_BLEND_DURATION
			_spawn_stop_effects()
			_active = false
	elif _recovery_remaining > 0.0:
		_recovery_remaining = maxf(_recovery_remaining - delta, 0.0)

	for ghost in _ghosts:
		ghost["age"] = float(ghost["age"]) + delta
	_ghosts = _ghosts.filter(func(g: Dictionary) -> bool: return float(g["age"]) < float(g["life"]))

	for speck in _dust:
		speck["age"] = float(speck["age"]) + delta
		speck["position"] = (speck["position"] as Vector2) + (speck["velocity"] as Vector2) * delta
		speck["velocity"] = (speck["velocity"] as Vector2) * maxf(1.0 - 5.5 * delta, 0.0)
	_dust = _dust.filter(func(d: Dictionary) -> bool: return float(d["age"]) < float(d["life"]))

	for trail in _trails:
		trail["age"] = float(trail["age"]) + delta
	_trails = _trails.filter(func(t: Dictionary) -> bool: return float(t["age"]) < float(t["life"]))

	if _active or _recovery_remaining > 0.0 or not _ghosts.is_empty() or not _dust.is_empty() or not _trails.is_empty():
		queue_redraw()


## Selects a frame from any PR #120 skin dictionary (idle/run frames only, never hit).
func get_sprite_region(skin_frames: Dictionary) -> Rect2:
	var run_frames: Array = skin_frames.get("run", [])
	var idle_frames: Array = skin_frames.get("idle", [])
	var pose := get_pose_index()
	match pose:
		0:
			return run_frames[0] if run_frames.size() > 0 else (idle_frames[0] if idle_frames.size() > 0 else Rect2())
		1:
			return run_frames[1] if run_frames.size() > 1 else (run_frames[0] if run_frames.size() > 0 else Rect2())
		2:
			return run_frames[2] if run_frames.size() > 2 else (run_frames[0] if run_frames.size() > 0 else Rect2())
		3:
			return run_frames[3] if run_frames.size() > 3 else (run_frames[0] if run_frames.size() > 0 else Rect2())
		_:
			if _is_player_moving_held() and run_frames.size() > 0:
				return run_frames[0]
			return idle_frames[0] if idle_frames.size() > 0 else (run_frames[0] if run_frames.size() > 0 else Rect2())


## Returns the current visual pose transform for VisualSprite and WeaponSprite.
func get_pose_transform() -> Dictionary:
	if not _active:
		if _recovery_remaining > 0.0 and RECOVERY_BLEND_DURATION > 0.0:
			var w := 1.0 - (_recovery_remaining / RECOVERY_BLEND_DURATION)
			var smooth := ease_out_cubic(w)
			return {
				"scale": _recovery_from_scale.lerp(Vector2.ONE, smooth),
				"rotation": lerpf(_recovery_from_rotation, 0.0, smooth),
				"offset": Vector2.ZERO,
				"tint": Color.WHITE,
				"weapon_rotation": 0.0,
				"weapon_offset": Vector2.ZERO,
			}
		return {
			"scale": Vector2.ONE,
			"rotation": 0.0,
			"offset": Vector2.ZERO,
			"tint": Color.WHITE,
			"weapon_rotation": 0.0,
			"weapon_offset": Vector2.ZERO,
		}

	var pose := get_pose_index()
	var facing_sign := -1.0 if (_direction.x < 0 or (_direction.x == 0 and _is_player_flipped_h())) else 1.0
	var vertical_only := _direction.x == 0 and _direction.y != 0
	var dir_vec := Vector2(_direction).normalized() if _direction != Vector2i.ZERO else Vector2.RIGHT

	var pose_scale := Vector2.ONE
	var pose_rot := 0.0
	var pose_offset := Vector2.ZERO
	var pose_tint := Color.WHITE
	var weapon_rot := 0.0
	var weapon_off := Vector2.ZERO

	var accent := WARRIOR_TINT if _is_melee else RANGER_TINT
	match pose:
		0:  # Windup crouch
			pose_scale = Vector2(1.18, 0.80)
			pose_rot = (-0.12 * facing_sign) if not vertical_only else 0.0
			pose_offset = -dir_vec * 2.0 + Vector2(0.0, 2.0)
			pose_tint = Color.WHITE.lerp(accent, 0.12)
			weapon_rot = -0.95 * facing_sign if _is_melee else 0.0
			weapon_off = Vector2(-2.0 * facing_sign, 1.0) if _is_melee else -dir_vec * 1.5
		1:  # Launch burst
			pose_scale = Vector2(0.84, 1.24) if vertical_only else Vector2(1.30, 0.78)
			pose_rot = (0.24 * facing_sign) if not vertical_only else 0.0
			pose_offset = dir_vec * (5.0 if _in_place_lunge else 1.5)
			pose_tint = Color.WHITE.lerp(accent, 0.25)
			weapon_rot = 1.15 * facing_sign if _is_melee else 0.0
			weapon_off = Vector2(3.5 * facing_sign, -1.0) if _is_melee else -dir_vec * 2.5
		2:  # Peak dash streak
			pose_scale = Vector2(0.80, 1.30) if vertical_only else Vector2(1.38, 0.74)
			pose_rot = (0.30 * facing_sign) if not vertical_only else 0.0
			pose_offset = dir_vec * (7.0 if _in_place_lunge else 2.5)
			pose_tint = Color.WHITE.lerp(accent, 0.34)
			weapon_rot = 1.65 * facing_sign if _is_melee else 0.0
			weapon_off = Vector2(4.5 * facing_sign, -1.5) if _is_melee else -dir_vec * 3.0
		3:  # Deceleration brace
			pose_scale = Vector2(0.92, 1.12) if vertical_only else Vector2(1.14, 0.88)
			pose_rot = (0.14 * facing_sign) if not vertical_only else 0.0
			pose_offset = dir_vec * (3.0 if _in_place_lunge else 0.5)
			pose_tint = Color.WHITE.lerp(accent, 0.18)
			weapon_rot = 0.85 * facing_sign if _is_melee else 0.0
			weapon_off = Vector2(2.0 * facing_sign, 0.0) if _is_melee else -dir_vec * 1.0
		4:  # Landing recovery
			pose_scale = Vector2(1.12, 0.88)
			pose_rot = 0.0
			pose_offset = Vector2(0.0, 1.5)
			pose_tint = Color.WHITE.lerp(accent, 0.06)
			weapon_rot = 0.0
			weapon_off = Vector2.ZERO

	return {
		"scale": pose_scale,
		"rotation": pose_rot,
		"offset": pose_offset,
		"tint": pose_tint,
		"weapon_rotation": weapon_rot,
		"weapon_offset": weapon_off,
	}


func _ghost_schedule() -> Array[float]:
	return REDUCED_GHOST_SPAWN_PROGRESS if _reduced_motion else GHOST_SPAWN_PROGRESS


func _check_scheduled_ghosts() -> void:
	if not _active or not is_instance_valid(_player):
		return
	var schedule := _ghost_schedule()
	var progress := get_progress()
	for i in schedule.size():
		if i < _spawned_ghost_indices.size() and not _spawned_ghost_indices[i] and progress >= schedule[i]:
			_spawned_ghost_indices[i] = true
			_spawn_ghost()


func _spawn_ghost() -> void:
	if not is_instance_valid(_player):
		return
	var texture: Texture2D = _player.get_sprite_sheet() if _player.has_method("get_sprite_sheet") else null
	var region: Rect2 = _player.get_sprite_region() if _player.has_method("get_sprite_region") else Rect2()
	if region == Rect2():
		return
	var pose := get_pose_transform()
	var flip_h := _is_player_flipped_h()
	var sprite_world := _current_player_sprite_world(region, pose["offset"], pose["scale"])
	var tint := WARRIOR_TINT if _is_melee else RANGER_TINT
	tint.a = 0.24 if _reduced_motion else 0.52
	_ghosts.append({
		"position": sprite_world,
		"texture": texture,
		"region": region,
		"flip_h": flip_h,
		"scale": pose["scale"] as Vector2,
		"rotation": float(pose["rotation"]),
		"tint": tint,
		"age": 0.0,
		"life": REDUCED_GHOST_LIFETIME if _reduced_motion else GHOST_LIFETIME,
	})
	_total_ghosts_this_dash += 1


func _spawn_start_effects(start_world: Vector2, end_world: Vector2) -> void:
	var foot_pos := start_world + Vector2(0.0, float(DungeonGrid.CELL_SIZE) * 0.36)
	var dir_vec := Vector2(_direction).normalized() if _direction != Vector2i.ZERO else Vector2.RIGHT
	var count := REDUCED_DUST_COUNT if _reduced_motion else START_DUST_COUNT
	var perp := Vector2(-dir_vec.y, dir_vec.x)
	for i in count:
		var spread := (float(i) - float(count - 1) * 0.5) / maxf(float(count - 1) * 0.5, 1.0)
		var vel := (-dir_vec * 28.0 + perp * spread * 22.0)
		var puff_pos := foot_pos + perp * spread * 5.0 - dir_vec * 3.0
		_dust.append({
			"position": puff_pos,
			"velocity": vel,
			"size": 2.4 if _reduced_motion else (2.6 + float(i % 2) * 1.0),
			"age": 0.0,
			"life": DUST_LIFETIME,
		})
		_start_dust_this_dash += 1

	var trail_end := end_world if not _in_place_lunge else (start_world + dir_vec * 14.0)
	_trails.append({
		"from": start_world,
		"to": trail_end,
		"dir": dir_vec,
		"color": WARRIOR_TINT if _is_melee else RANGER_TINT,
		"alpha": 0.25 if _reduced_motion else 0.65,
		"age": 0.0,
		"life": TRAIL_LIFETIME,
	})


func _spawn_stop_effects() -> void:
	if _stop_dust_spawned or not is_instance_valid(_player):
		return
	_stop_dust_spawned = true
	var end_world := _player.position
	var foot_pos := end_world + Vector2(0.0, float(DungeonGrid.CELL_SIZE) * 0.36)
	var dir_vec := Vector2(_direction).normalized() if _direction != Vector2i.ZERO else Vector2.RIGHT
	var perp := Vector2(-dir_vec.y, dir_vec.x)
	var count := REDUCED_DUST_COUNT if _reduced_motion else STOP_DUST_COUNT
	for i in count:
		var spread := (float(i) - float(count - 1) * 0.5) / maxf(float(count - 1) * 0.5, 1.0)
		var side_sign := -1.0 if spread < 0.0 else 1.0
		var vel := perp * (spread * 30.0 + side_sign * 8.0) - dir_vec * 8.0
		var puff_pos := foot_pos + perp * spread * 6.0
		_dust.append({
			"position": puff_pos,
			"velocity": vel,
			"size": 2.2 if _reduced_motion else (2.5 + float((i + 1) % 2) * 1.1),
			"age": 0.0,
			"life": DUST_LIFETIME * 0.9,
		})
		_stop_dust_this_dash += 1


func _current_player_visual_world() -> Vector2:
	if not is_instance_valid(_player):
		return Vector2.ZERO
	if _player.has_method("get_visual_world_position"):
		return _player.get_visual_world_position()
	return _player.position


func _current_player_sprite_world(region: Rect2, pose_offset: Vector2, pose_scale: Vector2 = Vector2.ONE) -> Vector2:
	var base: Vector2 = _player.get_sprite_base_offset(region) if _player.has_method("get_sprite_base_offset") else Vector2.ZERO
	var foot_anchor_y := (1.0 - pose_scale.y) * region.size.y * 0.5
	return _current_player_visual_world() + base + Vector2(0.0, foot_anchor_y) + pose_offset


func _is_player_flipped_h() -> bool:
	if not is_instance_valid(_player):
		return false
	return bool(_player.is_sprite_flipped_h()) if _player.has_method("is_sprite_flipped_h") else false


func _is_player_moving_held() -> bool:
	if not is_instance_valid(_player):
		return false
	return bool(_player.is_move_anim_active()) if _player.has_method("is_move_anim_active") else false


func _draw() -> void:
	var origin := _player.position if is_instance_valid(_player) else Vector2.ZERO

	for trail in _trails:
		var t_alpha := (1.0 - float(trail["age"]) / float(trail["life"])) * float(trail["alpha"])
		var from_pt := (trail["from"] as Vector2) - origin
		var to_pt := (trail["to"] as Vector2) - origin
		var dir_vec := trail["dir"] as Vector2
		var side := Vector2(-dir_vec.y, dir_vec.x)
		var base_color := trail["color"] as Color
		var lane_count := 2 if _reduced_motion else 4
		for i in lane_count:
			var offset := side * (float(i) - float(lane_count - 1) * 0.5) * 4.5
			var start_line := from_pt + offset
			var end_line := from_pt.lerp(to_pt, 0.85) + offset
			draw_line(start_line, end_line, Color(base_color, t_alpha * (0.85 - float(i) * 0.12)), 1.6)

	for ghost in _ghosts:
		var tex := ghost["texture"] as Texture2D
		if tex == null:
			continue
		var reg := ghost["region"] as Rect2
		var g_scale := ghost["scale"] as Vector2
		if bool(ghost["flip_h"]):
			g_scale.x *= -1.0
		var fade := 1.0 - clampf(float(ghost["age"]) / float(ghost["life"]), 0.0, 1.0)
		var tint := ghost["tint"] as Color
		tint.a *= fade
		var local_pos := (ghost["position"] as Vector2) - origin
		var rect := Rect2(-reg.size * 0.5, reg.size)
		draw_set_transform(local_pos, float(ghost["rotation"]), g_scale)
		draw_texture_rect_region(tex, rect, reg, tint)
	if not _ghosts.is_empty():
		draw_set_transform(Vector2.ZERO)

	for speck in _dust:
		var d_fade := 1.0 - clampf(float(speck["age"]) / float(speck["life"]), 0.0, 1.0)
		var side_px := float(speck["size"]) * (0.75 + 0.35 * d_fade)
		var d_color := DUST_COLOR
		d_color.a = d_fade * (0.55 if _reduced_motion else 0.82)
		var local_pos := (speck["position"] as Vector2) - origin
		draw_rect(Rect2(local_pos - Vector2.ONE * side_px * 0.5, Vector2.ONE * side_px), d_color)
