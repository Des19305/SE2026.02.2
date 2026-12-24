class_name InfernalOverlordSprites
extends RefCounted
## Dedicated pixel-art sprite and animation generator for the Floor 3 Boss:
## Infernal Overlord (Phase 1: Fire Demon with thin burning armor, 8-dir, no weapon)
## and Infernal Fortress (Phase 2: Stationary Living Fire Fortress, cast animations),
## plus a 6-stage Transformation animation between the two forms.
## Completely independent of Floor 1 and Floor 2 boss assets; deterministic and cached.

const FRAME_SIZE: int = 48

const DIRECTIONS: Array[StringName] = [
	&"e", &"ne", &"n", &"nw", &"w", &"sw", &"s", &"se",
]

# Palette: obsidian armor, crimson demon skin, molten magma core, white-gold fire
const C_OUTLINE := Color("#16080a")
const C_OBSIDIAN_DARK := Color("#23141a")
const C_OBSIDIAN_MID := Color("#3b2029")
const C_OBSIDIAN_LIGHT := Color("#5c343f")
const C_SKIN_DARK := Color("#6b1414")
const C_SKIN_MID := Color("#9e1f1b")
const C_SKIN_BRIGHT := Color("#c93224")
const C_MAGMA_DEEP := Color("#d94814")
const C_MAGMA_MID := Color("#ff7b1c")
const C_FLAME_GOLD := Color("#ffc83d")
const C_FLAME_CORE := Color("#fff5b8")
const C_SHADOW := Color(0.08, 0.02, 0.02, 0.50)

# Phase 2 dedicated blazing fortress palette (bright red, bright orange, pale yellow highlights)
const P2_OUTLINE := Color("#1f0708")
const P2_CRIMSON_DARK := Color("#5c1110")
const P2_CRIMSON_MID := Color("#991915")
const P2_RED_BRIGHT := Color("#e62e1f")
const P2_ORANGE_BRIGHT := Color("#ff7b14")
const P2_YELLOW_PALE := Color("#fff099")
const P2_YELLOW_HOT := Color("#fffce0")

static var _cache: Dictionary = {}


static func dir_to_name(vec: Vector2) -> StringName:
	if vec.is_zero_approx():
		return &"s"
	var angle := wrapf(vec.angle(), 0.0, TAU)
	var sector := int(round(angle / (TAU / 8.0))) % 8
	match sector:
		0:
			return &"e"
		1:
			return &"se"
		2:
			return &"s"
		3:
			return &"sw"
		4:
			return &"w"
		5:
			return &"nw"
		6:
			return &"n"
		_:
			return &"ne"


static func get_phase1_frame(action: StringName, dir_name: StringName, frame_index: int) -> ImageTexture:
	if _cache.is_empty():
		_build_all()
	var key := StringName("p1_%s_%s" % [action, dir_name])
	var frames: Array = _cache.get(key, _cache.get(&"p1_idle_s", []))
	if frames.is_empty():
		return null
	return frames[posmod(frame_index, frames.size())] as ImageTexture


static func get_phase2_frame(action: StringName, frame_index: int) -> ImageTexture:
	if _cache.is_empty():
		_build_all()
	var key := StringName("p2_%s" % [action])
	var frames: Array = _cache.get(key, _cache.get(&"p2_idle", []))
	if frames.is_empty():
		return null
	return frames[posmod(frame_index, frames.size())] as ImageTexture


static func get_transition_frame(progress: float) -> ImageTexture:
	if _cache.is_empty():
		_build_all()
	var frames: Array = _cache.get(&"transition", [])
	if frames.is_empty():
		return null
	var idx := clampi(int(floor(clampf(progress, 0.0, 0.999) * float(frames.size()))), 0, frames.size() - 1)
	return frames[idx] as ImageTexture


static func has_animation(anim_key: StringName) -> bool:
	if _cache.is_empty():
		_build_all()
	return _cache.has(anim_key) and not (_cache[anim_key] as Array).is_empty()


