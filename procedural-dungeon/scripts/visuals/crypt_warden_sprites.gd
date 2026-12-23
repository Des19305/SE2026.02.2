class_name CryptWardenSprites
extends RefCounted
## Dedicated pixel-art sprite and animation generator for The Crypt Warden.
## Produces independent 48x48 pixel-art frames for Phase 1 (Armored Warden),
## Phase 2 (Unbound Warden), and the 6-stage Phase Transition (1.5s).
## Zero dependency on Floor 1 Big Demon sprites; purely deterministic and cached.

const FRAME_SIZE: int = 48

# Palette: dark blue, cold blue, dark purple, spectral cyan, soul-flame blue
const C_OUTLINE := Color("#121024")
const C_ARMOR_DARK := Color("#2a324b")
const C_ARMOR_MID := Color("#465370")
const C_ARMOR_LIGHT := Color("#7689a8")
const C_CLOAK_DARK := Color("#1f1638")
const C_CLOAK_MID := Color("#36255e")
const C_SOUL_DEEP := Color("#1f5a99")
const C_SOUL_CYAN := Color("#5ec8ff")
const C_SOUL_BRIGHT := Color("#c4f4ff")
const C_SWORD_IRON := Color("#9fb2c9")
const C_SWORD_EDGE := Color("#7ad8ff")
const C_FLAME_CORE := Color("#e2fbff")
const C_FLAME_MID := Color("#69d2ff")
const C_FLAME_OUTER := Color("#3a66cc")

static var _cache: Dictionary = {}


static func get_frame(anim_name: StringName, frame_index: int) -> ImageTexture:
	if _cache.is_empty():
		_build_all()
	var frames: Array = _cache.get(anim_name, _cache.get(&"p1_idle", []))
	if frames.is_empty():
		return null
	return frames[posmod(frame_index, frames.size())] as ImageTexture


static func has_animation(anim_name: StringName) -> bool:
	if _cache.is_empty():
		_build_all()
	return _cache.has(anim_name) and not (_cache[anim_name] as Array).is_empty()


static func _build_all() -> void:
	_cache[&"p1_idle"] = _build_phase1_anim(&"idle", 4)
	_cache[&"p1_move"] = _build_phase1_anim(&"move", 4)
	_cache[&"p1_slash"] = _build_phase1_anim(&"slash", 6)
	_cache[&"p1_slam"] = _build_phase1_anim(&"slam", 4)
	_cache[&"p2_idle"] = _build_phase2_anim(&"idle", 4)
	_cache[&"p2_move"] = _build_phase2_anim(&"move", 4)
	_cache[&"p2_slash"] = _build_phase2_anim(&"slash", 6)
	_cache[&"p2_slam"] = _build_phase2_anim(&"slam", 4)
	_cache[&"transition"] = _build_transition_anim()


