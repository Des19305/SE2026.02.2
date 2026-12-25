class_name Projectile
extends Node2D
## Grid-aware projectile with sub-stepping to prevent tunneling.

signal hit_target(target: Node, result: Dictionary)
signal hit_obstacle(cell: Vector2i)
signal bounced(wall_cell: Vector2i, new_velocity_dir: Vector2)
signal expired()
signal detonated(impact_cell: Vector2i)

const GROUP_NAME: StringName = &"projectiles"
const CORNER_EPSILON_PX: float = 0.001
const MAX_SUBSTEP_PX: float = 0.25 * DungeonGrid.CELL_SIZE
const CombatVfxScript := preload("res://scripts/visuals/combat_vfx.gd")

const SPEED_CELLS_PER_SEC: float = 15.0
const SPEED: float = SPEED_CELLS_PER_SEC * DungeonGrid.CELL_SIZE
const BODY_COLOR := Color("#88c0d0")
const ENEMY_BODY_COLOR := Color("#ff6b6b")
const ARROW_TRAIL_COLOR := Color("#d8eef8")
const EXPLOSIVE_ARROW_TRAIL_COLOR := Color("#ffaa5c")
const ARROW_TRAIL_START_OFFSET_PX: float = 5.0
const ARROW_TRAIL_LENGTH_PX: float = 12.0
const ARROW_TRAIL_OUTER_ALPHA: float = 0.14
const ARROW_TRAIL_INNER_ALPHA: float = 0.28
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
var explosion_radius_cells := 0.0
var pierce_count: int = 0
var bounce_count: int = 0
## Optional bounded range extension granted when a projectile bounces off a wall.
var post_bounce_bonus_range_cells: float = 0.0
## Set by the shooter after setup (Poison Arrows boon).
var poisonous: bool = false
## Optional Burn effect applied on hit (e.g. Infernal Overlord Phase 2).
var burn_duration: float = 0.0
var burn_damage: int = 0
var burn_tick_interval: float = 0.25
var cell: Vector2i = Vector2i.ZERO
var grid: DungeonGrid = null

var _combat_manager: Node = null
var _target_provider: Callable = Callable()
var _cell_passable_checker: Callable = Callable()
var _combat_boundary_checker: Callable = Callable()
var _origin_cell: Vector2i = Vector2i.ZERO
var _ray: Vector2 = Vector2.ZERO
var _active: bool = false
var _sprite_sheet: Texture2D = null
var _fixed_tick_managed: bool = false
var is_enemy_projectile: bool = false
var vfx_style: StringName = &"arrow"
var _hit_target_ids: Dictionary = {}
var _left_start_cell: bool = false
var _has_detonated: bool = false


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
	combat_boundary_checker: Callable = Callable(),
	new_pierce_count: int = 0,
	new_bounce_count: int = 0,
	aim_offset: Vector2i = Vector2i.ZERO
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

	_ray = Vector2(dir) if aim_offset == Vector2i.ZERO else Vector2(aim_offset)
	velocity_dir = _ray.normalized()
	owner_actor = new_owner
	grid = new_grid
	_combat_manager = combat_manager
	damage = dmg
	pierce_count = maxi(new_pierce_count, 0)
	bounce_count = maxi(new_bounce_count, 0)
	post_bounce_bonus_range_cells = 0.0
	poisonous = false
	burn_duration = 0.0
	burn_damage = 0
	burn_tick_interval = 0.25
	max_range_cells = range_cells
	max_range_px = range_cells * float(DungeonGrid.CELL_SIZE)
	traveled_px = 0.0
	_target_provider = target_provider
	_cell_passable_checker = passable_checker
	_combat_boundary_checker = combat_boundary_checker
	_hit_target_ids.clear()

	if new_owner != null and new_owner.has_method("get_cell"):
		cell = new_owner.get_cell()
	elif new_owner != null and "cell" in new_owner:
		cell = new_owner.get("cell")
	else:
		cell = new_grid.start_cell

	_origin_cell = cell
	_left_start_cell = false
	_has_detonated = false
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
	return ceili(explosion_radius_cells * 2.0) if explosion_radius_cells > 0.0 else 1


