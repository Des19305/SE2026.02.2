extends Node2D
## One collected coin on its way to the player: a small hop out of the drop, a
## curved flight that speeds up as if sucked in, a light trail, then a flash.
##
## Purely visual. The coins are already credited, so nothing here can affect
## gameplay or a replay.

const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const RoomReward := preload("res://scripts/loot/room_reward.gd")

const FLASH_SECONDS := 0.2
const SPIN_FPS := 18.0
const HOP_HEIGHT := 12.0
## How far the curve swings sideways, as a share of the distance to the player.
const CURVE := 0.38
const TRAIL_STEPS := 7
const TRAIL_STEP := 0.045
const TRAIL_COLOR := Color("#ffc83d")

## The coin reached the player. [member value] is what it adds to the level bar.
signal landed()

var value := 1
var reduced_motion := false
## Returns the point to fly to, in the parent's space. It follows the player.
var target: Callable
var start := Vector2.ZERO
var rest := Vector2.ZERO
var side := 1.0
var delay := 0.0
var hop_seconds := 0.16
var fly_seconds := 0.34

var _age := 0.0
var _has_landed := false


func _ready() -> void:
	z_index = 5  # above the actors, below the fog
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if reduced_motion:
		rest = start
		hop_seconds = 0.0
	position = start


func has_landed() -> bool:
	return _has_landed


## Slow at first, then faster and faster (0..1 -> 0..1).
static func ease_pull(progress: float) -> float:
	return progress * progress * (0.35 + 0.65 * progress)


static func curve_point(from: Vector2, to: Vector2, bend: float, progress: float) -> Vector2:
	var eased := ease_pull(clampf(progress, 0.0, 1.0))
	var control := from.lerp(to, 0.35) + (to - from).orthogonal() * bend
	return from.lerp(control, eased).lerp(control.lerp(to, eased), eased)


## In real time: the slowdown before the core cards must not hang the very
## coins it is waiting for.
func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_age += delta
	var time := _age - delay
	if time < hop_seconds:
		var hop := clampf(time / hop_seconds, 0.0, 1.0)
		position = start.lerp(rest, 1.0 - (1.0 - hop) * (1.0 - hop)) - Vector2(0.0, HOP_HEIGHT * 4.0 * hop * (1.0 - hop))
	elif time < hop_seconds + fly_seconds:
		position = _fly_position((time - hop_seconds) / fly_seconds)
	else:
		position = target.call()
		if not _has_landed:
			_has_landed = true
			process_mode = Node.PROCESS_MODE_ALWAYS  # fade out under the core cards
			landed.emit()
		if reduced_motion or time >= hop_seconds + fly_seconds + FLASH_SECONDS:
			queue_free()
	queue_redraw()


func _fly_position(progress: float) -> Vector2:
	return curve_point(rest, target.call(), 0.0 if reduced_motion else side * CURVE, progress)


func _draw() -> void:
	var time := _age - delay - hop_seconds
	if _has_landed:
		if not reduced_motion:
			_draw_flash(clampf((time - fly_seconds) / FLASH_SECONDS, 0.0, 1.0))
		return
	var progress := time / fly_seconds
	if progress > 0.0 and not reduced_motion:
		_draw_trail(progress)
	var frame := 0 if reduced_motion else int(_age * SPIN_FPS) % RoomReward.COIN_FRAMES
	var region := RoomReward.coin_frame(frame)
	var size := region.size * 2.0
	var texture := Atlas.get_texture()
	if texture != null:
		draw_texture_rect_region(texture, Rect2(-size * 0.5, size), region)
	else:
		draw_circle(Vector2.ZERO, size.x * 0.4, Color.GOLD)


func _draw_trail(progress: float) -> void:
	var newer := Vector2.ZERO
	for i in range(1, TRAIL_STEPS + 1):
		var at := progress - i * TRAIL_STEP
		if at < 0.0:
			return
		var older := _fly_position(at) - position
		var fade := 1.0 - float(i) / (TRAIL_STEPS + 1)
		draw_line(newer, older, Color(TRAIL_COLOR, 0.65 * fade), 7.0 * fade)
		draw_line(newer, older, Color(1.0, 1.0, 0.9, 0.8 * fade), 2.5 * fade)
		newer = older


func _draw_flash(progress: float) -> void:
	var fade := 1.0 - progress
	# Faint, because several coins often land together on the player's face.
	draw_circle(Vector2.ZERO, 8.0 * fade, Color(1.0, 0.97, 0.8, 0.35 * fade))
	draw_arc(Vector2.ZERO, lerpf(10.0, 22.0, 1.0 - fade * fade), 0.0, TAU, 28, Color(TRAIL_COLOR, 0.7 * fade), 1.5 * fade + 0.5)
	for i in 4:
		var ray := Vector2.from_angle(TAU * (i + 0.5) / 4.0)
		draw_line(ray * lerpf(12.0, 20.0, progress), ray * lerpf(16.0, 24.0, progress), Color(1.0, 0.95, 0.7, 0.7 * fade), 1.5)
