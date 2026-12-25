class_name DamageNumber
extends Control
## Lightweight floating combat damage indicator (Issue #86).
## Purely visual: ignores mouse input and advances in _process without affecting
## deterministic 60 Hz gameplay ticks or replays.

const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")

const DEFAULT_LIFETIME: float = 0.55
const DEFAULT_FLOAT_DISTANCE: float = 24.0
const LABEL_WIDTH: float = 84.0
const LABEL_HEIGHT: float = 26.0
const FONT_SIZE: int = 13
const HEAVY_DAMAGE_THRESHOLD: int = 20
const HEAVY_SCALE_MULTIPLIER: float = 1.3
const HEAVY_FONT_SIZE: int = 17
const HEAVY_POP_DURATION: float = 0.16
const HEAVY_POP_PEAK_SCALE: float = 1.28
const SPAWN_Y_OFFSET: float = -14.0
const SPAWN_X_JITTER_MAX: float = 8.0
const OUTLINE_SIZE: int = 3
const ENEMY_HIT_COLOR := Color("#FFE066")
const PLAYER_HIT_COLOR := Color("#FF4D4D")
const HEAL_COLOR := Color("#5BE37D")
const OUTLINE_COLOR := Color(0.06, 0.07, 0.1, 0.95)
const FADE_DELAY_FRACTION: float = 0.25

static var _cosmetic_rng: RandomNumberGenerator = null

var amount: int = 0
var text: String = ""
var color: Color = ENEMY_HIT_COLOR
var lifetime: float = DEFAULT_LIFETIME
var float_distance: float = DEFAULT_FLOAT_DISTANCE
var spawn_position: Vector2 = Vector2.ZERO
var _elapsed: float = 0.0
var _finished: bool = false
var _is_heavy: bool = false
var _label: Label = null


static func _get_cosmetic_rng() -> RandomNumberGenerator:
	if _cosmetic_rng == null:
		_cosmetic_rng = RandomNumberGenerator.new()
		_cosmetic_rng.randomize()
	return _cosmetic_rng


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20
	_ensure_label()


## Configures the floating damage/heal text, world spawn position, and color.
func setup(
	damage_amount: int,
	world_position: Vector2,
	display_color: Color = ENEMY_HIT_COLOR,
	duration: float = DEFAULT_LIFETIME,
	distance: float = DEFAULT_FLOAT_DISTANCE,
	prefix: String = "-"
) -> void:
	amount = maxi(damage_amount, 0)
	text = "%s%d" % [prefix, amount]
	color = display_color
	lifetime = maxf(duration, 0.05)
	float_distance = distance
	_is_heavy = amount >= HEAVY_DAMAGE_THRESHOLD
	var jitter_x: float = _get_cosmetic_rng().randf_range(-SPAWN_X_JITTER_MAX, SPAWN_X_JITTER_MAX)
	spawn_position = world_position + Vector2(jitter_x, SPAWN_Y_OFFSET)
	_elapsed = 0.0
	_finished = false
	position = spawn_position
	scale = Vector2.ONE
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
	_label.add_theme_font_size_override("font_size", get_effective_font_size())
	_label.add_theme_color_override("font_color", color)


func is_heavy_damage() -> bool:
	return _is_heavy


func get_effective_font_size() -> int:
	return HEAVY_FONT_SIZE if _is_heavy else FONT_SIZE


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
	if _is_heavy:
		if _elapsed < HEAVY_POP_DURATION:
			var pop_t: float = clampf(_elapsed / HEAVY_POP_DURATION, 0.0, 1.0)
			# Quick pop up to peak then settle back to 1.0 with a slight bounce.
			var bounce: float = sin(pop_t * PI)
			var s: float = 1.0 + (HEAVY_POP_PEAK_SCALE - 1.0) * bounce
			scale = Vector2(s, s)
		else:
			scale = Vector2.ONE
	else:
		scale = Vector2.ONE
	if t <= FADE_DELAY_FRACTION:
		modulate.a = 1.0
	else:
		var fade_t: float = (t - FADE_DELAY_FRACTION) / (1.0 - FADE_DELAY_FRACTION)
		modulate.a = maxf(1.0 - fade_t, 0.0)
	if _elapsed >= lifetime:
		_finished = true
		queue_free()