static func _build_all() -> void:
	for dir_name in DIRECTIONS:
		_cache[StringName("p1_idle_%s" % dir_name)] = _build_p1_anim(&"idle", dir_name, 4)
		_cache[StringName("p1_move_%s" % dir_name)] = _build_p1_anim(&"move", dir_name, 4)
		_cache[StringName("p1_windup_%s" % dir_name)] = _build_p1_anim(&"windup", dir_name, 4)
		_cache[StringName("p1_trail_dash_%s" % dir_name)] = _build_p1_anim(&"trail_dash", dir_name, 4)
		_cache[StringName("p1_wallbreaker_%s" % dir_name)] = _build_p1_anim(&"wallbreaker", dir_name, 4)
		_cache[StringName("p1_hit_%s" % dir_name)] = _build_p1_anim(&"hit", dir_name, 2)
		_cache[StringName("p1_death_%s" % dir_name)] = _build_p1_anim(&"death", dir_name, 4)

	_cache[&"transition"] = _build_transition_anim()

	_cache[&"p2_idle"] = _build_p2_anim(&"idle", 4)
	_cache[&"p2_barrage_windup"] = _build_p2_anim(&"barrage_windup", 4)
	_cache[&"p2_barrage_cast"] = _build_p2_anim(&"barrage_cast", 4)
	_cache[&"p2_pursuit_windup"] = _build_p2_anim(&"pursuit_windup", 4)
	_cache[&"p2_pursuit_cast"] = _build_p2_anim(&"pursuit_cast", 4)
	_cache[&"p2_hit"] = _build_p2_anim(&"hit", 2)
	_cache[&"p2_death"] = _build_p2_anim(&"death", 4)


