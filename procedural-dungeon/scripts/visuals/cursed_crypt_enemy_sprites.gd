class_name CursedCryptEnemySprites
extends RefCounted
## Dedicated pixel-art sprite and animation generator for the three Floor 2
## Cursed Crypt enemies: Crypt Guard, Bone Archer, and Grave Witch.
## Produces independent 32x32 pixel-art frames with distinct silhouettes,
## equipment, proportions, and attack animations. Deterministic and cached.

const FRAME_SIZE: int = 32

# Shared dark outline
const C_OUTLINE := Color("#12101a")

# Crypt Guard palette: dark stone, muted gray, bone, restrained cursed-purple
const CG_ARMOR_DARK := Color("#2c2f38")
const CG_ARMOR_MID := Color("#4c5261")
const CG_ARMOR_LIGHT := Color("#7c8496")
const CG_BONE := Color("#d8d3c8")
const CG_PURPLE_DARK := Color("#3b2352")
const CG_PURPLE_GLOW := Color("#a855f7")
const CG_SWORD_DARK := Color("#5c6473")
const CG_SWORD_LIGHT := Color("#b8c2d4")
const CG_SWORD_EDGE := Color("#e2e8f0")

# Bone Archer palette: bone-white, weathered brown, cold-blue accents
const BA_BONE_LIGHT := Color("#ebe6dc")
const BA_BONE_SHADE := Color("#b5aea0")
const BA_CLOAK_DARK := Color("#423022")
const BA_CLOAK_MID := Color("#6b4c35")
const BA_BOW_WOOD := Color("#8a5e3b")
const BA_BOW_STRING := Color("#d6d0c4")
const BA_COLD_BLUE := Color("#5ec8ff")
const BA_COLD_BRIGHT := Color("#c4f4ff")

# Grave Witch palette: dark purple robe, toxic green + cursed purple energy
const GW_ROBE_DARK := Color("#231433")
const GW_ROBE_MID := Color("#3f225c")
const GW_ROBE_LIGHT := Color("#65388f")
const GW_STAFF_WOOD := Color("#4a3629")
const GW_TOXIC_DARK := Color("#1f7a44")
const GW_TOXIC_BRIGHT := Color("#4ade80")
const GW_CURSE_PURPLE := Color("#c084fc")
const GW_EYE_GLOW := Color("#86efac")

static var _cache: Dictionary = {}


static func get_frame(anim_name: StringName, frame_index: int) -> ImageTexture:
	if _cache.is_empty():
		_build_all()
	var frames: Array = _cache.get(anim_name, [])
	if frames.is_empty():
		return null
	return frames[posmod(frame_index, frames.size())] as ImageTexture


static func has_animation(anim_name: StringName) -> bool:
	if _cache.is_empty():
		_build_all()
	return _cache.has(anim_name) and not (_cache[anim_name] as Array).is_empty()


static func _build_all() -> void:
	# Crypt Guard
	_cache[&"crypt_guard_idle"] = _build_crypt_guard_anim(&"idle", 4)
	_cache[&"crypt_guard_move"] = _build_crypt_guard_anim(&"move", 4)
	_cache[&"crypt_guard_normal_windup"] = _build_crypt_guard_anim(&"normal_windup", 4)
	_cache[&"crypt_guard_slam_windup"] = _build_crypt_guard_anim(&"slam_windup", 4)
	_cache[&"crypt_guard_recovery"] = _build_crypt_guard_anim(&"recovery", 2)
	# Bone Archer
	_cache[&"bone_archer_idle"] = _build_bone_archer_anim(&"idle", 4)
	_cache[&"bone_archer_move"] = _build_bone_archer_anim(&"move", 4)
	_cache[&"bone_archer_single_windup"] = _build_bone_archer_anim(&"single_windup", 4)
	_cache[&"bone_archer_fan_windup"] = _build_bone_archer_anim(&"fan_windup", 4)
	_cache[&"bone_archer_shoot"] = _build_bone_archer_anim(&"shoot", 2)
	# Grave Witch
	_cache[&"grave_witch_idle"] = _build_grave_witch_anim(&"idle", 4)
	_cache[&"grave_witch_move"] = _build_grave_witch_anim(&"move", 4)
	_cache[&"grave_witch_cast"] = _build_grave_witch_anim(&"cast", 4)


