class_name Projectile
extends Node2D
## 8-directional grid-aware projectile with sub-stepping to prevent tunneling.

signal hit_target(target: Node, result: Dictionary)
signal hit_obstacle(cell: Vector2i)
signal expired()

const GROUP_NAME: StringName = &"projectiles"

const SPEED_CELLS_PER_SEC: float = 15.0
const SPEED: float = SPEED_CELLS_PER_SEC * DungeonGrid.CELL_SIZE
const MAX_SUBSTEP_PX: float = 0.25 * DungeonGrid.CELL_SIZE
const BODY_COLOR := Color("#88c0d0")
const ENEMY_BODY_COLOR := Color("#ff6b6b")
const RADIUS: float = 5.0
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")

var owner_actor: Node = null
var direction: Vector2i = Vector2i.ZERO
var velocity_dir: Vector2 = Vector2.ZERO
var speed: float = SPEED
var max_range_cells: float = 8.0
var max_range_px: float = 8.0 * DungeonGrid.CELL_SIZE
var traveled_px: float = 0.0
var damage: int = 10
var cell: Vector2i = Vector2i.ZERO
var grid: DungeonGrid = null

var _combat_manager: Node = null
var _target_provider: Callable = Callable()
var _cell_passable_checker: Callable = Callable()
var _combat_boundary_checker: Callable = Callable()
var _origin_cell: Vector2i = Vector2i.ZERO
var _active: bool = false
var _sprite_sheet: Texture2D = null
var _fixed_tick_managed: bool = false
var is_enemy_projectile: bool = false


## Initializes the projectile at owner_actor's cell along an 8-directional step
## or an arbitrary normalized Vector2 flight vector.
## Returns {"ok": bool, "error": String}.
func setup(
	new_owner: Node,
	dir: Variant,
	new_grid: DungeonGrid,
	combat_manager: Node = null,
	dmg: int = 10,
	range_cells: float = 8.0,
	target_provider: Callable = Callable(),
	passable_checker: Callable = Callable(),
	combat_boundary_checker: Callable = Callable()
) -> Dictionary:
	if new_grid == null:
		return {"ok": false, "error": "grid is null"}
	if dmg <= 0:
		return {"ok": false, "error": "damage must be positive"}
	if range_cells <= 0.0:
		return {"ok": false, "error": "range_cells must be positive"}

	if dir is Vector2i:
		var step_dir := dir as Vector2i
		if step_dir == Vector2i.ZERO or absi(step_dir.x) > 1 or absi(step_dir.y) > 1:
			return {"ok": false, "error": "direction must be a non-zero 8-directional step"}
		direction = step_dir
		velocity_dir = Vector2(step_dir).normalized()
	elif dir is Vector2:
		var vec_dir := dir as Vector2
		if vec_dir.is_zero_approx():
			return {"ok": false, "error": "direction must be non-zero"}
		velocity_dir = vec_dir.normalized()
		direction = _snap_vector_to_8dir(velocity_dir)
	else:
		return {"ok": false, "error": "direction must be Vector2i or Vector2"}

	owner_actor = new_owner
	grid = new_grid
	_combat_manager = combat_manager
	damage = dmg
	max_range_cells = range_cells
	max_range_px = range_cells * float(DungeonGrid.CELL_SIZE)
	traveled_px = 0.0
	_target_provider = target_provider
	_cell_passable_checker = passable_checker
	_combat_boundary_checker = combat_boundary_checker

	if new_owner != null and new_owner.has_method("get_cell"):
		cell = new_owner.get_cell()
	elif new_owner != null and "cell" in new_owner:
		cell = new_owner.get("cell")
	else:
		cell = new_grid.start_cell

	_origin_cell = cell
	position = new_grid.cell_center(cell)
	_active = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite_sheet = Atlas.get_texture()
	queue_redraw()
	return {"ok": true, "error": ""}


func is_active() -> bool:
	return _active


func is_alive() -> bool:
	# An in-flight shot stays live after its owner dies or is freed.
	return _active


func get_cell() -> Vector2i:
	return cell


func get_origin_cell() -> Vector2i:
	return _origin_cell


func get_attack_damage() -> int:
	return damage


func get_attack_range() -> int:
	return 1


func _process(delta: float) -> void:
	# Preserve direct-characterization behavior outside Main fixed-tick mode.
	if not _fixed_tick_managed:
		if _active:
			advance(delta)


func _enter_tree() -> void:
	add_to_group(GROUP_NAME)


func _exit_tree() -> void:
	remove_from_group(GROUP_NAME)


func step_tick(delta: float) -> void:
	_fixed_tick_managed = true
	if _active:
		advance(delta)


func set_fixed_tick_managed(enabled: bool) -> void:
	_fixed_tick_managed = enabled


