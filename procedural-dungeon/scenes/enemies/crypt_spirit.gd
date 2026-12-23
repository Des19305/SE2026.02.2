class_name CryptSpirit
extends Node2D
## Dedicated temporary pursuit hazard for The Crypt Warden's Spirit Summon.
## Not an Enemy, has no HP, cannot be killed, never bounces off walls.
## Pursues the Player at 4.5 tiles/s, deals 12 damage on contact and disappears,
## or expires after 5.0 seconds.

signal hit_player(target: Node, damage: int)
signal expired(spirit: Node)

const GROUP_NAME: StringName = &"crypt_spirits"
const SPEED_CELLS_PER_SEC: float = 4.5
const LIFETIME_SECONDS: float = 5.0
const BASE_DAMAGE: int = 12
const HIT_RADIUS_PX: float = float(DungeonGrid.CELL_SIZE) * 0.45

const CORE_COLOR := Color(0.62, 0.92, 1.0, 0.96)
const CLOAK_COLOR := Color(0.24, 0.18, 0.48, 0.88)
const GLOW_COLOR := Color(0.28, 0.58, 0.96, 0.36)
const TRAIL_COLOR := Color(0.36, 0.54, 0.92, 0.50)

var grid: DungeonGrid = null
var cell: Vector2i = Vector2i.ZERO
var owner_boss: Node = null
var damage: int = BASE_DAMAGE
var speed_px_per_sec: float = SPEED_CELLS_PER_SEC * float(DungeonGrid.CELL_SIZE)
var lifetime_remaining: float = LIFETIME_SECONDS

var _player: Node = null
var _combat_manager: Node = null
var _active: bool = false
var _has_dealt_damage: bool = false
var _fixed_tick_managed: bool = false
var _velocity_dir: Vector2 = Vector2.DOWN
var _trail_points: Array[Vector2] = []
var _visual_time: float = 0.0
var _summon_vfx_timer: float = 0.35


func setup(
	new_grid: DungeonGrid,
	spawn_cell: Vector2i,
	new_owner: Node,
	new_player: Node,
	new_combat_manager: Node = null,
	new_damage: int = BASE_DAMAGE
) -> Dictionary:
	if new_grid == null:
		return {"ok": false, "error": "grid is null"}
	if not new_grid.in_bounds(spawn_cell):
		return {"ok": false, "error": "spawn_cell out of bounds"}
	if new_damage <= 0:
		return {"ok": false, "error": "damage must be positive"}

	grid = new_grid
	cell = spawn_cell
	owner_boss = new_owner
	_player = new_player
	_combat_manager = new_combat_manager
	damage = new_damage
	speed_px_per_sec = SPEED_CELLS_PER_SEC * float(DungeonGrid.CELL_SIZE)
	lifetime_remaining = LIFETIME_SECONDS
	position = grid.cell_center(cell)
	_active = true
	_has_dealt_damage = false
	_trail_points.clear()
	_visual_time = 0.0
	_summon_vfx_timer = 0.35
	queue_redraw()
	return {"ok": true, "error": ""}


func _enter_tree() -> void:
	add_to_group(GROUP_NAME)


func _exit_tree() -> void:
	remove_from_group(GROUP_NAME)


func set_fixed_tick_managed(enabled: bool) -> void:
	_fixed_tick_managed = enabled


func is_active() -> bool:
	return _active


## Required by CombatManager.resolve_attack() so Spirit contact is never rejected as out-of-range.
func is_alive() -> bool:
	return _active


func is_attack_target_in_range(target: Node) -> bool:
	return _active and target != null and is_instance_valid(target)


func get_cell() -> Vector2i:
	return cell


func get_lifetime_remaining() -> float:
	return lifetime_remaining


func get_velocity_dir() -> Vector2:
	return _velocity_dir


func _process(delta: float) -> void:
	if not _fixed_tick_managed:
		step_tick(delta)


func step_tick(delta: float) -> void:
	if not _active or delta <= 0.0 or grid == null:
		return

	_visual_time += delta
	if _summon_vfx_timer > 0.0:
		_summon_vfx_timer = maxf(_summon_vfx_timer - delta, 0.0)

	lifetime_remaining = maxf(lifetime_remaining - delta, 0.0)
	if lifetime_remaining <= 0.0001:
		_despawn()
		return

	if _player != null and is_instance_valid(_player):
		if not _player.has_method("is_alive") or bool(_player.is_alive()):
			var target_pos: Vector2 = _read_player_position()
			var to_player: Vector2 = target_pos - position
			if to_player.length() <= HIT_RADIUS_PX:
				_resolve_player_contact()
				return

			if not to_player.is_zero_approx():
				_velocity_dir = to_player.normalized()
				var step_dist: float = minf(speed_px_per_sec * delta, to_player.length())
				var next_pos: Vector2 = _move_without_bounce(position, _velocity_dir * step_dist)
				_trail_points.append(position)
				if _trail_points.size() > 7:
					_trail_points.pop_front()
				position = next_pos
				cell = _position_to_cell(position)

			if position.distance_to(target_pos) <= HIT_RADIUS_PX:
				_resolve_player_contact()
				return

	queue_redraw()