static func _new_canvas() -> Image:
	var img := Image.create(FRAME_SIZE, FRAME_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


static func _fill_rect(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	for py in range(maxi(y, 0), mini(y + h, FRAME_SIZE)):
		for px in range(maxi(x, 0), mini(x + w, FRAME_SIZE)):
			img.set_pixel(px, py, col)


static func _draw_line_px(img: Image, x0: int, y0: int, x1: int, y1: int, col: Color, thickness: int = 1) -> void:
	var steps := maxi(absi(x1 - x0), absi(y1 - y0))
	if steps == 0:
		_fill_rect(img, x0, y0, thickness, thickness, col)
		return
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var px := int(round(lerpf(float(x0), float(x1), t)))
		var py := int(round(lerpf(float(y0), float(y1), t)))
		_fill_rect(img, px, py, thickness, thickness, col)


static func _build_phase1_anim(kind: StringName, count: int) -> Array[ImageTexture]:
	var frames: Array[ImageTexture] = []
	for i in count:
		var img := _new_canvas()
		var bob := (1 if i % 2 == 1 else 0) if kind == &"idle" else (2 if i % 2 == 1 else 0)
		var leg_l := (-2 if i == 1 else (2 if i == 3 else 0)) if kind == &"move" else 0
		var leg_r := -leg_l

		# Ground shadow
		_fill_rect(img, 14, 42, 20, 4, Color(0.05, 0.05, 0.12, 0.45))
		# Cloak back
		_fill_rect(img, 13, 18 + bob, 22, 22, C_CLOAK_DARK)
		_fill_rect(img, 15, 20 + bob, 18, 19, C_CLOAK_MID)
		# Armored legs
		_fill_rect(img, 16, 34 + leg_l, 6, 9, C_ARMOR_DARK)
		_fill_rect(img, 17, 35 + leg_l, 4, 7, C_ARMOR_MID)
		_fill_rect(img, 26, 34 + leg_r, 6, 9, C_ARMOR_DARK)
		_fill_rect(img, 27, 35 + leg_r, 4, 7, C_ARMOR_MID)
		# Armored torso & pauldrons
		_fill_rect(img, 13, 17 + bob, 22, 18, C_OUTLINE)
		_fill_rect(img, 14, 18 + bob, 20, 16, C_ARMOR_DARK)
		_fill_rect(img, 16, 19 + bob, 16, 12, C_ARMOR_MID)
		_fill_rect(img, 18, 20 + bob, 12, 3, C_ARMOR_LIGHT)
		# Pauldrons
		_fill_rect(img, 10, 16 + bob, 7, 8, C_ARMOR_DARK)
		_fill_rect(img, 11, 17 + bob, 5, 5, C_ARMOR_LIGHT)
		_fill_rect(img, 31, 16 + bob, 7, 8, C_ARMOR_DARK)
		_fill_rect(img, 32, 17 + bob, 5, 5, C_ARMOR_LIGHT)
		# Soul glow slit in chestplate
		_fill_rect(img, 22, 22 + bob, 4, 7, C_SOUL_DEEP)
		_fill_rect(img, 23, 23 + bob, 2, 5, C_SOUL_CYAN)
		# Helm & horns
		_fill_rect(img, 17, 7 + bob, 14, 11, C_OUTLINE)
		_fill_rect(img, 18, 8 + bob, 12, 9, C_ARMOR_MID)
		_fill_rect(img, 20, 8 + bob, 8, 3, C_ARMOR_LIGHT)
		_fill_rect(img, 15, 5 + bob, 3, 5, C_ARMOR_DARK)
		_fill_rect(img, 30, 5 + bob, 3, 5, C_ARMOR_DARK)
		# Glowing cold-blue visor eyes
		_fill_rect(img, 20, 12 + bob, 3, 2, C_SOUL_CYAN)
		_fill_rect(img, 25, 12 + bob, 3, 2, C_SOUL_CYAN)

		# Soul Sword (pose varies by animation; 6-frame 180-deg sweep for Slash)
		match kind:
			&"slash":
				if i == 0:
					# Wind-up 1: draw sword back high
					_draw_line_px(img, 32, 20, 40, 6, C_SWORD_IRON, 3)
					_draw_line_px(img, 33, 20, 41, 6, C_SWORD_EDGE, 1)
				elif i == 1:
					# Wind-up 2: coiled peak with spectral charge
					_draw_line_px(img, 30, 18, 36, 4, C_SWORD_IRON, 3)
					_draw_line_px(img, 31, 18, 37, 4, C_SOUL_BRIGHT, 2)
				elif i == 2:
					# Active sweep start (-75 deg -> upper-forward)
					_draw_line_px(img, 31, 21, 45, 11, C_SWORD_IRON, 3)
					_draw_line_px(img, 31, 20, 45, 10, C_SOUL_BRIGHT, 2)
					_draw_line_px(img, 36, 6, 45, 11, C_SOUL_CYAN, 2)
				elif i == 3:
					# Active sweep mid (0 deg -> full horizontal extension)
					_draw_line_px(img, 30, 24, 46, 23, C_SWORD_IRON, 3)
					_draw_line_px(img, 30, 23, 46, 22, C_SOUL_BRIGHT, 2)
					_draw_line_px(img, 44, 12, 46, 23, C_SOUL_CYAN, 2)
				elif i == 4:
					# Active sweep finish (+75 deg -> lower-forward arc)
					_draw_line_px(img, 26, 27, 44, 38, C_SWORD_IRON, 3)
					_draw_line_px(img, 26, 26, 44, 37, C_SOUL_BRIGHT, 2)
					_draw_line_px(img, 45, 24, 44, 38, C_SOUL_CYAN, 2)
				else:
					# Recovery: follow-through lowered guard
					_draw_line_px(img, 30, 28, 39, 39, C_SWORD_IRON, 2)
					_draw_line_px(img, 31, 28, 40, 39, C_SWORD_EDGE, 1)
			&"slam":
				if i <= 1:
					_draw_line_px(img, 24, 16, 24, 2, C_SWORD_IRON, 3)
					_draw_line_px(img, 25, 16, 25, 2, C_SOUL_CYAN, 1)
				else:
					_draw_line_px(img, 24, 24, 24, 43, C_SWORD_IRON, 3)
					_draw_line_px(img, 25, 24, 25, 43, C_SOUL_BRIGHT, 2)
					_fill_rect(img, 18, 40, 12, 3, C_SOUL_CYAN)
			_:
				_draw_line_px(img, 35, 24 + bob, 43, 14 + bob, C_SWORD_IRON, 2)
				_draw_line_px(img, 36, 24 + bob, 44, 14 + bob, C_SWORD_EDGE, 1)

		frames.append(ImageTexture.create_from_image(img))
	return frames


static func _build_phase2_anim(kind: StringName, count: int) -> Array[ImageTexture]:
	var frames: Array[ImageTexture] = []
	for i in count:
		var img := _new_canvas()
		var hover := -2 + (i % 2) * 2
		var sway := (-1 if i == 1 else (1 if i == 3 else 0))

		# Spectral ground glow (floating, no heavy boots)
		_fill_rect(img, 15, 41, 18, 4, Color(0.25, 0.58, 0.95, 0.38))
		# Tattered floating dark-purple spectral cloak
		_fill_rect(img, 14 + sway, 16 + hover, 20, 22, C_CLOAK_DARK)
		_fill_rect(img, 16 + sway, 18 + hover, 16, 18, C_CLOAK_MID)
		# Floating spectral wisps at bottom
		_fill_rect(img, 16 + sway, 36 + hover, 4, 4, C_SOUL_DEEP)
		_fill_rect(img, 22 - sway, 37 + hover, 4, 5, C_SOUL_CYAN)
		_fill_rect(img, 28 + sway, 36 + hover, 4, 4, C_SOUL_DEEP)
		# Exposed Unbound Soul Torso (armor is gone!)
		_fill_rect(img, 17, 17 + hover, 14, 15, C_SOUL_DEEP)
		_fill_rect(img, 19, 19 + hover, 10, 11, C_SOUL_CYAN)
		_fill_rect(img, 21, 21 + hover, 6, 7, C_SOUL_BRIGHT)
		# Spectral crown & blazing eyes
		_fill_rect(img, 18, 7 + hover, 12, 10, C_CLOAK_DARK)
		_fill_rect(img, 19, 8 + hover, 10, 8, C_SOUL_DEEP)
		_fill_rect(img, 18, 4 + hover, 2, 4, C_SOUL_CYAN)
		_fill_rect(img, 23, 3 + hover, 2, 5, C_SOUL_BRIGHT)
		_fill_rect(img, 28, 4 + hover, 2, 4, C_SOUL_CYAN)
		_fill_rect(img, 20, 11 + hover, 3, 2, C_FLAME_CORE)
		_fill_rect(img, 25, 11 + hover, 3, 2, C_FLAME_CORE)

		# Blazing Soul-Flame Sword (6-frame 180-deg sweep for Slash)
		match kind:
			&"slash":
				if i == 0:
					_draw_line_px(img, 31, 19 + hover, 41, 4 + hover, C_FLAME_OUTER, 4)
					_draw_line_px(img, 32, 19 + hover, 41, 5 + hover, C_FLAME_CORE, 2)
				elif i == 1:
					_draw_line_px(img, 29, 17 + hover, 36, 2 + hover, C_FLAME_OUTER, 5)
					_draw_line_px(img, 30, 17 + hover, 36, 3 + hover, C_FLAME_CORE, 2)
				elif i == 2:
					_draw_line_px(img, 30, 20 + hover, 46, 9 + hover, C_FLAME_OUTER, 5)
					_draw_line_px(img, 31, 20 + hover, 46, 9 + hover, C_FLAME_CORE, 2)
					_draw_line_px(img, 36, 3 + hover, 46, 9 + hover, C_FLAME_MID, 3)
				elif i == 3:
					_draw_line_px(img, 28, 23 + hover, 46, 21 + hover, C_FLAME_OUTER, 5)
					_draw_line_px(img, 29, 23 + hover, 46, 21 + hover, C_FLAME_CORE, 2)
					_draw_line_px(img, 44, 10 + hover, 46, 21 + hover, C_FLAME_MID, 3)
				elif i == 4:
					_draw_line_px(img, 24, 26 + hover, 45, 39 + hover, C_FLAME_OUTER, 5)
					_draw_line_px(img, 25, 26 + hover, 45, 39 + hover, C_FLAME_CORE, 2)
					_draw_line_px(img, 45, 22 + hover, 45, 39 + hover, C_FLAME_MID, 3)
				else:
					_draw_line_px(img, 30, 26 + hover, 41, 38 + hover, C_FLAME_MID, 3)
					_draw_line_px(img, 31, 26 + hover, 41, 38 + hover, C_FLAME_CORE, 1)
			&"slam":
				if i <= 1:
					_draw_line_px(img, 24, 15 + hover, 24, 1, C_FLAME_OUTER, 5)
					_draw_line_px(img, 24, 15 + hover, 24, 2, C_FLAME_CORE, 2)
				else:
					_draw_line_px(img, 24, 22 + hover, 24, 44, C_FLAME_OUTER, 5)
					_draw_line_px(img, 24, 22 + hover, 24, 44, C_FLAME_CORE, 2)
					_fill_rect(img, 14, 39, 20, 4, C_SOUL_BRIGHT)
			_:
				_draw_line_px(img, 34, 22 + hover, 45, 8 + hover + (i % 2), C_FLAME_OUTER, 4)
				_draw_line_px(img, 35, 22 + hover, 45, 9 + hover + (i % 2), C_FLAME_MID, 2)
				_draw_line_px(img, 36, 21 + hover, 44, 10 + hover + (i % 2), C_FLAME_CORE, 1)

		frames.append(ImageTexture.create_from_image(img))
	return frames


## 6-stage continuous Phase Transition animation (fits 1.5s gameplay duration):
## 0: Armor crack, 1: Armor break, 2: Armor dissolve,
## 3: Soul awakening, 4: Sword transformation, 5: Phase 2 reveal.
static func _build_transition_anim() -> Array[ImageTexture]:
	var frames: Array[ImageTexture] = []
	for stage in 6:
		var img := _new_canvas()
		if stage == 0:
			# Armor crack: Phase 1 armor with bright cyan fissures
			_fill_rect(img, 14, 18, 20, 16, C_ARMOR_DARK)
			_fill_rect(img, 18, 8, 12, 9, C_ARMOR_MID)
			_draw_line_px(img, 16, 20, 30, 30, C_SOUL_BRIGHT, 1)
			_draw_line_px(img, 30, 19, 18, 32, C_SOUL_CYAN, 1)
		elif stage == 1:
			# Armor break: plates splitting outward
			_fill_rect(img, 9, 16, 7, 12, C_ARMOR_MID)
			_fill_rect(img, 32, 16, 7, 12, C_ARMOR_MID)
			_fill_rect(img, 18, 17, 12, 16, C_SOUL_DEEP)
			_fill_rect(img, 20, 19, 8, 12, C_SOUL_CYAN)
			_fill_rect(img, 19, 8, 10, 9, C_SOUL_DEEP)
		elif stage == 2:
			# Armor dissolve: fading fragments + purple/cyan mist
			_fill_rect(img, 6, 22, 4, 5, Color(C_ARMOR_LIGHT, 0.55))
			_fill_rect(img, 38, 20, 4, 5, Color(C_ARMOR_LIGHT, 0.55))
			_fill_rect(img, 16, 15, 16, 20, C_CLOAK_MID)
			_fill_rect(img, 19, 18, 10, 14, C_SOUL_CYAN)
		elif stage == 3:
			# Soul awakening: intense spectral core flare
			_fill_rect(img, 14, 12, 20, 24, Color(C_SOUL_CYAN, 0.45))
			_fill_rect(img, 18, 16, 12, 16, C_SOUL_BRIGHT)
			_fill_rect(img, 20, 8, 8, 8, C_FLAME_CORE)
		elif stage == 4:
			# Sword transformation: blazing soul-flame ignition
			_fill_rect(img, 16, 16, 16, 20, C_CLOAK_MID)
			_fill_rect(img, 19, 18, 10, 12, C_SOUL_CYAN)
			_fill_rect(img, 19, 8, 10, 8, C_SOUL_DEEP)
			_draw_line_px(img, 32, 24, 46, 4, C_FLAME_OUTER, 6)
			_draw_line_px(img, 33, 24, 46, 5, C_FLAME_CORE, 3)
		else:
			# Phase 2 reveal
			return frames + [_build_phase2_anim(&"idle", 1)[0]]
		frames.append(ImageTexture.create_from_image(img))
	return frames
