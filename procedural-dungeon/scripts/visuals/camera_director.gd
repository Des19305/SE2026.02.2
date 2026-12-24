class_name CameraDirector
extends RefCounted
## Camera presentation. Main owns the fog view and the fixed-tick timeline.

const ScreenShakeScript := preload("res://scripts/visuals/screen_shake.gd")
const FOLLOW_TILES_HIGH := 6.0
const FOLLOW_SMOOTH_SPEED := 16.0
## Most tiles shown from top to bottom in shaped rooms. Regular enemies notice the
## player within 5 tiles and shoot from 4, so every threat stays in the picture.
const SHAPED_TILES_HIGH := 9.5
## Boss attacks cross the whole room, so that view stays wider.
const BOSS_TILES_HIGH := 11.0
## Share of the player's vertical distance from the room centre that the camera
## gives back, so a player at a wall sees more room and less void.
const ROOM_BIAS := 0.25
const ROOM_BIAS_SPEED := 5.0
## Quick push-in on heavy blows and kills.
const PUNCH_ZOOM := 0.03
const PUNCH_DURATION := 0.16
const HOTBAR_RESERVED_HEIGHT := 60.0
## Screen height the boss health bar takes (about 110 px) plus a small gap.
const BOSS_BANNER_HEIGHT := 120.0
## The player never drops below this share of the picture to make room for a boss.
const LOWEST_PLAYER_SHARE := 0.8
const LOOK_DEAD_ZONE_PX := 24.0
const LOOK_MAX_TILES := 1.0
const ROOM_REFERENCE_SIZE := Vector2(13, 9)
const BOSS_INTRO_DURATION := 1.8
const BOSS_PAN_IN := 0.45
const BOSS_PAN_OUT := 0.55
const BOSS_DEFEAT_DURATION := 0.7
const BOSS_DEFEAT_TICK_RATE := 0.4
const BOSS_DEFEAT_ZOOM := 0.12

var camera: Camera2D
var shake: ScreenShake = ScreenShakeScript.new()
var reduced_motion := false
var look_offset := Vector2.ZERO
var room_size := Vector2i(13, 9)
var frame_shaped_rooms := false
var boss_view := false
var room_offset := Vector2.ZERO
var punch_remaining := 0.0
var boss_intro_seen := false
var intro_active := false
var defeat_remaining := 0.0

var _intro_time := 0.0
var _intro_start_position := Vector2.ZERO
var _intro_start_zoom := 1.0
var _intro_label: Label
var _static_position := Vector2.ZERO
var _static_zoom := 1.0
var _last_zoom_multiplier := 1.0


func _init(camera_node: Camera2D, ui_parent: Node) -> void:
	camera = camera_node
	var layer := CanvasLayer.new()
	layer.name = "BossIntroUI"
	layer.layer = 13
	ui_parent.add_child(layer)
	_intro_label = Label.new()
	_intro_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_label.add_theme_font_size_override("font_size", 32)
	_intro_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_intro_label.add_theme_constant_override("outline_size", 6)
	_intro_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro_label.hide()
	layer.add_child(_intro_label)
	_intro_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	# Bottom first: the top anchor cannot move past the bottom one.
	_intro_label.set_anchor_and_offset(SIDE_BOTTOM, 0.28, 0.0)
	_intro_label.set_anchor_and_offset(SIDE_TOP, 0.28, 0.0)


func reset(floor_seed: int) -> void:
	cancel_intro()
	defeat_remaining = 0.0
	boss_intro_seen = false
	boss_view = false
	look_offset = Vector2.ZERO
	room_offset = Vector2.ZERO
	punch_remaining = 0.0
	_last_zoom_multiplier = 1.0
	room_size = Vector2i(13, 9)
	shake = ScreenShakeScript.new(ScreenShakeScript.shake_rng(floor_seed))
	shake.reduced_motion = reduced_motion
	camera.offset = Vector2.ZERO


func set_reduced_motion(enabled: bool) -> void:
	reduced_motion = enabled
	shake.reduced_motion = enabled
	if enabled:
		look_offset = Vector2.ZERO
		defeat_remaining = 0.0
		punch_remaining = 0.0


