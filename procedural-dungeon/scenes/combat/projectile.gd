class_name Projectile
extends Node2D
## 8-directional grid-aware projectile with sub-stepping to prevent tunneling.

signal hit_target(target: Node, result: Dictionary)
signal hit_obstacle(cell: Vector2i)
signal expired()

const SPEED_CELLS_PER_SEC: float = 15.0
const SPEED: float = SPEED_CELLS_PER_SEC * DungeonGrid.CELL_SIZE
const MAX_SUBSTEP_PX: float = 0.25 * DungeonGrid.CELL_SIZE
const BODY_COLOR := Color("#88c0d0")
const RADIUS: float = 5.0
const DungeonTilesetSpritesScript := preload("res://scripts/visuals/dungeon_tileset_sprites.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")

var _sprite_sheet: Texture2D = null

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
var _active: bool = false
var _sprite_texture: Texture2D = null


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
	passable_checker: Callable = Callable()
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
	velocity_dir = Vector2(dir).normalized()
	grid = new_grid
	_combat_manager = combat_manager
	damage = dmg
	max_range_cells = range_cells
	max_range_px = range_cells * float(DungeonGrid.CELL_SIZE)
	traveled_px = 0.0
	_target_provider = target_provider
	_cell_passable_checker = passable_checker

	if new_owner != null and new_owner.has_method("get_cell"):
		cell = new_owner.get_cell()
	elif new_owner != null and "cell" in new_owner:
		cell = new_owner.get("cell")
	else:
		cell = new_grid.start_cell

	position = new_grid.cell_center(cell)
	_active = true
	DungeonTilesetSpritesScript.apply_nearest_filter(self)
	_sprite_texture = DungeonTilesetSpritesScript.get_arrow_texture()
	_sprite_sheet = Atlas.get_texture()
	queue_redraw()
	return {"ok": true, "error": ""}


func is_active() -> bool:
	return _active


func is_alive() -> bool:
	if not _active:
		return false
	if owner_actor != null and owner_actor.has_method("is_alive"):
		return bool(owner_actor.is_alive())
	return true


func get_cell() -> Vector2i:
	return cell


func get_attack_damage() -> int:
	return damage


func get_attack_range() -> int:
	return 1


func _process(delta: float) -> void:
	if _active:
		advance(delta)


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
				if not _is_cell_passable(side_x) or not _is_cell_passable(side_y):
					hit_obstacle.emit(next_cell)
					_despawn()
					return
			cell = next_cell
			if not _is_cell_passable(cell):
				hit_obstacle.emit(cell)
				_despawn()
				return

		if cell != start_cell:
			var target: Node = _find_target_at_cell(cell)
			if target != null:
				_resolve_hit(target)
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


func _is_cell_passable(target_cell: Vector2i) -> bool:
	if _cell_passable_checker.is_valid():
		return bool(_cell_passable_checker.call(target_cell))
	return grid != null and grid.is_walkable(target_cell)


func _find_target_at_cell(target_cell: Vector2i) -> Node:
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


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite_sheet = Atlas.get_texture()
	DungeonTilesetSpritesScript.apply_nearest_filter(self)
	if _sprite_texture == null:
		_sprite_texture = DungeonTilesetSpritesScript.get_arrow_texture()


func _draw() -> void:
	if not _active:
		return
	if _sprite_sheet == null:
		_sprite_sheet = Atlas.get_texture()
	if _sprite_sheet != null:
		var region := Atlas.WEAPON_ARROW
		var draw_size := region.size * 1.15
		draw_set_transform(Vector2.ZERO, velocity_dir.angle() + PI * 0.5)
		draw_texture_rect_region(
			_sprite_sheet,
			Rect2(-draw_size * 0.5, draw_size),
			region
		)
		draw_set_transform(Vector2.ZERO, 0.0)
	elif _sprite_texture != null:
		var draw_size := _sprite_texture.get_size() * DungeonTilesetSpritesScript.PIXEL_SCALE
		var rect := Rect2(-draw_size * 0.5, draw_size)
		var angle := DungeonTilesetSpritesScript.arrow_rotation_for_direction(direction)
		draw_set_transform(Vector2.ZERO, angle, Vector2.ONE)
		draw_texture_rect(_sprite_texture, rect, false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_circle(Vector2.ZERO, RADIUS, BODY_COLOR)