static func _new_canvas() -> Image:
	var img := Image.create(FRAME_SIZE, FRAME_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


static func _fill_rect(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	for py in range(maxi(y, 0), mini(y + h, FRAME_SIZE)):
		for px in range(maxi(x, 0), mini(x + w, FRAME_SIZE)):
			img.set_pixel(px, py, col)


static func _fill_circle(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	var r2 := r * r
	for py in range(maxi(cy - r, 0), mini(cy + r + 1, FRAME_SIZE)):
		for px in range(maxi(cx - r, 0), mini(cx + r + 1, FRAME_SIZE)):
			var dx := px - cx
			var dy := py - cy
			if dx * dx + dy * dy <= r2:
				img.set_pixel(px, py, col)


static func _dir_offset(dir_name: StringName) -> Vector2i:
	match dir_name:
		&"e":
			return Vector2i(1, 0)
		&"ne":
			return Vector2i(1, -1)
		&"n":
			return Vector2i(0, -1)
		&"nw":
			return Vector2i(-1, -1)
		&"w":
			return Vector2i(-1, 0)
		&"sw":
			return Vector2i(-1, 1)
		&"s":
			return Vector2i(0, 1)
		&"se":
			return Vector2i(1, 1)
		_:
			return Vector2i(0, 1)


static func _build_p1_anim(action: StringName, dir_name: StringName, count: int) -> Array[ImageTexture]:
	var frames: Array[ImageTexture] = []
	var d := _dir_offset(dir_name)
	var facing_north := d.y < 0
	var lean_x := d.x * 2
	for i in count:
		var img := _new_canvas()
		var bob := (1 if i % 2 == 1 else 0) if action == &"idle" else (2 if i % 2 == 1 else 0)
		var dash_lean := 0
		if action == &"trail_dash":
			dash_lean = d.x * 3
		elif action == &"wallbreaker":
			dash_lean = d.x * 4
		elif action == &"windup":
			dash_lean = -d.x * 2

		if action == &"death":
			# Collapsing demon into embers
			var sink := i * 4
			_fill_rect(img, 12, 38, 24, 5, C_SHADOW)
			if i < 3:
				_fill_rect(img, 14 + i, 20 + sink, 20 - i * 2, 18 - sink / 2, C_SKIN_DARK)
				_fill_rect(img, 17 + i, 22 + sink, 14 - i * 2, 10 - sink / 3, C_MAGMA_DEEP)
			_fill_circle(img, 24, 34, 8 - i, C_MAGMA_MID)
			_fill_circle(img, 24, 34, 4 - i / 2, C_FLAME_GOLD)
			frames.append(ImageTexture.create_from_image(img))
			continue

		var ox := lean_x + dash_lean
		var oy := bob + (2 if action == &"wallbreaker" else 0)

		# Ground shadow
		_fill_rect(img, 12 + ox / 2, 41, 24, 4, C_SHADOW)

		# Fiery mantle / flame aura behind shoulders (no weapon)
		var flame_h := 5 + (i % 2) * 2 + (3 if action == &"wallbreaker" or action == &"windup" else 0)
		_fill_rect(img, 9 + ox, 14 + oy - flame_h / 2, 6, 12 + flame_h / 2, C_MAGMA_DEEP)
		_fill_rect(img, 33 + ox, 14 + oy - flame_h / 2, 6, 12 + flame_h / 2, C_MAGMA_DEEP)
		_fill_rect(img, 10 + ox, 15 + oy - flame_h / 2, 4, 8, C_MAGMA_MID)
		_fill_rect(img, 34 + ox, 15 + oy - flame_h / 2, 4, 8, C_MAGMA_MID)

		# Legs (stride during move/dash)
		var leg_l := (-2 if i == 1 else (2 if i == 3 else 0)) if (action == &"move" or action == &"trail_dash" or action == &"wallbreaker") else 0
		var leg_r := -leg_l
		_fill_rect(img, 16 + ox, 33 + leg_l, 5, 9, C_OUTLINE)
		_fill_rect(img, 17 + ox, 34 + leg_l, 3, 7, C_SKIN_DARK)
		_fill_rect(img, 17 + ox, 38 + leg_l, 3, 3, C_OBSIDIAN_MID)
		_fill_rect(img, 27 + ox, 33 + leg_r, 5, 9, C_OUTLINE)
		_fill_rect(img, 28 + ox, 34 + leg_r, 3, 7, C_SKIN_DARK)
		_fill_rect(img, 28 + ox, 38 + leg_r, 3, 3, C_OBSIDIAN_MID)

		# Demon torso with thin burning obsidian armor plates
		_fill_rect(img, 13 + ox, 16 + oy, 22, 18, C_OUTLINE)
		_fill_rect(img, 14 + ox, 17 + oy, 20, 16, C_SKIN_MID)
		# Thin burning armor breastplate (slender, magma-rimmed)
		_fill_rect(img, 16 + ox, 18 + oy, 16, 12, C_OBSIDIAN_DARK)
		_fill_rect(img, 17 + ox, 19 + oy, 14, 10, C_OBSIDIAN_MID)
		# Burning magma core veins
		_fill_rect(img, 22 + ox, 19 + oy, 4, 10, C_MAGMA_MID)
		_fill_rect(img, 23 + ox, 20 + oy, 2, 8, C_FLAME_GOLD)
		if action == &"windup" or action == &"wallbreaker":
			_fill_rect(img, 19 + ox, 22 + oy, 10, 3, C_FLAME_CORE)

		# Clawed arms (no weapon; raised during windup, swept back during dash)
		var arm_y := 18 + oy - (5 if action == &"windup" else 0)
		var arm_x_l := 9 + ox - (2 if action == &"windup" else 0)
		var arm_x_r := 35 + ox + (2 if action == &"windup" else 0)
		_fill_rect(img, arm_x_l, arm_y, 5, 11, C_SKIN_DARK)
		_fill_rect(img, arm_x_l + 1, arm_y + 1, 3, 7, C_SKIN_BRIGHT)
		_fill_rect(img, arm_x_l, arm_y + 9, 4, 3, C_FLAME_GOLD)
		_fill_rect(img, arm_x_r, arm_y, 5, 11, C_SKIN_DARK)
		_fill_rect(img, arm_x_r + 1, arm_y + 1, 3, 7, C_SKIN_BRIGHT)
		_fill_rect(img, arm_x_r + 1, arm_y + 9, 4, 3, C_FLAME_GOLD)

		# Head & sweeping demon horns
		var hx := 17 + ox + d.x
		var hy := 6 + oy
		_fill_rect(img, hx, hy, 14, 11, C_OUTLINE)
		_fill_rect(img, hx + 1, hy + 1, 12, 9, C_SKIN_MID)
		# Thin burning crown/brow plate
		_fill_rect(img, hx + 2, hy + 1, 10, 3, C_OBSIDIAN_LIGHT)
		# Curved horns
		_fill_rect(img, hx - 3, hy - 3, 4, 5, C_OBSIDIAN_DARK)
		_fill_rect(img, hx - 2, hy - 4, 2, 3, C_MAGMA_MID)
		_fill_rect(img, hx + 13, hy - 3, 4, 5, C_OBSIDIAN_DARK)
		_fill_rect(img, hx + 14, hy - 4, 2, 3, C_MAGMA_MID)
		# Eyes (hidden when facing strictly north)
		if not facing_north:
			var eye_shift := d.x * 2
			_fill_rect(img, hx + 3 + eye_shift, hy + 5, 3, 2, C_FLAME_CORE)
			_fill_rect(img, hx + 8 + eye_shift, hy + 5, 3, 2, C_FLAME_CORE)

		# Trail/Wallbreaker speed streaks
		if action == &"trail_dash" or action == &"wallbreaker":
			var streak_col := C_FLAME_GOLD if action == &"wallbreaker" else C_MAGMA_MID
			_fill_rect(img, 6 - d.x * 3, 20 + oy, 5, 2, streak_col)
			_fill_rect(img, 37 - d.x * 3, 24 + oy, 5, 2, streak_col)

		# Hit reaction flash tint
		if action == &"hit" and i == 0:
			_fill_rect(img, 16 + ox, 18 + oy, 16, 12, C_FLAME_CORE)

		frames.append(ImageTexture.create_from_image(img))
	return frames


static func _build_transition_anim() -> Array[ImageTexture]:
	var frames: Array[ImageTexture] = []
	for stage in 6:
		var img := _new_canvas()
		_fill_rect(img, 8, 40, 32, 5, C_SHADOW)
		if stage < 2:
			# Demon collapses into blazing magma vortex
			_fill_circle(img, 24, 26, 12 + stage * 2, C_MAGMA_DEEP)
			_fill_circle(img, 24, 26, 8 + stage, C_MAGMA_MID)
			_fill_circle(img, 24, 26, 4 + stage, C_FLAME_CORE)
			# Shattering thin armor shards flying outward
			_fill_rect(img, 8 - stage * 2, 16, 4, 4, C_OBSIDIAN_MID)
			_fill_rect(img, 36 + stage * 2, 16, 4, 4, C_OBSIDIAN_MID)
		elif stage < 4:
			# Obsidian fortress walls rising from the magma eruption
			var rise := (stage - 1) * 8
			_fill_circle(img, 24, 26, 16, C_MAGMA_MID)
			_fill_rect(img, 8, 42 - rise, 32, rise, C_OBSIDIAN_DARK)
			_fill_rect(img, 10, 42 - rise, 28, maxi(rise - 2, 2), C_OBSIDIAN_MID)
			_fill_circle(img, 24, 26, 7, C_FLAME_CORE)
		else:
			# Living Fire Fortress locking into full bastion form
			_draw_fortress_base(img, stage % 2, false, stage == 5)
		frames.append(ImageTexture.create_from_image(img))
	return frames


static func _draw_fortress_base(img: Image, pulse: int, barrage_glow: bool, pursuit_glow: bool) -> void:
	# Massive grounded shadow
	_fill_rect(img, 4, 41, 40, 5, C_SHADOW)
	# Outer blazing crimson-red bastion foundation (distinct fortress silhouette)
	_fill_rect(img, 6, 14, 36, 28, P2_OUTLINE)
	_fill_rect(img, 7, 15, 34, 26, P2_CRIMSON_DARK)
	_fill_rect(img, 9, 17, 30, 22, P2_CRIMSON_MID)
	# Glowing bright-red & orange burning armor panels
	_fill_rect(img, 10, 18, 28, 19, P2_RED_BRIGHT)
	_fill_rect(img, 12, 20, 24, 15, P2_CRIMSON_MID)
	# Corner battlements / blazing turrets
	_fill_rect(img, 4, 8, 9, 12, P2_OUTLINE)
	_fill_rect(img, 5, 9, 7, 10, P2_RED_BRIGHT)
	_fill_rect(img, 6, 10, 5, 4, P2_ORANGE_BRIGHT)
	_fill_rect(img, 35, 8, 9, 12, P2_OUTLINE)
	_fill_rect(img, 36, 9, 7, 10, P2_RED_BRIGHT)
	_fill_rect(img, 37, 10, 5, 4, P2_ORANGE_BRIGHT)
	# Central blazing crown spire
	_fill_rect(img, 19, 4 - pulse, 10, 12 + pulse, P2_OUTLINE)
	_fill_rect(img, 20, 5 - pulse, 8, 10 + pulse, P2_RED_BRIGHT)
	_fill_rect(img, 22, 6 - pulse, 4, 6 + pulse, P2_ORANGE_BRIGHT)
	_fill_rect(img, 23, 6 - pulse, 2, 3, P2_YELLOW_PALE)
	# Burning braziers on corner turrets (bright orange + pale yellow tips)
	var tip_col := P2_YELLOW_HOT if (barrage_glow or pursuit_glow) else P2_YELLOW_PALE
	_fill_rect(img, 5, 3 - pulse, 7, 6 + pulse, P2_ORANGE_BRIGHT)
	_fill_rect(img, 7, 4 - pulse, 3, 4, tip_col)
	_fill_rect(img, 36, 3 - pulse, 7, 6 + pulse, P2_ORANGE_BRIGHT)
	_fill_rect(img, 38, 4 - pulse, 3, 4, tip_col)
	# Intensely burning molten furnace core in the center
	var core_r := 8 + pulse + (2 if pursuit_glow else 0)
	_fill_circle(img, 24, 27, core_r, P2_RED_BRIGHT)
	_fill_circle(img, 24, 27, core_r - 2, P2_ORANGE_BRIGHT)
	_fill_circle(img, 24, 27, maxi(core_r - 4, 3), P2_YELLOW_PALE)
	_fill_circle(img, 24, 27, maxi(core_r - 6, 2), P2_YELLOW_HOT if (barrage_glow or pursuit_glow) else P2_YELLOW_PALE)
	# Bright orange & pale-yellow magma conduits along fortress walls
	_fill_rect(img, 9, 25, 7, 3, P2_ORANGE_BRIGHT)
	_fill_rect(img, 10, 26, 5, 1, P2_YELLOW_PALE)
	_fill_rect(img, 32, 25, 7, 3, P2_ORANGE_BRIGHT)
	_fill_rect(img, 33, 26, 5, 1, P2_YELLOW_PALE)
	_fill_rect(img, 23, 14, 2, 6, P2_ORANGE_BRIGHT)
	# Glowing fortress gate slits
	_fill_rect(img, 12, 34, 5, 6, P2_ORANGE_BRIGHT)
	_fill_rect(img, 13, 35, 3, 4, P2_YELLOW_PALE)
	_fill_rect(img, 31, 34, 5, 6, P2_ORANGE_BRIGHT)
	_fill_rect(img, 32, 35, 3, 4, P2_YELLOW_PALE)


static func _build_p2_anim(action: StringName, count: int) -> Array[ImageTexture]:
	var frames: Array[ImageTexture] = []
	for i in count:
		var img := _new_canvas()
		if action == &"death":
			# Fortress crumbling into molten rubble
			var collapse := i * 5
			_fill_rect(img, 4, 40, 40, 5, C_SHADOW)
			_fill_rect(img, 8 + i, 18 + collapse, 32 - i * 2, maxi(24 - collapse, 4), C_OBSIDIAN_DARK)
			_fill_circle(img, 24, 30 + i * 2, maxi(10 - i * 2, 2), C_MAGMA_MID)
			_fill_circle(img, 24, 30 + i * 2, maxi(5 - i, 1), C_FLAME_CORE)
			frames.append(ImageTexture.create_from_image(img))
			continue

		var pulse := i % 2
		var is_barrage := action == &"barrage_windup" or action == &"barrage_cast"
		var is_pursuit := action == &"pursuit_windup" or action == &"pursuit_cast"
		_draw_fortress_base(img, pulse, is_barrage, is_pursuit)

		if action == &"barrage_cast":
			# Radial firing vents flaring outward
			_fill_rect(img, 2, 25, 5, 4, C_FLAME_CORE)
			_fill_rect(img, 41, 25, 5, 4, C_FLAME_CORE)
			_fill_rect(img, 22, 1, 4, 5, C_FLAME_CORE)
		elif action == &"pursuit_cast":
			# Massive molten orb emerging from central furnace
			_fill_circle(img, 24, 27, 10, C_MAGMA_MID)
			_fill_circle(img, 24, 27, 6, C_FLAME_CORE)
		elif action == &"hit" and i == 0:
			_fill_rect(img, 9, 17, 30, 22, C_FLAME_CORE)

		frames.append(ImageTexture.create_from_image(img))
	return frames