## Returns all grid cells occupied by [param target] (supports scaled multi-cell bosses).
static func target_cells(target: Node) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if target == null or not is_instance_valid(target):
		return cells
	if target.has_method("get_occupied_cells"):
		var occupied: Variant = target.call("get_occupied_cells")
		if occupied is Array:
			for c in occupied:
				if c is Vector2i and not cells.has(c):
					cells.append(c)
	elif target.has_method("get_hurtbox_cells"):
		var hurtbox: Variant = target.call("get_hurtbox_cells")
		if hurtbox is Array:
			for c in hurtbox:
				if c is Vector2i and not cells.has(c):
					cells.append(c)
	elif "occupied_cells" in target:
		var raw: Variant = target.get("occupied_cells")
		if raw is Array:
			for c in raw:
				if c is Vector2i and not cells.has(c):
					cells.append(c)
	if cells.is_empty():
		var single := Vector2i(-1, -1)
		if target.has_method("get_cell"):
			var val: Variant = target.get_cell()
			if val is Vector2i:
				single = val
		elif "cell" in target:
			var prop: Variant = target.get("cell")
			if prop is Vector2i:
				single = prop
		if single != Vector2i(-1, -1):
			cells.append(single)
	return cells


## Allows CombatManager range checks to honor multi-cell hurtboxes and validated AoE blasts.
func is_attack_target_in_range(target: Node) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if explosion_radius_cells > 0.0:
		return true
	var max_range := get_attack_range()
	for target_cell in target_cells(target):
		var dist := absi(cell.x - target_cell.x) + absi(cell.y - target_cell.y)
		if dist <= max_range:
			return true
	return false


func get_flight_direction() -> Vector2:
	return velocity_dir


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


## Finds the next grid crossing from the origin cell's center without dividing
## by a zero component. Equal crossing distances enter a diagonal tile.
static func next_ray_cell(origin: Vector2i, current: Vector2i, ray: Vector2) -> Vector2i:
	var offset := current - origin
	var x_crossing := (2 * absi(offset.x) + 1) * absf(ray.y)
	var y_crossing := (2 * absi(offset.y) + 1) * absf(ray.x)
	return current + Vector2i(
		int(signf(ray.x)) if x_crossing <= y_crossing else 0,
		int(signf(ray.y)) if y_crossing <= x_crossing else 0
	)


func advance(delta: float) -> void:
	if not _active or delta <= 0.0 or grid == null:
		return

	var remaining_range := maxf(max_range_px - traveled_px, 0.0)
	var remaining := minf(speed * delta, remaining_range)

	while remaining > 0.0 and _active:
		var step := minf(remaining, MAX_SUBSTEP_PX)
		var prev_cell := cell
		var next_pos := position + velocity_dir * step
		traveled_px += step
		remaining -= step

		var next_cell := _position_to_cell(next_pos)
		if next_cell != prev_cell:
			var resolved := _handle_cell_transition(prev_cell, next_cell, next_pos)
			if not bool(resolved.get("ok", false)):
				return
			next_pos = resolved["pos"]
			next_cell = _position_to_cell(next_pos)

		position = next_pos
		cell = next_cell
		if cell != _origin_cell:
			_left_start_cell = true

		if _left_start_cell:
			var target: Node = _find_target_at_cell(cell)
			if target != null:
				_hit_target_ids[target.get_instance_id()] = true
				if explosion_radius_cells > 0.0:
					_emit_detonation_once(cell)
					_despawn()
					return
				_resolve_hit(target)
				if pierce_count > 0:
					pierce_count -= 1
				else:
					_despawn()
					return

	if _active and traveled_px >= max_range_px - 0.0001:
		expired.emit()
		if explosion_radius_cells > 0.0:
			_emit_detonation_once(cell)
		_despawn()


