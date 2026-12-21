class_name MainMenuBackground
extends Control
## Illustrated pixel-art dungeon background for the Main Menu with subtle,
## non-obscuring atmospheric animation (gentle torchlight flicker, drifting
## mist, and a bounded pool of rising embers). Respects reduced_motion and
## never blocks UI input.

const BACKGROUND_TEXTURE_PATH := "res://assets/ui/main_menu_dungeon_background.png"
const EMBER_COUNT := 28
const MIST_BAND_COUNT := 3

var reduced_motion: bool = false
var _texture: Texture2D = null
var _time: float = 0.0
var _embers: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if ResourceLoader.exists(BACKGROUND_TEXTURE_PATH):
		_texture = load(BACKGROUND_TEXTURE_PATH) as Texture2D
	_rng.seed = 0x5EED2026
	_init_embers()


func has_background_texture() -> bool:
	return _texture != null


func set_reduced_motion(enabled: bool) -> void:
	reduced_motion = enabled
	queue_redraw()


func _init_embers() -> void:
	_embers.clear()
	for i in EMBER_COUNT:
		_embers.append({
			"x": _rng.randf(),
			"y": _rng.randf(),
			"speed": _rng.randf_range(0.025, 0.07),
			"sway_amp": _rng.randf_range(0.003, 0.012),
			"sway_freq": _rng.randf_range(0.7, 1.8),
			"phase": _rng.randf_range(0.0, TAU),
			"radius": _rng.randf_range(1.2, 2.6),
			"alpha": _rng.randf_range(0.28, 0.68),
		})


func _process(delta: float) -> void:
	if not visible or reduced_motion:
		return
	_time += minf(delta, 0.05)
	for ember in _embers:
		ember["y"] = float(ember["y"]) - float(ember["speed"]) * delta
		if float(ember["y"]) < -0.05:
			ember["y"] = 1.05
			ember["x"] = _rng.randf()
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return

	# 1. Primary visual: illustrated pixel-art dungeon artwork (aspect-preserving cover)
	if _texture != null:
		var tex_size := _texture.get_size()
		if tex_size.x > 0.0 and tex_size.y > 0.0:
			var scale_factor := maxf(w / tex_size.x, h / tex_size.y)
			var draw_size := tex_size * scale_factor
			var draw_pos := (Vector2(w, h) - draw_size) * 0.5
			draw_texture_rect(_texture, Rect2(draw_pos, draw_size), false)
	else:
		# Static fallback if texture is unavailable
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.055, 0.045, 0.06, 1.0))

	# 2. Very subtle torchlight flicker aligned with left/right sconces
	var flicker := 1.0 if reduced_motion else (0.92 + 0.08 * sin(_time * 4.2) * cos(_time * 2.1))
	var glow_radius := minf(w, h) * 0.18 * flicker
	for center in [Vector2(w * 0.11, h * 0.44), Vector2(w * 0.89, h * 0.44)]:
		draw_circle(center, glow_radius, Color(1.0, 0.56, 0.16, 0.045 * flicker))
		draw_circle(center, glow_radius * 0.48, Color(1.0, 0.78, 0.34, 0.06 * flicker))

	# 3. Subtle low-lying drifting mist near the floor
	for i in MIST_BAND_COUNT:
		var fi := float(i)
		var mist_y := h * (0.68 + fi * 0.09)
		var drift := 0.0 if reduced_motion else sin(_time * (0.18 + fi * 0.06) + fi * 1.7) * (w * 0.05)
		var mist_w := w * (0.6 + 0.08 * fi)
		var mist_h := h * 0.065
		var mist_x := (w - mist_w) * 0.5 + drift
		draw_rect(Rect2(mist_x, mist_y, mist_w, mist_h), Color(0.45, 0.52, 0.65, 0.032))

	# 4. Subtle rising embers (bounded pool, non-obscuring)
	for ember in _embers:
		var ex := float(ember["x"]) * w
		if not reduced_motion:
			ex += sin(_time * float(ember["sway_freq"]) + float(ember["phase"])) * float(ember["sway_amp"]) * w
		var ey := float(ember["y"]) * h
		var r := float(ember["radius"])
		var fade := clampf(sin(clampf(float(ember["y"]), 0.0, 1.0) * PI), 0.0, 1.0)
		var a := float(ember["alpha"]) * fade
		if a > 0.02:
			draw_circle(Vector2(ex, ey), r * 1.9, Color(0.96, 0.42, 0.12, a * 0.22))
			draw_circle(Vector2(ex, ey), r, Color(1.0, 0.82, 0.42, a * 0.85))

	# 5. Gentle central readability scrim so menu text stays crisp over the corridor
	var scrim_w := minf(w * 0.46, 540.0)
	var scrim_h := minf(h * 0.78, 560.0)
	var scrim_rect := Rect2((w - scrim_w) * 0.5, (h - scrim_h) * 0.5, scrim_w, scrim_h)
	draw_rect(scrim_rect, Color(0.02, 0.015, 0.025, 0.22))
