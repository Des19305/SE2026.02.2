class_name MainMenuBackground
extends Control
## Lightweight procedural Dark Fantasy animated background for the Main Menu.
## Draws dungeon stone architecture, drifting atmospheric mist, flickering
## torchlight glow, and a bounded pool of rising embers with zero external
## asset dependencies. Respects reduced_motion and never blocks input.

const EMBER_COUNT := 36
const MIST_BAND_COUNT := 5

var reduced_motion: bool = false
var _time: float = 0.0
var _embers: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.seed = 0x5EED2026
	_init_embers()


func set_reduced_motion(enabled: bool) -> void:
	reduced_motion = enabled
	queue_redraw()


func _init_embers() -> void:
	_embers.clear()
	for i in EMBER_COUNT:
		_embers.append({
			"x": _rng.randf(),
			"y": _rng.randf(),
			"speed": _rng.randf_range(0.035, 0.095),
			"sway_amp": _rng.randf_range(0.004, 0.016),
			"sway_freq": _rng.randf_range(0.8, 2.2),
			"phase": _rng.randf_range(0.0, TAU),
			"radius": _rng.randf_range(1.5, 3.4),
			"alpha": _rng.randf_range(0.35, 0.85),
		})


func _process(delta: float) -> void:
	if not visible:
		return
	if reduced_motion:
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

	# 1. Deep obsidian dungeon backdrop
	draw_rect(Rect2(0.0, 0.0, w, h), Color(0.045, 0.035, 0.045, 1.0))

	# 2. Subtle layered stone horizon gradient bands
	var band_count := 8
	for i in band_count:
		var t := float(i) / float(band_count)
		var y0 := h * t
		var bh := h / float(band_count) + 1.0
		var shade := lerpf(0.03, 0.085, t * t)
		draw_rect(Rect2(0.0, y0, w, bh), Color(shade * 1.05, shade * 0.78, shade * 0.72, 1.0))

	# 3. Subtle gothic dungeon pillars / archway silhouettes
	var pillar_color := Color(0.025, 0.02, 0.028, 0.75)
	var pillar_w := maxf(w * 0.065, 42.0)
	draw_rect(Rect2(w * 0.07, 0.0, pillar_w, h), pillar_color)
	draw_rect(Rect2(w * 0.93 - pillar_w, 0.0, pillar_w, h), pillar_color)
	draw_rect(Rect2(0.0, 0.0, w, h * 0.08), pillar_color)

	# 4. Flickering warm torchlight glow on left and right pillars
	var flicker := 1.0 if reduced_motion else (0.9 + 0.1 * sin(_time * 4.7) * cos(_time * 2.3))
	var torch_left := Vector2(w * 0.14, h * 0.34)
	var torch_right := Vector2(w * 0.86, h * 0.34)
	var glow_radius := minf(w, h) * 0.28 * flicker
	for center in [torch_left, torch_right]:
		draw_circle(center, glow_radius, Color(0.82, 0.34, 0.09, 0.06))
		draw_circle(center, glow_radius * 0.55, Color(0.95, 0.48, 0.14, 0.08))
		draw_circle(center, glow_radius * 0.18, Color(1.0, 0.74, 0.32, 0.14))

	# 5. Drifting dungeon mist bands
	for i in MIST_BAND_COUNT:
		var fi := float(i)
		var mist_y := h * (0.28 + fi * 0.15)
		var drift := 0.0 if reduced_motion else sin(_time * (0.22 + fi * 0.07) + fi * 1.4) * (w * 0.08)
		var mist_w := w * (0.55 + 0.08 * fi)
		var mist_h := h * 0.09
		var mist_x := (w - mist_w) * 0.5 + drift
		draw_rect(Rect2(mist_x, mist_y, mist_w, mist_h), Color(0.22, 0.17, 0.24, 0.055))

	# 6. Rising glowing embers
	for ember in _embers:
		var ex := float(ember["x"]) * w
		if not reduced_motion:
			ex += sin(_time * float(ember["sway_freq"]) + float(ember["phase"])) * float(ember["sway_amp"]) * w
		var ey := float(ember["y"]) * h
		var r := float(ember["radius"])
		var fade := clampf(sin(clampf(float(ember["y"]), 0.0, 1.0) * PI), 0.0, 1.0)
		var a := float(ember["alpha"]) * fade
		if a > 0.02:
			draw_circle(Vector2(ex, ey), r * 2.1, Color(0.95, 0.38, 0.1, a * 0.28))
			draw_circle(Vector2(ex, ey), r, Color(1.0, 0.76, 0.34, a))

	# 7. Subtle dark vignette around edges for text readability
	draw_rect(Rect2(0.0, 0.0, w, h * 0.14), Color(0.015, 0.01, 0.018, 0.42))
	draw_rect(Rect2(0.0, h * 0.86, w, h * 0.14), Color(0.015, 0.01, 0.018, 0.52))