func follow_zoom(viewport_size: Vector2) -> float:
	var usable_height := maxf(viewport_size.y - HOTBAR_RESERVED_HEIGHT, 1.0)
	if frame_shaped_rooms:
		# Small rooms are framed whole; larger ones stay close to the player.
		var fit := Vector2(room_size + Vector2i(2, 2)) * DungeonGrid.CELL_SIZE
		var room_zoom := minf(viewport_size.x / fit.x, usable_height / fit.y)
		var tiles_high := BOSS_TILES_HIGH if boss_view else SHAPED_TILES_HIGH
		return maxf(maxf(room_zoom, usable_height / (tiles_high * DungeonGrid.CELL_SIZE)), 0.01)
	var base_zoom := usable_height / (FOLLOW_TILES_HIGH * DungeonGrid.CELL_SIZE)
	var size_ratio := maxf(room_size.x / ROOM_REFERENCE_SIZE.x, room_size.y / ROOM_REFERENCE_SIZE.y)
	return maxf(base_zoom * clampf(1.0 / maxf(size_ratio, 0.01), 0.7, 1.3), 0.01)


func centered_target(world_center: Vector2, zoom_scale: float) -> Vector2:
	return world_center + Vector2(0.0, HOTBAR_RESERVED_HEIGHT * 0.5 / zoom_scale)


## Screen-space displacement from the centre of the playable viewport.
## It is independent of the camera's world position and previous look offset.
func mouse_look_target(mouse_position: Vector2, viewport_size: Vector2) -> Vector2:
	var play_size := Vector2(viewport_size.x, maxf(viewport_size.y - HOTBAR_RESERVED_HEIGHT, 1.0))
	var displacement := mouse_position - play_size * 0.5
	var distance := displacement.length()
	var radius := maxf(minf(play_size.x, play_size.y) * 0.5 - LOOK_DEAD_ZONE_PX, 1.0)
	var weight := clampf((distance - LOOK_DEAD_ZONE_PX) / radius, 0.0, 1.0)
	return displacement.normalized() * weight * LOOK_MAX_TILES * DungeonGrid.CELL_SIZE


## Vertical pull towards the centre of [param room] (world pixels) in shaped rooms.
func room_bias_target(player_center: Vector2, room: Rect2) -> Vector2:
	if not frame_shaped_rooms or not room.has_area():
		return Vector2.ZERO
	return Vector2(0.0, (room.get_center().y - player_center.y) * ROOM_BIAS)


## Raises [param bias] until [param boss_top] (world y) clears the boss health bar,
## as far as the player below stays well inside the picture.
func clear_boss_banner(bias: Vector2, player_center: Vector2, boss_top: float, zoom_scale: float,
		viewport_size: Vector2) -> Vector2:
	var play_height := maxf(viewport_size.y - HOTBAR_RESERVED_HEIGHT, 1.0)
	var needed := boss_top - player_center.y + (play_height * 0.5 - BOSS_BANNER_HEIGHT) / zoom_scale
	var furthest := -play_height * (LOWEST_PLAYER_SHARE - 0.5) / zoom_scale
	return Vector2(bias.x, minf(bias.y, maxf(needed, furthest)))


func punch() -> void:
	if not reduced_motion:
		punch_remaining = PUNCH_DURATION


## Eases out, so the push-in is strongest on the blow itself.
func punch_zoom_multiplier() -> float:
	var ratio := punch_remaining / PUNCH_DURATION
	return 1.0 + PUNCH_ZOOM * ratio * ratio


## [param desired_bias] eases more slowly than the look, so walking through a door
## does not jerk the picture from one room's centre to the next.
func update_follow(delta: float, player_center: Vector2, base_zoom: float, desired_look: Vector2,
		desired_bias: Vector2 = Vector2.ZERO) -> void:
	var weight := 1.0 - exp(-FOLLOW_SMOOTH_SPEED * maxf(delta, 0.0))
	look_offset = look_offset.lerp(Vector2.ZERO if reduced_motion else desired_look, weight)
	var smooth_base_zoom := lerpf(camera.zoom.x / _last_zoom_multiplier, base_zoom, weight)
	room_offset = room_offset.lerp(desired_bias, 1.0 - exp(-ROOM_BIAS_SPEED * maxf(delta, 0.0)))
	_last_zoom_multiplier = defeat_zoom_multiplier() * punch_zoom_multiplier()
	# Aged after use: at zero delta (hitstop) the push-in holds at its peak.
	punch_remaining = maxf(punch_remaining - maxf(delta, 0.0), 0.0)
	var zoom_scale := smooth_base_zoom * _last_zoom_multiplier
	camera.zoom = Vector2.ONE * zoom_scale
	var target := centered_target(player_center + look_offset + room_offset, zoom_scale)
	camera.position = camera.position.lerp(target, weight)


func follow_transition(start: Vector2, start_zoom: float, target: Vector2, zoom_scale: float, weight: float) -> void:
	_last_zoom_multiplier = 1.0
	var zoom_now := lerpf(start_zoom, zoom_scale, weight)
	# The sprite approaches the centre in screen space during the zoom.
	var pan_weight := weight * zoom_scale / zoom_now
	camera.position = start.lerp(target, pan_weight)
	camera.zoom = Vector2.ONE * zoom_now