func set_combat_boundary_checker(checker: Callable) -> void:
	_combat_boundary_checker = checker


## Advances the projectile using sub-steps <= 0.25 * CELL_SIZE so high speeds
## or large delta values cannot tunnel through 1-tile walls, doors, or targets.
func advance(delta: float) -> void:
	if not _active or delta <= 0.0 or grid == null:
		return

	var remaining_range := maxf(max_range_px - traveled_px, 0.0)
	var remaining := minf(speed * delta, remaining_range)
	var start_cell := cell

	while remaining > 0.0 and _active:
		var step := minf(remaining, MAX_SUBSTEP_PX)
		var prev_cell := cell
		position += velocity_dir * step
		traveled_px += step
		remaining -= step

		var next_cell := _position_to_cell(position)
		if next_cell != prev_cell:
			if next_cell.x != prev_cell.x and next_cell.y != prev_cell.y:
				var side_x := Vector2i(next_cell.x, prev_cell.y)
				var side_y := Vector2i(prev_cell.x, next_cell.y)
				if (
					not _is_combat_boundary_passable(_origin_cell, side_x)
					or not _is_combat_boundary_passable(_origin_cell, side_y)
					or _is_static_obstacle(side_x)
					or _is_static_obstacle(side_y)
				):
					hit_obstacle.emit(next_cell)
					_despawn()
					return
			cell = next_cell

		if cell != prev_cell and not _is_combat_boundary_passable(_origin_cell, cell):
			hit_obstacle.emit(cell)
			_despawn()
			return

		if cell != start_cell:
			var target: Node = _find_target_at_cell(cell)
			if target != null:
				_resolve_hit(target)
				_despawn()
				return

		if cell != prev_cell and not _is_cell_passable(cell):
			hit_obstacle.emit(cell)
			_despawn()
			return

	if _active and traveled_px >= max_range_px - 0.0001:
		expired.emit()
		_despawn()


func _position_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(
		floori(pos.x / float(DungeonGrid.CELL_SIZE)),
		floori(pos.y / float(DungeonGrid.CELL_SIZE))
	)


static func _snap_vector_to_8dir(delta: Vector2) -> Vector2i:
	if delta.is_zero_approx():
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


func _is_cell_passable(target_cell: Vector2i) -> bool:
	if _cell_passable_checker.is_valid():
		return bool(_cell_passable_checker.call(target_cell))
	return grid != null and grid.is_walkable(target_cell)


func _is_combat_boundary_passable(origin_cell: Vector2i, target_cell: Vector2i) -> bool:
	if _combat_boundary_checker.is_valid():
		return bool(_combat_boundary_checker.call(origin_cell, target_cell))
	return true


func _is_static_obstacle(target_cell: Vector2i) -> bool:
	if _is_cell_passable(target_cell):
		return false
	return _find_target_at_cell(target_cell) == null


func _find_target_at_cell(target_cell: Vector2i) -> Node:
	if not _is_combat_boundary_passable(_origin_cell, target_cell):
		return null
	if not _target_provider.is_valid():
		return null
	var candidate: Variant = _target_provider.call(target_cell)
	if candidate == null or not (candidate is Node):
		return null
	var target := candidate as Node
	if not is_instance_valid(target) or (is_instance_valid(owner_actor) and target == owner_actor):
		return null
	if target.has_method("is_alive") and not bool(target.is_alive()):
		return null
	if not target.has_method("take_damage"):
		return null
	return target


func _resolve_hit(target: Node) -> void:
	var result: Dictionary = {}
	if is_instance_valid(_combat_manager) and _combat_manager.has_method("resolve_attack"):
		result = _combat_manager.resolve_attack(self, target, damage)
	else:
		var source := owner_actor if is_instance_valid(owner_actor) else null
		result = target.take_damage(damage, source)
	hit_target.emit(target, result)


func _despawn() -> void:
	if not _active:
		return
	_active = false
	if is_inside_tree():
		queue_free()


func _get_sprite_rotation() -> float:
	return velocity_dir.angle() + PI * 0.5


func _draw() -> void:
	if not _active:
		return
	if is_enemy_projectile:
		draw_circle(Vector2.ZERO, RADIUS + 1.5, ENEMY_BODY_COLOR)
		draw_circle(Vector2.ZERO, RADIUS * 0.55, Color("#ffd166"))
		return
	if _sprite_sheet != null:
		var region := Atlas.WEAPON_ARROW
		var draw_size := region.size * 1.15
		var rect := Rect2(-draw_size * 0.5, draw_size)
		draw_set_transform(Vector2.ZERO, _get_sprite_rotation(), Vector2.ONE)
		draw_texture_rect_region(_sprite_sheet, rect, region)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_circle(Vector2.ZERO, RADIUS, BODY_COLOR)
