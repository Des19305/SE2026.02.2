class_name PoisonPool
extends Node2D

const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")

const DAMAGE_PER_SECOND: int = 7
const POOL_DURATION: float = 5.0
const GROUP_NAME: StringName = &"poison_pools"

var grid: DungeonGrid = null
var center_cell: Vector2i = Vector2i.ZERO
var player: Node = null
var source_id: String = ""
var _remaining: float = POOL_DURATION
var _inside: bool = false
var _damage_elapsed: float = 0.0
var _damage_multiplier: float = 1.0
var _fixed_tick_managed: bool = false
var _visual_time: float = 0.0


func setup(
	new_grid: DungeonGrid,
	new_center_cell: Vector2i,
	new_player: Node,
	new_source_id: String,
	damage_multiplier: float = 1.0
) -> Dictionary:
	if new_grid == null:
		return {"ok": false, "error": "grid is null"}
	if not new_grid.in_bounds(new_center_cell):
		return {"ok": false, "error": "center cell is out of bounds"}
	if not new_grid.is_walkable(new_center_cell):
		return {"ok": false, "error": "center cell is not walkable"}
	if new_player == null or not is_instance_valid(new_player):
		return {"ok": false, "error": "player is invalid"}
	if new_source_id.is_empty():
		return {"ok": false, "error": "source_id is empty"}

	grid = new_grid
	center_cell = new_center_cell
	player = new_player
	source_id = new_source_id
	_damage_multiplier = damage_multiplier
	position = grid.cell_center(center_cell)
	queue_redraw()
	return {"ok": true, "error": ""}


func _enter_tree() -> void:
	add_to_group(GROUP_NAME)


func _exit_tree() -> void:
	# Whatever removes the pool (expiry, reset, parent freed), never leave its slow behind.
	_clear_slow()


func _process(delta: float) -> void:
	_visual_time += HitstopControllerScript.visual_delta(delta)
	queue_redraw()
	# Preserve direct-characterization behavior outside Main fixed-tick mode.
	if not _fixed_tick_managed:
		_step(delta)


func step_tick(delta: float) -> void:
	_fixed_tick_managed = true
	_step(delta)


func set_fixed_tick_managed(enabled: bool) -> void:
	_fixed_tick_managed = enabled


func _step(delta: float) -> void:
	if grid == null or player == null or not is_instance_valid(player):
		_clear_slow()
		queue_free()
		return

	_remaining = maxf(_remaining - delta, 0.0)
	var player_cell: Vector2i = Vector2i.ZERO
	if player.has_method("get_cell"):
		var value: Variant = player.get_cell()
		if value is Vector2i:
			player_cell = value
	else:
		var prop: Variant = player.get("cell")
		if prop is Vector2i:
			player_cell = prop

	var is_inside: bool = (
		absi(player_cell.x - center_cell.x) <= 1
		and absi(player_cell.y - center_cell.y) <= 1
	)

	if is_inside and not _inside:
		_inside = true
		_damage_elapsed = 0.0
		if player.has_method("set_movement_speed_multiplier"):
			player.set_movement_speed_multiplier(source_id, 0.7)
	elif not is_inside and _inside:
		_inside = false
		_damage_elapsed = 0.0
		_clear_slow()

	if _inside:
		_damage_elapsed += delta
		if _damage_elapsed >= 1.0:
			_damage_elapsed = fmod(_damage_elapsed, 1.0)
			if player.has_method("take_damage"):
				var damage: int = int(floor(float(DAMAGE_PER_SECOND) * _damage_multiplier))
				player.take_damage(damage, self)

	if _remaining <= 0.0:
		_clear_slow()
		queue_free()


func _clear_slow() -> void:
	if player != null and is_instance_valid(player):
		if player.has_method("clear_movement_slow"):
			player.clear_movement_slow(source_id)


func clear_and_free() -> void:
	_clear_slow()
	queue_free()


## Cells of the 3x3 area that are actually walkable; walls and closed doors are skipped.
func get_visible_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if grid == null:
		return cells
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var cell := center_cell + Vector2i(dx, dy)
			if grid.is_walkable(cell):
				cells.append(cell)
	return cells


func _draw() -> void:
	var cell_size := float(DungeonGrid.CELL_SIZE)
	var fade := clampf(_remaining, 0.0, 1.0)
	for cell in get_visible_cells():
		var center := Vector2(cell - center_cell) * cell_size
		var points := PackedVector2Array()
		for i in 20:
			var angle := TAU * float(i) / 20.0
			var wobble := 0.88 + 0.08 * sin(float(i) * 2.1 + _visual_time * 2.0)
			var radius := cell_size * 0.53 * wobble
			points.append(center + Vector2(cos(angle) * radius, sin(angle) * radius * 0.86))
		draw_colored_polygon(points, Color(0.20, 0.58, 0.22, 0.67 * fade))
		draw_arc(center, cell_size * (0.36 + 0.025 * sin(_visual_time * 3.2)), 0.0, TAU, 24,
			Color(0.65, 0.94, 0.26, 0.82 * fade), 1.4, true)
		for bubble in 3:
			var phase := _visual_time * (1.3 + float(bubble) * 0.22) + float(cell.x * 11 + cell.y * 7 + bubble) * 1.7
			var bubble_center := center + Vector2(sin(phase) * cell_size * 0.3, cos(phase * 0.7) * cell_size * 0.2)
			var bubble_radius := 1.4 + (0.5 + 0.5 * sin(phase * 2.0)) * 1.4
			draw_circle(bubble_center, bubble_radius, Color(0.78, 1.0, 0.42, 0.8 * fade))
			draw_arc(bubble_center, bubble_radius, 0.0, TAU, 12, Color(0.9, 1.0, 0.67, fade), 0.8)
			var steam_height := fposmod(_visual_time * 11.0 + float(bubble * 9 + cell.x * 3 + cell.y), 13.0)
			var steam_center := bubble_center + Vector2(0.0, -steam_height)
			draw_circle(steam_center, 1.8 + steam_height * 0.07, Color(0.72, 0.94, 0.58, fade * (1.0 - steam_height / 15.0) * 0.36))