func _handle_cell_transition(prev_cell: Vector2i, next_cell: Vector2i, next_pos: Vector2) -> Dictionary:
	if next_cell.x != prev_cell.x and next_cell.y != prev_cell.y:
		# Both boundaries were crossed in one sub-step. Unless the shot passes
		# exactly through the corner, it enters one side tile first: only that
		# tile can block it, the other side tile is never entered.
		var edge_x := float(maxi(prev_cell.x, next_cell.x) * DungeonGrid.CELL_SIZE)
		var edge_y := float(maxi(prev_cell.y, next_cell.y) * DungeonGrid.CELL_SIZE)
		var t_x := absf(edge_x - position.x) / maxf(absf(velocity_dir.x), 0.000001)
		var t_y := absf(edge_y - position.y) / maxf(absf(velocity_dir.y), 0.000001)
		if absf(t_x - t_y) > CORNER_EPSILON_PX:
			var side := Vector2i(next_cell.x, prev_cell.y) if t_x < t_y else Vector2i(prev_cell.x, next_cell.y)
			var first := _straight_transition(prev_cell, side, next_pos)
			if not bool(first.get("ok", false)) or bool(first.get("bounced", false)):
				return first
			return _straight_transition(side, next_cell, next_pos)
		return _corner_transition(prev_cell, next_cell, next_pos)
	return _straight_transition(prev_cell, next_cell, next_pos)


## The shot passes exactly through a tile corner: both side tiles can block it.
func _corner_transition(prev_cell: Vector2i, next_cell: Vector2i, next_pos: Vector2) -> Dictionary:
	var reflected_pos := next_pos
	var boundary_passable := _is_combat_boundary_passable(_origin_cell, next_cell)
	var side_x := Vector2i(next_cell.x, prev_cell.y)
	var side_y := Vector2i(prev_cell.x, next_cell.y)
	var boundary_x := _is_combat_boundary_passable(_origin_cell, side_x)
	var boundary_y := _is_combat_boundary_passable(_origin_cell, side_y)
	if not boundary_x or not boundary_y:
		# Report the side cell that actually blocked the diagonal step.
		_hit_blocker(side_x if not boundary_x else side_y, next_pos)
		return {"ok": false}
	var block_x := _is_static_obstacle(side_x)
	var block_y := _is_static_obstacle(side_y)
	if block_x or block_y:
		var can_bounce := (
			bounce_count > 0
			and boundary_passable
			and (not block_x or _is_bounceable_wall(side_x))
			and (not block_y or _is_bounceable_wall(side_y))
		)
		if can_bounce:
			if block_x:
				velocity_dir.x = -velocity_dir.x
				reflected_pos.x = _reflect_coord_in_cell(next_pos.x, prev_cell.x, next_cell.x)
			if block_y:
				velocity_dir.y = -velocity_dir.y
				reflected_pos.y = _reflect_coord_in_cell(next_pos.y, prev_cell.y, next_cell.y)
			# A corner reports a single impact. If both sides block, X wins the tie.
			_commit_bounce(side_x if block_x else side_y)
			return {"ok": true, "pos": reflected_pos, "bounced": true}
		_hit_blocker(side_x if block_x else side_y, next_pos)
		return {"ok": false}
	return _straight_transition(prev_cell, next_cell, next_pos, false)


## Moves into a neighbouring tile across one boundary (or a corner whose side
## tiles were already checked).
func _straight_transition(
	prev_cell: Vector2i, next_cell: Vector2i, next_pos: Vector2, _unused: bool = true
) -> Dictionary:
	var reflected_pos := next_pos
	var boundary_passable := _is_combat_boundary_passable(_origin_cell, next_cell)
	if not boundary_passable or _is_static_obstacle(next_cell):
		if boundary_passable and bounce_count > 0 and _is_bounceable_wall(next_cell):
			if next_cell.x != prev_cell.x:
				velocity_dir.x = -velocity_dir.x
				reflected_pos.x = _reflect_coord_in_cell(next_pos.x, prev_cell.x, next_cell.x)
			if next_cell.y != prev_cell.y:
				velocity_dir.y = -velocity_dir.y
				reflected_pos.y = _reflect_coord_in_cell(next_pos.y, prev_cell.y, next_cell.y)
			_commit_bounce(next_cell)
			return {"ok": true, "pos": reflected_pos, "bounced": true}
		if explosion_radius_cells <= 0.0:
			position = next_pos
			cell = next_cell
		_hit_blocker(next_cell, next_pos)
		return {"ok": false}
	return {"ok": true, "pos": next_pos}


func _emit_detonation_once(impact_cell: Vector2i) -> void:
	if _has_detonated:
		return
	_has_detonated = true
	detonated.emit(impact_cell)