func rect_frame(rect: Rect2i, viewport_size: Vector2) -> Vector3:
	_last_zoom_multiplier = 1.0
	var world_size := Vector2(rect.size) * DungeonGrid.CELL_SIZE
	var usable_height := maxf(viewport_size.y - HOTBAR_RESERVED_HEIGHT, 1.0)
	# Keep wide floor overviews clear of the HUD and minimap.
	var usable_width := viewport_size.x * 0.7 if frame_shaped_rooms else viewport_size.x
	var padding := 1.08 if frame_shaped_rooms else 1.0
	var zoom_scale := maxf(minf(usable_width / (world_size.x * padding), usable_height / (world_size.y * padding)), 0.01)
	var center := Vector2(rect.position) * DungeonGrid.CELL_SIZE + world_size * 0.5
	var target := centered_target(center, zoom_scale)
	return Vector3(target.x, target.y, zoom_scale)


## Legacy BSP layout frames the whole dungeon with the original padding.
func frame_dungeon(grid: DungeonGrid, viewport_size: Vector2) -> void:
	var world_size := Vector2(grid.width, grid.height) * DungeonGrid.CELL_SIZE
	var padding := 1.10
	var usable_height := maxf(viewport_size.y - 2.0 * HOTBAR_RESERVED_HEIGHT, 1.0)
	_static_zoom = maxf(minf(viewport_size.x / (world_size.x * padding), usable_height / (world_size.y * padding)), 0.01)
	_static_position = world_size * 0.5
	update_static_frame()


func update_static_frame() -> void:
	camera.position = _static_position
	camera.zoom = Vector2.ONE * _static_zoom * defeat_zoom_multiplier()


func start_boss_intro(title: String) -> bool:
	if boss_intro_seen:
		return false
	boss_intro_seen = true
	intro_active = true
	room_offset = Vector2.ZERO
	punch_remaining = 0.0
	_intro_time = 0.0
	_intro_start_position = camera.position
	_intro_start_zoom = camera.zoom.x
	look_offset = Vector2.ZERO
	_last_zoom_multiplier = 1.0
	shake.reset()
	camera.offset = Vector2.ZERO
	_intro_label.text = title
	_intro_label.show()
	return true


func advance_intro(delta: float, player_center: Vector2, boss_center: Vector2, zoom_scale: float, follow: bool) -> void:
	_intro_time = minf(_intro_time + maxf(delta, 0.0), BOSS_INTRO_DURATION)
	var boss_target := centered_target(boss_center, zoom_scale)
	var return_position := centered_target(player_center, zoom_scale) if follow else _static_position
	var return_zoom := zoom_scale if follow else _static_zoom
	if _intro_time < BOSS_PAN_IN:
		var weight := smoothstep(0.0, BOSS_PAN_IN, _intro_time)
		follow_transition(_intro_start_position, _intro_start_zoom, boss_target, zoom_scale, weight)
	else:
		var weight := smoothstep(BOSS_INTRO_DURATION - BOSS_PAN_OUT, BOSS_INTRO_DURATION, _intro_time)
		camera.position = boss_target.lerp(return_position, weight)
		camera.zoom = Vector2.ONE * lerpf(zoom_scale, return_zoom, weight)
	if _intro_time >= BOSS_INTRO_DURATION:
		cancel_intro()


func cancel_intro() -> void:
	intro_active = false
	_intro_time = 0.0
	_intro_label.hide()


func start_boss_defeat() -> void:
	cancel_intro()
	if not reduced_motion:
		defeat_remaining = BOSS_DEFEAT_DURATION


func snap_follow(player_center: Vector2, zoom_scale: float) -> void:
	_last_zoom_multiplier = 1.0
	room_offset = Vector2.ZERO
	punch_remaining = 0.0
	camera.zoom = Vector2.ONE * zoom_scale
	camera.position = centered_target(player_center, zoom_scale)


## Convert real frame time to tick budget. All simulation steps keep their
## original fixed delta. Engine.time_scale is never changed.
func tick_delta(delta: float, run_active: bool) -> float:
	var real_delta := maxf(delta, 0.0)
	var slow_time := minf(real_delta, defeat_remaining)
	defeat_remaining = maxf(defeat_remaining - real_delta, 0.0)
	return real_delta - slow_time * (1.0 - BOSS_DEFEAT_TICK_RATE) if run_active else real_delta


func defeat_zoom_multiplier() -> float:
	return 1.0 + BOSS_DEFEAT_ZOOM * sin(PI * defeat_remaining / BOSS_DEFEAT_DURATION)


func update_shake(delta: float) -> void:
	camera.offset = shake.advance(delta) / camera.zoom
