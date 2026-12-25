class_name LavaZone
extends Node2D
## Environmental molten lava puddle hazard created by Infernal Overlord.
## - Each zone covers one walkable tile with its own independent 3.0-second lifetime.
## - Deals 2 environmental damage every 0.5 seconds (not Burn).
## - Does NOT trigger or consume player combat i-frames.
## - Overlapping zones on the same tile do not multiply damage.
## - Molten Lava Puddle pixel-art visual with organic boundaries, swirling magma,
##   bubbling hotspots, and rising embers.

const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")

const GROUP_NAME: StringName = &"lava_zones"
const DAMAGE_PER_TICK: int = 2
const DAMAGE_INTERVAL: float = 0.5
const LIFETIME: float = 3.0

var grid: DungeonGrid = null
var cell: Vector2i = Vector2i.ZERO
var player: Node = null
var owner_actor: Node = null
var damage_per_tick: int = DAMAGE_PER_TICK
var damage_interval: float = DAMAGE_INTERVAL
var apply_burn_on_contact: bool = false
var burn_duration: float = 5.0
var burn_damage: int = 5
var burn_tick_interval: float = 1.0
var immediate_burn_tick: bool = true
var contact_damage: int = 0
var _remaining: float = LIFETIME
var _damage_elapsed: float = 0.0
var _player_inside: bool = false
var _fixed_tick_managed: bool = false
var _visual_time: float = 0.0
var _active: bool = false
var _shape_seed: float = 0.0


func configure_burn(
	enabled: bool = true,
	duration: float = 5.0,
	tick_damage: int = 5,
	tick_interval: float = 1.0,
	immediate_tick: bool = true,
	entry_damage: int = -1
) -> void:
	apply_burn_on_contact = enabled
	burn_duration = maxf(duration, 0.0)
	burn_damage = maxi(tick_damage, 0)
	burn_tick_interval = maxf(tick_interval, 0.05)
	immediate_burn_tick = immediate_tick
	contact_damage = maxi(entry_damage if entry_damage >= 0 else burn_damage, 0)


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
	contact_damage = 0
	_damage_elapsed = 0.0
	_player_inside = false
	_active = true
	# Deterministic per-cell visual variation so adjacent puddles look organic
	_shape_seed = float((cell.x * 37 + cell.y * 91) & 0xFF) * 0.13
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
	if not inside and player is Node2D:
		var half_cell := float(DungeonGrid.CELL_SIZE) * 0.55
		var diff: Vector2 = (player as Node2D).position - position
		inside = absf(diff.x) <= half_cell and absf(diff.y) <= half_cell

	var was_inside := _player_inside
	_player_inside = inside
	if _player_inside:
		if apply_burn_on_contact:
			# Entry / contact damage fires once per entry into the puddle.
			if not was_inside and immediate_burn_tick and contact_damage > 0:
				if player.has_method("apply_lava_damage"):
					player.apply_lava_damage(contact_damage, burn_tick_interval, self)
				elif player.has_method("take_damage"):
					player.take_damage(contact_damage, self)
			# Continuously refresh Burn duration while the player remains inside
			# without re-triggering immediate contact damage or resetting tick cadence.
			if player.has_method("apply_burn") and burn_duration > 0.0 and burn_damage > 0:
				player.apply_burn(burn_duration, burn_damage, burn_tick_interval, owner_actor)
		else:
			if player.has_method("apply_lava_damage"):
				player.apply_lava_damage(damage_per_tick, damage_interval, self)
			else:
				_damage_elapsed += delta
				while _damage_elapsed >= damage_interval:
					_damage_elapsed -= damage_interval
					if player.has_method("take_damage"):
						player.take_damage(damage_per_tick, self)
	else:
		_damage_elapsed = 0.0

	if _remaining <= 0.0:
		clear_and_free()


func _build_puddle_polygon(radius_px: float, wobble_amp: float, time_speed: float, points_count: int = 16) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in points_count:
		var a := TAU * float(i) / float(points_count)
		var lobe := sin(a * 3.0 + _shape_seed) * wobble_amp + cos(a * 2.0 - _shape_seed * 1.7 + _visual_time * time_speed) * (wobble_amp * 0.6)
		var r := radius_px * (1.0 + lobe)
		pts.append(Vector2(cos(a) * r, sin(a) * r * 0.88))
	return pts


func _draw() -> void:
	if not _active:
		return
	var cs := float(DungeonGrid.CELL_SIZE)
	var fade := clampf(_remaining / 0.45, 0.0, 1.0)

	# 1. Dark volcanic crust rim blending into the Floor 3 floor
	var crust_pts := _build_puddle_polygon(cs * 0.56, 0.14, 1.2, 16)
	draw_colored_polygon(crust_pts, Color(0.24, 0.06, 0.03, 0.72 * fade))

	# 2. Deep crimson-red molten base
	var base_pts := _build_puddle_polygon(cs * 0.47, 0.13, 1.8, 16)
	draw_colored_polygon(base_pts, Color(0.76, 0.16, 0.04, 0.86 * fade))

	# 3. Animated swirling orange magma layer
	var swirl_offset := Vector2(sin(_visual_time * 1.9 + _shape_seed) * 1.8, cos(_visual_time * 1.6 + _shape_seed) * 1.4)
	var mid_pts := PackedVector2Array()
	for p in _build_puddle_polygon(cs * 0.34, 0.16, 2.6, 12):
		mid_pts.append(p + swirl_offset)
	draw_colored_polygon(mid_pts, Color(0.98, 0.44, 0.08, 0.88 * fade))

	# 4. Bright yellow-gold glowing core veins
	var core_pulse := 0.86 + 0.14 * sin(_visual_time * 4.5 + _shape_seed)
	var core_pts := PackedVector2Array()
	for p in _build_puddle_polygon(cs * 0.18 * core_pulse, 0.18, 3.4, 10):
		core_pts.append(p - swirl_offset * 0.6)
	draw_colored_polygon(core_pts, Color(1.0, 0.84, 0.24, 0.90 * fade))

	# 5. Subtle bubbling hotspots and rising embers
	for b in 2:
		var phase := _visual_time * (1.8 + float(b) * 0.5) + _shape_seed + float(b) * 2.4
		var bx := sin(phase * 0.9) * cs * 0.24
		var by := cos(phase * 0.7) * cs * 0.18
		var br := 1.2 + (0.5 + 0.5 * sin(phase * 2.5)) * 1.3
		draw_circle(Vector2(bx, by), br, Color(1.0, 0.94, 0.55, 0.85 * fade))
		# Small rising ember
		var ember_h := fposmod(_visual_time * 10.0 + _shape_seed * 5.0 + float(b) * 7.0, 10.0)
		var ember_alpha := fade * (1.0 - ember_h / 10.0) * 0.75
		draw_rect(Rect2(bx - 0.8, by - ember_h - 0.8, 1.6, 1.6), Color(1.0, 0.72, 0.20, ember_alpha))