func _hit_blocker(hit_cell: Vector2i, impact_position: Vector2) -> void:
	if explosion_radius_cells > 0.0:
		# Detonate from the last passable cell, on the near side of the wall.
		_emit_detonation_once(hit_cell)
	else:
		hit_obstacle.emit(hit_cell)
		var parent_node := get_parent()
		var world_impact := (parent_node as Node2D).to_global(impact_position) if parent_node is Node2D else impact_position
		_spawn_impact(world_impact)
	_despawn()


func _commit_bounce(wall_cell: Vector2i) -> void:
	bounce_count -= 1
	if post_bounce_bonus_range_cells > 0.0:
		max_range_px += post_bounce_bonus_range_cells * float(DungeonGrid.CELL_SIZE)
	# A ricochet still strikes the tile it bounces off (crates take the hit).
	hit_obstacle.emit(wall_cell)
	direction = _snap_vector_to_8dir(velocity_dir)
	if vfx_style == &"soul_fire":
		CombatVfxScript.spawn(get_parent(), &"boss_impact", global_position, velocity_dir)
	queue_redraw()
	bounced.emit(wall_cell, velocity_dir)


func _reflect_coord_in_cell(coord: float, prev_idx: int, next_idx: int) -> float:
	var wall_edge: float = float(maxi(prev_idx, next_idx) * DungeonGrid.CELL_SIZE)
	var reflected: float = 2.0 * wall_edge - coord
	var min_in_cell: float = float(prev_idx * DungeonGrid.CELL_SIZE) + 0.001
	var max_in_cell: float = float((prev_idx + 1) * DungeonGrid.CELL_SIZE) - 0.001
	return clampf(reflected, min_in_cell, max_in_cell)


func _is_bounceable_wall(target_cell: Vector2i) -> bool:
	if grid == null or not grid.in_bounds(target_cell):
		return false
	if grid.is_cell_locked(target_cell):
		return false
	if owner_actor != null and is_instance_valid(owner_actor) and "_locked_doors" in owner_actor:
		var owner_locked: Variant = owner_actor.get("_locked_doors")
		if owner_locked is Dictionary and (owner_locked as Dictionary).has(target_cell):
			return false
	return not grid.is_floor(target_cell)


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
	if not grid.is_walkable(target_cell):
		return true
	if _is_cell_passable(target_cell):
		return false
	return _find_target_at_cell(target_cell, false) == null


func _find_target_at_cell(target_cell: Vector2i, skip_already_hit: bool = true) -> Node:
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
	if skip_already_hit and _hit_target_ids.has(target.get_instance_id()):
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
	if result.get("ok", false):
		if burn_duration > 0.0 and burn_damage > 0 and is_instance_valid(target) and target.has_method("apply_burn"):
			var burn_src: Node = owner_actor if (is_instance_valid(owner_actor) and (not owner_actor.has_method("is_alive") or owner_actor.is_alive())) else null
			target.apply_burn(burn_duration, burn_damage, burn_tick_interval, burn_src)
		var impact_position := global_position
		if target is Node2D and is_instance_valid(target):
			impact_position = (target as Node2D).global_position
		_spawn_impact(impact_position)
	hit_target.emit(target, result)


func _spawn_impact(world_position: Vector2) -> void:
	var effect_kind: StringName
	if is_enemy_projectile:
		effect_kind = &"acid_impact" if vfx_style == &"acid" else &"boss_impact"
	elif vfx_style == &"arrow" or vfx_style == &"blade_fan":
		effect_kind = &"impact"
	else:
		return
	CombatVfxScript.spawn(get_parent(), effect_kind, world_position, velocity_dir)


func _despawn() -> void:
	if not _active:
		return
	_active = false
	if is_inside_tree():
		queue_free()


func _get_sprite_rotation() -> float:
	return velocity_dir.angle() + PI * 0.5


func should_draw_arrow_trail() -> bool:
	if not _active or is_enemy_projectile or velocity_dir.is_zero_approx():
		return false
	if vfx_style == &"blade_fan":
		return false
	if explosion_radius_cells > 0.0 and vfx_style != &"explosive_arrow":
		return false
	return vfx_style == &"arrow" or vfx_style == &"explosive_arrow"


