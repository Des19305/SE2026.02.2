class_name Projectile
extends Node2D
## Grid-aware projectile that checks every tile boundary along its flight.

signal hit_target(target: Node, result: Dictionary)
signal hit_obstacle(cell: Vector2i)
signal expired()

const GROUP_NAME: StringName = &"projectiles"

const SPEED_CELLS_PER_SEC: float = 15.0
const SPEED: float = SPEED_CELLS_PER_SEC * DungeonGrid.CELL_SIZE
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
var _ray: Vector2i = Vector2i.ZERO
var _active: bool = false
var _sprite_sheet: Texture2D = null
var _fixed_tick_managed: bool = false
var is_enemy_projectile: bool = false


## Initializes the projectile at owner_actor's cell along an 8-directional vector.
## Returns {"ok": bool, "error": String}.
func setup(
	new_owner: Node,
	dir: Vector2i,
	new_grid: DungeonGrid,
	combat_manager: Node = null,
	dmg: int = 10,
	range_cells: float = 8.0,
	target_provider: Callable = Callable(),
	passable_checker: Callable = Callable(),
	combat_boundary_checker: Callable = Callable(),
	aim_offset: Vector2i = Vector2i.ZERO
) -> Dictionary:
	if new_grid == null:
		return {"ok": false, "error": "grid is null"}
	if dir == Vector2i.ZERO or absi(dir.x) > 1 or absi(dir.y) > 1:
		return {"ok": false, "error": "direction must be a non-zero 8-directional step"}
	if dmg <= 0:
		return {"ok": false, "error": "damage must be positive"}
	if range_cells <= 0.0:
		return {"ok": false, "error": "range_cells must be positive"}

	owner_actor = new_owner
	direction = dir
	_ray = dir if aim_offset == Vector2i.ZERO else aim_offset
	velocity_dir = Vector2(_ray).normalized()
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


## Returns the next tile of a ray from the center of origin. Compare the
## two crossing distances as integers so exact corners stay exact in all quadrants.
static func next_ray_cell(origin: Vector2i, current: Vector2i, ray: Vector2i) -> Vector2i:
	var offset := current - origin
	var x_crossing := (2 * absi(offset.x) + 1) * absi(ray.y)
	var y_crossing := (2 * absi(offset.y) + 1) * absi(ray.x)
	return current + Vector2i(
		signi(ray.x) if x_crossing <= y_crossing else 0,
		signi(ray.y) if y_crossing <= x_crossing else 0
	)


func advance(delta: float) -> void:
	if not _active or delta <= 0.0 or grid == null:
		return

	traveled_px = minf(traveled_px + speed * delta, max_range_px)
	position = grid.cell_center(_origin_cell) + velocity_dir * traveled_px
	while _active:
		var next_cell := next_ray_cell(_origin_cell, cell, _ray)
		var offset := next_cell - _origin_cell
		var crossing_px: float
		if next_cell.x != cell.x:
			crossing_px = (absi(offset.x) - 0.5) * DungeonGrid.CELL_SIZE / absf(velocity_dir.x)
		else:
			crossing_px = (absi(offset.y) - 0.5) * DungeonGrid.CELL_SIZE / absf(velocity_dir.y)
		if crossing_px > traveled_px:
			break
		if next_cell.x != cell.x and next_cell.y != cell.y:
			for side in [Vector2i(next_cell.x, cell.y), Vector2i(cell.x, next_cell.y)]:
				if not _is_combat_boundary_passable(_origin_cell, side) or _is_static_obstacle(side):
					hit_obstacle.emit(side)
					_despawn()
					return
		cell = next_cell
		if not _is_combat_boundary_passable(_origin_cell, cell) or not grid.is_walkable(cell):
			hit_obstacle.emit(cell)
			_despawn()
			return
		var target := _find_target_at_cell(cell)
		if target != null:
			_resolve_hit(target)
			_despawn()
			return
		if not _is_cell_passable(cell):
			hit_obstacle.emit(cell)
			_despawn()
			return

	if _active and traveled_px >= max_range_px - 0.0001:
		expired.emit()
		_despawn()


func _is_cell_passable(target_cell: Vector2i) -> bool:
	if _cell_passable_checker.is_valid():
		return bool(_cell_passable_checker.call(target_cell))
	return grid != null and grid.is_walkable(target_cell)


func _is_combat_boundary_passable(origin_cell: Vector2i, target_cell: Vector2i) -> bool:
	if _combat_boundary_checker.is_valid():
		return bool(_combat_boundary_checker.call(origin_cell, target_cell))
	return true


func _is_static_obstacle(target_cell: Vector2i) -> bool:
	if not grid.is_walkable(target_cell):
		return true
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
	if not is_instance_valid(target) or target == owner_actor:
		return null
	if target.has_method("is_alive") and not bool(target.is_alive()):
		return null
	if not target.has_method("take_damage"):
		return null
	return target


func _resolve_hit(target: Node) -> void:
	var result: Dictionary = {}
	if _combat_manager != null and _combat_manager.has_method("resolve_attack"):
		result = _combat_manager.resolve_attack(self, target, damage)
	else:
		result = target.take_damage(damage, owner_actor)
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