static func _new_canvas() -> Image:
	var img := Image.create(FRAME_SIZE, FRAME_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


static func _px(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and x < FRAME_SIZE and y >= 0 and y < FRAME_SIZE:
		img.set_pixel(x, y, col)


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


# ==============================================================================
# 1. CRYPT GUARD — Heavy Undead Warrior with Oversized Greatsword
# ==============================================================================
static func _build_crypt_guard_anim(kind: StringName, count: int) -> Array[ImageTexture]:
	var frames: Array[ImageTexture] = []
	for i in count:
		var img := _new_canvas()
		var bob: int = 1 if (kind == &"idle" and (i == 1 or i == 2)) else 0
		var stride: int = 0
		if kind == &"move":
			bob = 1 if (i % 2 == 1) else 0
			stride = -1 if i == 1 else (1 if i == 3 else 0)
		var lean_y: int = 2 if kind == &"recovery" else 0
		var by: int = bob + lean_y

		# Heavy armored boots / greaves
		_fill_rect(img, 9 + stride, 25, 5, 5, C_OUTLINE)
		_fill_rect(img, 10 + stride, 26, 3, 3, CG_ARMOR_DARK)
		_fill_rect(img, 17 - stride, 25, 5, 5, C_OUTLINE)
		_fill_rect(img, 18 - stride, 26, 3, 3, CG_ARMOR_DARK)

		# Broad armored torso + cursed-purple tabard
		_fill_rect(img, 7, 13 + by, 17, 13, C_OUTLINE)
		_fill_rect(img, 8, 14 + by, 15, 11, CG_ARMOR_MID)
		_fill_rect(img, 9, 14 + by, 13, 3, CG_ARMOR_LIGHT)
		# Bone rib plate accent across chest
		_fill_rect(img, 11, 17 + by, 9, 1, CG_BONE)
		_fill_rect(img, 12, 19 + by, 7, 1, CG_BONE)
		# Tattered cursed-purple tabard
		_fill_rect(img, 13, 21 + by, 5, 5, CG_PURPLE_DARK)
		_fill_rect(img, 14, 21 + by, 3, 4, CG_PURPLE_GLOW)

		# Massive spiked pauldrons (distinct heavy silhouette)
		_fill_rect(img, 4, 12 + by, 6, 6, C_OUTLINE)
		_fill_rect(img, 5, 13 + by, 4, 4, CG_ARMOR_LIGHT)
		_px(img, 5, 11 + by, CG_BONE)
		_fill_rect(img, 21, 12 + by, 6, 6, C_OUTLINE)
		_fill_rect(img, 22, 13 + by, 4, 4, CG_ARMOR_LIGHT)
		_px(img, 25, 11 + by, CG_BONE)

		# Horned/cracked ancient iron helm with glowing purple eyes
		_fill_rect(img, 10, 5 + by, 11, 9, C_OUTLINE)
		_fill_rect(img, 11, 6 + by, 9, 7, CG_ARMOR_MID)
		_fill_rect(img, 12, 6 + by, 7, 2, CG_ARMOR_LIGHT)
		# Helm horns
		_fill_rect(img, 8, 4 + by, 3, 3, CG_BONE)
		_fill_rect(img, 20, 4 + by, 3, 3, CG_BONE)
		# Visor slit + cursed-purple eyes
		_fill_rect(img, 12, 9 + by, 7, 2, C_OUTLINE)
		_px(img, 13, 10 + by, CG_PURPLE_GLOW)
		_px(img, 17, 10 + by, CG_PURPLE_GLOW)

		# Oversized Greatsword positioned by animation state
		if kind == &"slam_windup":
			# Raised high overhead with cursed-purple energy crackling
			var lift: int = mini(i, 2)
			_draw_line_px(img, 15, 12 + by - lift, 15, 0, CG_SWORD_DARK, 3)
			_draw_line_px(img, 16, 11 + by - lift, 16, 1, CG_SWORD_EDGE, 1)
			_fill_rect(img, 11, 11 + by - lift, 9, 2, CG_ARMOR_LIGHT) # crossguard
			if i >= 2:
				_px(img, 13, 2, CG_PURPLE_GLOW)
				_px(img, 18, 4, CG_PURPLE_GLOW)
				_px(img, 14, 6, CG_PURPLE_GLOW)
		elif kind == &"normal_windup":
			# Pulled back horizontally/diagonally to the left
			var pull: int = mini(i, 2)
			_draw_line_px(img, 8 - pull, 16 + by, 1, 9 + by, CG_SWORD_DARK, 3)
			_draw_line_px(img, 8 - pull, 15 + by, 1, 8 + by, CG_SWORD_EDGE, 1)
			_fill_rect(img, 7 - pull, 14 + by, 3, 5, CG_ARMOR_LIGHT)
		elif kind == &"recovery":
			# Planted downward in front
			_draw_line_px(img, 23, 17 + by, 28, 29, CG_SWORD_DARK, 3)
			_draw_line_px(img, 24, 17 + by, 29, 29, CG_SWORD_LIGHT, 1)
			_fill_rect(img, 21, 16 + by, 5, 2, CG_ARMOR_LIGHT)
		else:
			# Idle / Move: huge greatsword held upright on right side
			var sway: int = 1 if (i == 1 or i == 2) else 0
			_draw_line_px(img, 25, 20 + by, 27 + sway, 4 + by, CG_SWORD_DARK, 3)
			_draw_line_px(img, 26, 19 + by, 28 + sway, 5 + by, CG_SWORD_EDGE, 1)
			_fill_rect(img, 23, 19 + by, 6, 2, CG_ARMOR_LIGHT)
			_fill_rect(img, 25, 21 + by, 2, 3, CG_PURPLE_DARK)

		frames.append(ImageTexture.create_from_image(img))
	return frames


# ==============================================================================
# 2. BONE ARCHER — Thin Skeletal Ranged Attacker with Visible Curved Bow
# ==============================================================================
static func _build_bone_archer_anim(kind: StringName, count: int) -> Array[ImageTexture]:
	var frames: Array[ImageTexture] = []
	for i in count:
		var img := _new_canvas()
		var bob: int = 1 if (kind == &"idle" and i == 2) else 0
		var stride: int = 0
		if kind == &"move":
			bob = 1 if (i % 2 == 1) else 0
			stride = -2 if i == 1 else (2 if i == 3 else 0)

		# Quiver with arrows on back (left side)
		_fill_rect(img, 6, 11 + bob, 4, 9, C_OUTLINE)
		_fill_rect(img, 7, 12 + bob, 2, 7, BA_CLOAK_MID)
		_px(img, 6, 10 + bob, BA_COLD_BLUE)
		_px(img, 8, 9 + bob, BA_COLD_BLUE)

		# Thin skeletal legs
		_fill_rect(img, 11 + stride, 22, 2, 7, C_OUTLINE)
		_fill_rect(img, 11 + stride, 23, 1, 5, BA_BONE_LIGHT)
		_fill_rect(img, 15 - stride, 22, 2, 7, C_OUTLINE)
		_fill_rect(img, 16 - stride, 23, 1, 5, BA_BONE_SHADE)

		# Slim skeletal ribcage + weathered brown hunter cloak
		_fill_rect(img, 10, 14 + bob, 8, 9, C_OUTLINE)
		_fill_rect(img, 11, 15 + bob, 6, 7, BA_CLOAK_DARK)
		# Exposed ribs in center
		_fill_rect(img, 12, 16 + bob, 4, 1, BA_BONE_LIGHT)
		_fill_rect(img, 12, 18 + bob, 4, 1, BA_BONE_SHADE)
		_fill_rect(img, 12, 20 + bob, 3, 1, BA_BONE_LIGHT)

		# Hooded skull with cold-blue eyes
		_fill_rect(img, 9, 5 + bob, 10, 9, C_OUTLINE)
		_fill_rect(img, 10, 6 + bob, 8, 3, BA_CLOAK_MID) # weathered hood top
		_fill_rect(img, 10, 9 + bob, 8, 4, BA_BONE_LIGHT) # skull face
		_px(img, 12, 10 + bob, C_OUTLINE)
		_px(img, 16, 10 + bob, C_OUTLINE)
		_px(img, 13, 10 + bob, BA_COLD_BLUE)
		_px(img, 17, 10 + bob, BA_COLD_BLUE)

		# Distinctive large curved recurve bow held on right side
		var draw_back: int = 0
		if kind == &"single_windup" or kind == &"fan_windup":
			draw_back = mini(i + 1, 3)
		var bx: int = 23
		# Bow limbs (curved arc)
		_draw_line_px(img, bx - 2, 8 + bob, bx + 2, 13 + bob, BA_BOW_WOOD, 2)
		_draw_line_px(img, bx + 2, 13 + bob, bx + 2, 19 + bob, BA_BOW_WOOD, 2)
		_draw_line_px(img, bx + 2, 19 + bob, bx - 2, 24 + bob, BA_BOW_WOOD, 2)
		# Bowstring (pulled back during wind-up)
		var str_x: int = bx - 2 - draw_back
		_draw_line_px(img, bx - 1, 9 + bob, str_x, 16 + bob, BA_BOW_STRING, 1)
		_draw_line_px(img, str_x, 16 + bob, bx - 1, 23 + bob, BA_BOW_STRING, 1)

		# Skeletal bow arm
		_draw_line_px(img, 17, 16 + bob, bx + 1, 16 + bob, BA_BONE_LIGHT, 1)

		# Nocked glowing cold-blue arrow(s)
		if kind == &"fan_windup":
			# 3 fanned glowing arrows!
			_draw_line_px(img, str_x, 16 + bob, bx + 6, 12 + bob, BA_COLD_BLUE, 1)
			_draw_line_px(img, str_x, 16 + bob, bx + 7, 16 + bob, BA_COLD_BRIGHT, 1)
			_draw_line_px(img, str_x, 16 + bob, bx + 6, 20 + bob, BA_COLD_BLUE, 1)
		elif kind == &"single_windup":
			_draw_line_px(img, str_x, 16 + bob, bx + 7, 16 + bob, BA_BONE_LIGHT, 1)
			_fill_rect(img, bx + 5, 15 + bob, 3, 3, BA_COLD_BRIGHT)
		elif kind != &"shoot":
			_draw_line_px(img, bx - 2, 16 + bob, bx + 5, 16 + bob, BA_BONE_SHADE, 1)
			_px(img, bx + 5, 16 + bob, BA_COLD_BLUE)

		frames.append(ImageTexture.create_from_image(img))
	return frames


# ==============================================================================
# 3. GRAVE WITCH — Floating Hooded Spellcaster with Magic Staff & Runes
# ==============================================================================
static func _build_grave_witch_anim(kind: StringName, count: int) -> Array[ImageTexture]:
	var frames: Array[ImageTexture] = []
	for i in count:
		var img := _new_canvas()
		# Floating hover bob (never touches bottom of 32x32 frame)
		var hover: int = -1 if (i == 1 or i == 2) else 0
		var cast_lift: int = -2 if kind == &"cast" else 0
		var hy: int = hover + cast_lift

		# Flared tattered floating robe (distinct triangular caster silhouette)
		_fill_rect(img, 9, 13 + hy, 12, 11, C_OUTLINE)
		_fill_rect(img, 7, 21 + hy, 16, 5, C_OUTLINE)
		_fill_rect(img, 10, 14 + hy, 10, 10, GW_ROBE_MID)
		_fill_rect(img, 8, 22 + hy, 14, 3, GW_ROBE_DARK)
		# Robe highlights & cursed trim
		_fill_rect(img, 14, 14 + hy, 2, 10, GW_ROBE_LIGHT)
		_px(img, 8, 25 + hy, GW_CURSE_PURPLE)
		_px(img, 13, 26 + hy, GW_TOXIC_BRIGHT)
		_px(img, 18, 25 + hy, GW_CURSE_PURPLE)

		# Pointed witch hood + shadowy face with glowing toxic-green eyes
		_fill_rect(img, 11, 3 + hy, 8, 10, C_OUTLINE)
		_fill_rect(img, 13, 2 + hy, 4, 3, GW_ROBE_LIGHT) # pointed hood peak
		_fill_rect(img, 12, 5 + hy, 6, 7, GW_ROBE_MID)
		_fill_rect(img, 12, 8 + hy, 6, 4, C_OUTLINE) # deep shadow under hood
		_px(img, 13, 10 + hy, GW_EYE_GLOW)
		_px(img, 16, 10 + hy, GW_EYE_GLOW)

		# Gnarled Magic Staff with glowing toxic-green & purple orb
		var sx: int = 24
		var staff_top: int = 5 + hy - (2 if kind == &"cast" else 0)
		_draw_line_px(img, sx, 25 + hy, sx, staff_top + 4, GW_STAFF_WOOD, 2)
		# Staff orb
		_fill_rect(img, sx - 2, staff_top, 5, 5, C_OUTLINE)
		_fill_rect(img, sx - 1, staff_top + 1, 3, 3, GW_TOXIC_DARK)
		_px(img, sx, staff_top + 2, GW_TOXIC_BRIGHT)
		if i % 2 == 0 or kind == &"cast":
			_px(img, sx - 1, staff_top + 1, GW_CURSE_PURPLE)
			_px(img, sx + 1, staff_top + 3, GW_TOXIC_BRIGHT)

		# Floating spectral runes / casting sigil
		if kind == &"cast":
			# Left hand raised conjuring a purple-green curse sigil
			_draw_line_px(img, 9, 16 + hy, 4, 11 + hy, GW_ROBE_LIGHT, 2)
			_fill_rect(img, 2, 7 + hy, 5, 5, GW_CURSE_PURPLE)
			_fill_rect(img, 3, 8 + hy, 3, 3, GW_TOXIC_BRIGHT)
			_px(img, 20, 4 + hy, GW_CURSE_PURPLE)
			_px(img, 28, 9 + hy, GW_TOXIC_BRIGHT)
		else:
			# Orbiting spectral rune sparks
			var r1x: int = 5 + (i % 2)
			var r1y: int = 12 + hy + (1 if i >= 2 else -1)
			_px(img, r1x, r1y, GW_CURSE_PURPLE)
			_px(img, r1x + 1, r1y, GW_TOXIC_BRIGHT)

		frames.append(ImageTexture.create_from_image(img))
	return frames