func get_arrow_trail_segment() -> Dictionary:
	if not should_draw_arrow_trail():
		return {}
	var tail := -velocity_dir.normalized()
	var start := tail * ARROW_TRAIL_START_OFFSET_PX
	var end := tail * (ARROW_TRAIL_START_OFFSET_PX + ARROW_TRAIL_LENGTH_PX)
	var trail_color := EXPLOSIVE_ARROW_TRAIL_COLOR if vfx_style == &"explosive_arrow" else ARROW_TRAIL_COLOR
	return {
		"start": start,
		"end": end,
		"color": trail_color,
		"outer_alpha": ARROW_TRAIL_OUTER_ALPHA,
		"inner_alpha": ARROW_TRAIL_INNER_ALPHA,
	}


func _draw() -> void:
	if not _active:
		return
	if is_enemy_projectile:
		var tail := -velocity_dir
		var perpendicular := Vector2(-tail.y, tail.x)
		var is_acid := vfx_style == &"acid"
		var is_soul_fire := vfx_style == &"soul_fire"
		var is_infernal_fire := vfx_style == &"infernal_fire"
		var body_color := Color("#a5e65a") if is_acid else (Color("#5ec8ff") if is_soul_fire else (Color("#ff6a1a") if is_infernal_fire else Color("#f0c674")))
		var glow_color := Color("#d8ff87") if is_acid else (Color("#c4f1ff") if is_soul_fire else (Color("#ffe066") if is_infernal_fire else Color("#fff1a8")))
		draw_line(tail * 2.0, tail * 12.0, Color(body_color, 0.22), 6.0)
		draw_line(tail * 2.0, tail * 10.0, Color(body_color, 0.68), 2.5)
		if is_acid:
			draw_colored_polygon(
				PackedVector2Array([
					velocity_dir * 6.5,
					velocity_dir * 1.0 + perpendicular * 3.2,
					-tail * 3.5,
					velocity_dir * 1.0 - perpendicular * 3.2,
				]),
				body_color
			)
			draw_circle(-tail * 0.5, 1.5, glow_color)
		else:
			draw_circle(Vector2.ZERO, RADIUS + 1.0, Color(body_color, 0.45))
			draw_colored_polygon(
				PackedVector2Array([
					velocity_dir * 5.0,
					perpendicular * 3.0,
					-tail * 5.0,
					-perpendicular * 3.0,
				]),
				body_color
			)
			draw_circle(Vector2.ZERO, 2.0, glow_color)
		return
	if vfx_style == &"blade_fan":
		var perp := Vector2(-velocity_dir.y, velocity_dir.x)
		var arc := PackedVector2Array([
			velocity_dir * 7.0,
			velocity_dir * 2.0 + perp * 6.0,
			-velocity_dir * 2.0 + perp * 4.0,
			-velocity_dir * 1.0,
			-velocity_dir * 2.0 - perp * 4.0,
			velocity_dir * 2.0 - perp * 6.0,
		])
		draw_colored_polygon(arc, Color("#e8f4ff"))
		draw_polyline(arc, Color("#88c0d0"), 1.5, true)
		return
	var trail := get_arrow_trail_segment()
	if not trail.is_empty():
		var start_pt: Vector2 = trail["start"]
		var end_pt: Vector2 = trail["end"]
		var base_color: Color = trail["color"]
		draw_line(start_pt, end_pt, Color(base_color, ARROW_TRAIL_OUTER_ALPHA), 2.0)
		draw_line(start_pt, start_pt.lerp(end_pt, 0.7), Color(base_color, ARROW_TRAIL_INNER_ALPHA), 1.0)
	if _sprite_sheet != null:
		var use_flask_sprite := explosion_radius_cells > 0.0 and vfx_style != &"explosive_arrow"
		var region := Atlas.FLASK_BIG_YELLOW if use_flask_sprite else Atlas.WEAPON_ARROW
		var draw_size := region.size * 1.15
		var rect := Rect2(-draw_size * 0.5, draw_size)
		draw_set_transform(Vector2.ZERO, _get_sprite_rotation(), Vector2.ONE)
		draw_texture_rect_region(_sprite_sheet, rect, region)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if vfx_style == &"explosive_arrow":
			draw_circle(velocity_dir * 5.0, 3.2, Color(1.0, 0.5, 0.15, 0.9))
			draw_circle(velocity_dir * 5.0, 1.6, Color(1.0, 0.92, 0.55, 0.95))
	else:
		draw_circle(Vector2.ZERO, RADIUS, BODY_COLOR)