## Moves toward the player without bouncing off walls. If a wall blocks the direct
## step, slides along the open axis (X or Y) so the Spirit never gets stuck.
func _move_without_bounce(origin: Vector2, delta_vec: Vector2) -> Vector2:
	var candidate := origin + delta_vec
	var cand_cell := _position_to_cell(candidate)
	if grid.in_bounds(cand_cell) and grid.is_walkable(cand_cell):
		return candidate

	var slide_x := origin + Vector2(delta_vec.x, 0.0)
	var cell_x := _position_to_cell(slide_x)
	if absf(delta_vec.x) > 0.0001 and grid.in_bounds(cell_x) and grid.is_walkable(cell_x):
		return slide_x

	var slide_y := origin + Vector2(0.0, delta_vec.y)
	var cell_y := _position_to_cell(slide_y)
	if absf(delta_vec.y) > 0.0001 and grid.in_bounds(cell_y) and grid.is_walkable(cell_y):
		return slide_y

	# All movement candidates are blocked: stay safely in place rather than clipping through walls/pillars.
	return origin


func _resolve_player_contact() -> void:
	if not _active or _has_dealt_damage:
		return
	_has_dealt_damage = true
	var res: Dictionary = {}
	if _combat_manager != null and is_instance_valid(_combat_manager) and _combat_manager.has_method("resolve_attack"):
		res = _combat_manager.resolve_attack(self, _player, damage)
	elif _player.has_method("take_damage"):
		res = _player.take_damage(damage, self)
	if res.get("ok", false):
		hit_player.emit(_player, int(res.get("damage", damage)))
	_despawn()


func _despawn() -> void:
	if not _active:
		return
	_active = false
	expired.emit(self)
	if is_inside_tree():
		queue_free()


func _read_player_position() -> Vector2:
	if _player is Node2D:
		return (_player as Node2D).position
	if _player.has_method("get_cell"):
		return grid.cell_center(_player.get_cell())
	return position


func _position_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(
		floori(pos.x / float(DungeonGrid.CELL_SIZE)),
		floori(pos.y / float(DungeonGrid.CELL_SIZE))
	)


func _draw() -> void:
	if not _active:
		return
	var fade := clampf(lifetime_remaining / 0.45, 0.2, 1.0)
	var bob := sin(_visual_time * 9.0) * 2.0

	# Summoning circle / soul gathering ring on initial spawn
	if _summon_vfx_timer > 0.0:
		var t := _summon_vfx_timer / 0.35
		draw_arc(Vector2.ZERO, 14.0 * (1.2 - t * 0.4), 0.0, TAU, 18, Color(CORE_COLOR, 0.7 * t), 1.5)

	# Spectral flight trail
	for i in _trail_points.size():
		var local_pt := _trail_points[i] - position
		var ratio := float(i + 1) / float(_trail_points.size() + 1)
		draw_circle(local_pt, 2.0 + 3.2 * ratio, Color(TRAIL_COLOR.r, TRAIL_COLOR.g, TRAIL_COLOR.b, ratio * 0.42 * fade))

	# Outer spectral glow
	var center := Vector2(0.0, bob)
	draw_circle(center, 10.0, Color(GLOW_COLOR.r, GLOW_COLOR.g, GLOW_COLOR.b, GLOW_COLOR.a * fade))

	# Hooded spectral wisp silhouette
	var tail_dir := -_velocity_dir.normalized() if not _velocity_dir.is_zero_approx() else Vector2.UP
	var perp := Vector2(-tail_dir.y, tail_dir.x)
	var cloak := PackedVector2Array([
		center + _velocity_dir * 6.5,
		center + perp * 5.2,
		center + tail_dir * 8.5 + perp * 2.5,
		center + tail_dir * 6.5,
		center + tail_dir * 8.5 - perp * 2.5,
		center - perp * 5.2,
	])
	draw_colored_polygon(cloak, Color(CLOAK_COLOR.r, CLOAK_COLOR.g, CLOAK_COLOR.b, CLOAK_COLOR.a * fade))
	draw_circle(center, 4.8, Color(CORE_COLOR.r, CORE_COLOR.g, CORE_COLOR.b, CORE_COLOR.a * fade))
	# Glowing eyes
	draw_circle(center + Vector2(-1.6, -0.8), 1.1, Color(0.06, 0.05, 0.16, fade))
	draw_circle(center + Vector2(1.6, -0.8), 1.1, Color(0.06, 0.05, 0.16, fade))
