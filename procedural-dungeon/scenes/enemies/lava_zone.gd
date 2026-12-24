class_name LavaZone
extends Node2D
## Environmental lava tile hazard created by Infernal Overlord (Trail Dash & Molten Pursuit).
## Each zone covers one walkable tile and maintains its own independent 3.0-second lifetime.
## Deals 4 environmental damage every 0.5 seconds (not a Burn debuff).

const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")

const GROUP_NAME: StringName = &"lava_zones"
const DAMAGE_PER_TICK: int = 4
const DAMAGE_INTERVAL: float = 0.5
const LIFETIME: float = 3.0

var grid: DungeonGrid = null
var cell: Vector2i = Vector2i.ZERO
var player: Node = null
var owner_actor: Node = null
var damage_per_tick: int = DAMAGE_PER_TICK
var damage_interval: float = DAMAGE_INTERVAL
var _remaining: float = LIFETIME
var _damage_elapsed: float = 0.0
var _player_inside: bool = false
var _fixed_tick_managed: bool = false
var _visual_time: float = 0.0
var _active: bool = false


func setup(
	new_grid: DungeonGrid,
	target_cell: Vector2i,
	new_player: Node,
	new_owner: Node = null,
	duration: float = LIFETIME,
	tick_damage: int = DAMAGE_PER_TICK,
	tick_interval: float = DAMAGE_INTERVAL
) -> Dictionary:
	if new_grid == null:
		return {"ok": false, "error": "grid is null"}
	if not new_grid.in_bounds(target_cell) or not new_grid.is_walkable(target_cell):
		return {"ok": false, "error": "target cell is not walkable"}
	if new_player == null or not is_instance_valid(new_player):
		return {"ok": false, "error": "player is invalid"}

	grid = new_grid
	cell = target_cell
	player = new_player
	owner_actor = new_owner
	_remaining = maxf(duration, 0.01)
	damage_per_tick = maxi(tick_damage, 1)
	damage_interval = maxf(tick_interval, 0.05)
	_damage_elapsed = 0.0
	_player_inside = false
	_active = true
	z_index = -1
	position = grid.cell_center(cell)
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
	var player_cell: Vector2i = Vector2i(-999, -999)
	if player.has_method("get_cell"):
		var v: Variant = player.get_cell()
		if v is Vector2i:
			player_cell = v
	elif "cell" in player:
		var v: Variant = player.get("cell")
		if v is Vector2i:
			player_cell = v

	var inside := (player_cell == cell)
	if inside and not _player_inside:
		_player_inside = true
		_damage_elapsed = 0.0
	elif not inside and _player_inside:
		_player_inside = false
		_damage_elapsed = 0.0

	if _player_inside:
		_damage_elapsed += delta
		while _damage_elapsed >= damage_interval:
			_damage_elapsed -= damage_interval
			if player.has_method("take_damage"):
				player.take_damage(damage_per_tick, self)

	if _remaining <= 0.0:
		clear_and_free()


func _draw() -> void:
	if not _active:
		return
	var cs := float(DungeonGrid.CELL_SIZE)
	var half := cs * 0.48
	var fade := clampf(_remaining / 0.5, 0.0, 1.0)
	var pulse := 0.85 + 0.15 * sin(_visual_time * 5.0 + float(cell.x * 7 + cell.y * 13))
	# Outer dark crust
	draw_rect(Rect2(-half, -half, half * 2.0, half * 2.0), Color(0.55, 0.12, 0.04, 0.72 * fade))
	# Glowing magma center
	var inner := half * 0.76
	draw_rect(Rect2(-inner, -inner, inner * 2.0, inner * 2.0), Color(0.95, 0.34, 0.08, 0.80 * fade * pulse))
	# Bright molten vein
	draw_circle(Vector2(sin(_visual_time * 2.5 + float(cell.x)) * 3.0, cos(_visual_time * 2.1 + float(cell.y)) * 3.0),
		cs * 0.16, Color(1.0, 0.80, 0.25, 0.85 * fade))
