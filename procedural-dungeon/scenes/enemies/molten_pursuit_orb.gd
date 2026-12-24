class_name MoltenPursuitOrb
extends Node2D
## Phase 2 Molten Pursuit homing fire orb spawned by Infernal Overlord.
## - Speed: 2.5 tiles/second, smooth steering toward player.
## - Lifetime: 6.0 seconds.
## - Does NOT disappear on wall collision.
## - Deals 20 direct damage + Burn (6 dmg / 0.25s for 3.0s) on player contact.
## - Leaves LavaZone hazards (3.0s independent lifetime, 4 dmg / 0.5s) while moving.
## - Multiple orbs may coexist.

const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")
const LavaZoneScript := preload("res://scenes/enemies/lava_zone.gd")

const GROUP_NAME: StringName = &"molten_pursuit_orbs"
const SPEED_TILES_PER_SEC: float = 2.5
const LIFETIME: float = 6.0
const DIRECT_DAMAGE: int = 20
const BURN_DURATION: float = 3.0
const BURN_DAMAGE: int = 6
const BURN_TICK_INTERVAL: float = 0.25
const TURN_RATE_RAD_PER_SEC: float = 3.6
const HIT_RADIUS_PX: float = float(DungeonGrid.CELL_SIZE) * 0.72
const CONTACT_COOLDOWN: float = 0.6

signal hit_player(damage: int)
signal lava_spawned(lava_node: Node, cell: Vector2i)
signal expired()

var grid: DungeonGrid = null
var player: Node = null
var owner_actor: Node = null
var velocity_dir: Vector2 = Vector2.DOWN
var speed_px: float = SPEED_TILES_PER_SEC * float(DungeonGrid.CELL_SIZE)
var _remaining: float = LIFETIME
var _contact_cooldown: float = 0.0
var _last_lava_cell: Vector2i = Vector2i(-999, -999)
var _fixed_tick_managed: bool = false
var _visual_time: float = 0.0
var _active: bool = false


func setup(
	new_grid: DungeonGrid,
	start_world_pos: Vector2,
	new_player: Node,
	new_owner: Node = null,
	initial_dir: Vector2 = Vector2.DOWN
) -> Dictionary:
	if new_grid == null:
		return {"ok": false, "error": "grid is null"}
	if new_player == null or not is_instance_valid(new_player):
		return {"ok": false, "error": "player is invalid"}

	grid = new_grid
	player = new_player
	owner_actor = new_owner
	position = start_world_pos
	velocity_dir = initial_dir.normalized() if not initial_dir.is_zero_approx() else Vector2.DOWN
	speed_px = SPEED_TILES_PER_SEC * float(DungeonGrid.CELL_SIZE)
	_remaining = LIFETIME
	_contact_cooldown = 0.0
	_last_lava_cell = Vector2i(-999, -999)
	_active = true
	z_index = 4
	queue_redraw()
	return {"ok": true, "error": ""}


func _enter_tree() -> void:
	add_to_group(GROUP_NAME)


func _process(delta: float) -> void:
	_visual_time += HitstopControllerScript.visual_delta(delta)
	queue_redraw()
	if not _fixed_tick_managed:
		_step(delta)


func step_tick(delta: float) -> void:
	_fixed_tick_managed = true
	_step(delta)


func set_fixed_tick_managed(enabled: bool) -> void:
	_fixed_tick_managed = enabled


func is_active() -> bool:
	return _active


func get_remaining() -> float:
	return _remaining


func clear_and_free() -> void:
	_active = false
	queue_free()


func _step(delta: float) -> void:
	if not _active:
		return
	if grid == null or player == null or not is_instance_valid(player):
		clear_and_free()
		return
	if owner_actor != null and (not is_instance_valid(owner_actor) or (owner_actor.has_method("is_alive") and not owner_actor.is_alive())):
		clear_and_free()
		return

	_remaining = maxf(_remaining - delta, 0.0)
	if _contact_cooldown > 0.0:
		_contact_cooldown = maxf(_contact_cooldown - delta, 0.0)

	# Smoothly steer toward player position
	var target_pos: Vector2 = _get_player_position()
	var to_player: Vector2 = target_pos - position
	if to_player.length_squared() > 1.0:
		var desired_dir := to_player.normalized()
		var angle_diff := velocity_dir.angle_to(desired_dir)
		var max_step := TURN_RATE_RAD_PER_SEC * delta
		velocity_dir = velocity_dir.rotated(clampf(angle_diff, -max_step, max_step)).normalized()

	# Move continuously; orb does NOT disappear on wall collision
	position += velocity_dir * speed_px * delta

	# Leave lava zone on each newly entered walkable tile
	var cur_cell := _world_to_cell(position)
	if cur_cell != _last_lava_cell and grid.in_bounds(cur_cell) and grid.is_walkable(cur_cell):
		_last_lava_cell = cur_cell
		_spawn_lava_at(cur_cell)

	# Check player contact
	if _contact_cooldown <= 0.0 and position.distance_to(target_pos) <= HIT_RADIUS_PX:
		_contact_cooldown = CONTACT_COOLDOWN
		if player.has_method("take_damage"):
			player.take_damage(DIRECT_DAMAGE, self)
		if player.has_method("apply_burn"):
			player.apply_burn(BURN_DURATION, BURN_DAMAGE, BURN_TICK_INTERVAL, owner_actor if owner_actor != null else self)
		hit_player.emit(DIRECT_DAMAGE)

	if _remaining <= 0.0:
		expired.emit()
		clear_and_free()


func _get_player_position() -> Vector2:
	if player is Node2D:
		return (player as Node2D).position
	if player.has_method("get_cell"):
		return grid.cell_center(player.get_cell())
	return position


func _world_to_cell(world_pos: Vector2) -> Vector2i:
	var cs := float(DungeonGrid.CELL_SIZE)
	return Vector2i(int(floor(world_pos.x / cs)), int(floor(world_pos.y / cs)))


func _spawn_lava_at(target_cell: Vector2i) -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var lava: LavaZone = LavaZoneScript.new()
	var res := lava.setup(grid, target_cell, player, owner_actor)
	if not res.get("ok", false):
		return
	lava.set_fixed_tick_managed(_fixed_tick_managed)
	parent_node.add_child(lava)
	lava_spawned.emit(lava, target_cell)


func _draw() -> void:
	if not _active:
		return
	var cs := float(DungeonGrid.CELL_SIZE)
	var pulse := 1.0 + 0.12 * sin(_visual_time * 9.0)
	var outer_r := cs * 0.56 * pulse
	draw_circle(Vector2.ZERO, outer_r, Color(0.85, 0.22, 0.05, 0.45))
	draw_circle(Vector2.ZERO, outer_r * 0.78, Color(1.0, 0.48, 0.10, 0.88))
	draw_circle(Vector2.ZERO, outer_r * 0.46, Color(1.0, 0.92, 0.55, 0.96))
	# Orbiting embers
	for i in 4:
		var a := _visual_time * 4.5 + TAU * float(i) / 4.0
		var p := Vector2(cos(a), sin(a)) * (outer_r * 0.95)
		draw_circle(p, 2.2, Color(1.0, 0.78, 0.25, 0.9))
