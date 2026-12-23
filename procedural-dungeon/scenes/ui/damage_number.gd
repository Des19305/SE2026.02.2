class_name DamageNumber
extends Control
## Lightweight floating combat damage indicator (Issue #86).
## Purely visual: ignores mouse input and advances in _process without affecting
## deterministic 60 Hz gameplay ticks or replays.

const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")

const DEFAULT_LIFETIME: float = 0.55
const DEFAULT_FLOAT_DISTANCE: float = 24.0
const LABEL_WIDTH: float = 64.0
const LABEL_HEIGHT: float = 20.0
const FONT_SIZE: int = 13
const OUTLINE_SIZE: int = 3
const ENEMY_HIT_COLOR := Color("#FFE066")
const PLAYER_HIT_COLOR := Color("#FF4D4D")
const OUTLINE_COLOR := Color(0.06, 0.07, 0.1, 0.95)
const FADE_DELAY_FRACTION: float = 0.25

var amount: int = 0
var text: String = ""
var color: Color = ENEMY_HIT_COLOR
var lifetime: float = DEFAULT_LIFETIME
var float_distance: float = DEFAULT_FLOAT_DISTANCE
var spawn_position: Vector2 = Vector2.ZERO
var _elapsed: float = 0.0
var _finished: bool = false
var _label: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20
	_ensure_label()


## Configures the floating damage text, world spawn position, and color.
func setup(
	damage_amount: int,
	world_position: Vector2,
	display_color: Color = ENEMY_HIT_COLOR,
	duration: float = DEFAULT_LIFETIME,
	distance: float = DEFAULT_FLOAT_DISTANCE
) -> void:
	amount = maxi(damage_amount, 0)
	text = "-%d" % amount
	color = display_color
	lifetime = maxf(duration, 0.05)
	float_distance = distance
	spawn_position = world_position
	_elapsed = 0.0
	_finished = false
	position = spawn_position
	modulate = Color(1.0, 1.0, 1.0, 1.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20
	_ensure_label()
	_apply_visuals()


func _ensure_label() -> void:
	if _label != null and is_instance_valid(_label):
		return
	_label = Label.new()
	_label.name = "DamageLabel"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.position = Vector2(-LABEL_WIDTH * 0.5, -LABEL_HEIGHT * 0.5 - 8.0)
	_label.size = Vector2(LABEL_WIDTH, LABEL_HEIGHT)
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_constant_override("outline_size", OUTLINE_SIZE)
	_label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	add_child(_label)
	_apply_visuals()


func _apply_visuals() -> void:
	if _label == null or not is_instance_valid(_label):
		return
	_label.text = text
	_label.add_theme_color_override("font_color", color)


func get_label() -> Label:
	return _label


func get_color() -> Color:
	return color


func get_elapsed() -> float:
	return _elapsed


func _process(delta: float) -> void:
	delta = HitstopControllerScript.visual_delta(delta)
	if _finished or delta <= 0.0:
		return
	_elapsed += delta
	var t: float = clampf(_elapsed / lifetime, 0.0, 1.0)
	var eased_t: float = 1.0 - (1.0 - t) * (1.0 - t)
	position = spawn_position + Vector2(0.0, -float_distance * eased_t)
	if t <= FADE_DELAY_FRACTION:
		modulate.a = 1.0
	else:
		var fade_t: float = (t - FADE_DELAY_FRACTION) / (1.0 - FADE_DELAY_FRACTION)
		modulate.a = maxf(1.0 - fade_t, 0.0)
	if _elapsed >= lifetime:
		_finished = true
		queue_free()
