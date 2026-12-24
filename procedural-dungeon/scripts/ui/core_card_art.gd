class_name CoreCardArt
extends RefCounted
## Pixel art of the core cards, put together from the dungeon's own tiles: a
## niche in the brick wall framed with the pale trim stones, two hanging banners
## and bronze studs. Built once per colour set and kept for the whole process.

const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")

## Card size in art pixels; the screen shows each as PIXEL x PIXEL.
const CARD := Vector2i(60, 80)
const PLAQUE := 22
const PIXEL := 4
const FRAME := 6

const OUTLINE := Color("#222222")
const STONE_LIGHT := Color("#d3bfa9")
const STONE := Color("#ab8f7c")
const STONE_DARK := Color("#7a5c53")
const NICHE := Color("#1f1814")
const WOOD: Array[Color] = [Color("#5b3a29"), Color("#4c2f22"), Color("#63402c")]

static var _cache: Dictionary = {}


static func card(banner: Rect2, metal: Color) -> Texture2D:
	var key := [banner, metal]
	if not _cache.has(key):
		_cache[key] = ImageTexture.create_from_image(_build_card(banner, metal))
	return _cache[key]


static func plaque(metal: Color) -> Texture2D:
	if not _cache.has(metal):
		_cache[metal] = ImageTexture.create_from_image(_build_plaque(metal))
	return _cache[metal]


static func _build_card(banner: Rect2, metal: Color) -> Image:
	var sheet := (load(Atlas.SHEET_PATH) as Texture2D).get_image()
	if sheet.is_compressed():
		sheet.decompress()
	var image := Image.create_empty(CARD.x, CARD.y, false, Image.FORMAT_RGBA8)
	for y in CARD.y:
		for x in CARD.x:
			image.set_pixel(x, y, _wall_pixel(sheet, banner, x - FRAME, y - FRAME))
	_draw_frame(image)
	var last := CARD - Vector2i.ONE * 7
	for corner in [Vector2i.ZERO, Vector2i(last.x, 0), Vector2i(0, last.y), last]:
		_draw_corner(image, corner, metal)
	return image


## Bricks sunk into shade so the text stays readable; banner cloth keeps its colour.
static func _wall_pixel(sheet: Image, banner: Rect2, x: int, y: int) -> Color:
	if x < 0 or y < 0:
		return OUTLINE
	var tile := Vector2i(x / 16, y / 16)
	var hangs := tile.y == 0 and tile.x != 1
	var region := banner if hangs else Atlas.WALL_MID
	var color := sheet.get_pixelv(Vector2i(region.position) + Vector2i(x % 16, y % 16))
	if hangs and color.s > 0.35 and color.v > 0.35:
		return color.darkened(0.12)
	var shade := NICHE.lerp(color, 0.34)
	# The lintel throws a shadow on the top bricks.
	if y < 3:
		shade = shade.darkened(0.45 - 0.12 * y)
	return Color(shade, 1.0)


static func _draw_frame(image: Image) -> void:
	for y in CARD.y:
		for x in CARD.x:
			var depth := mini(mini(x, CARD.x - 1 - x), mini(y, CARD.y - 1 - y))
			if depth >= FRAME:
				continue
			var color := STONE
			if depth == 0 or depth == FRAME - 1:
				color = OUTLINE
			else:
				# Blocks run along the nearest side, with a dark joint between them.
				var sideways := mini(y, CARD.y - 1 - y) == depth
				var along := x if sideways else y
				if (along + 2) % 12 == 0:
					color = OUTLINE
				elif depth == 1:
					color = STONE_LIGHT if y < CARD.y / 2 or not sideways else STONE_DARK
				elif depth == FRAME - 2:
					color = STONE_DARK
				elif (x * 7 + y * 13) % 29 == 0:
					color = STONE_DARK  # chips in the stone
			image.set_pixel(x, y, color)


static func _draw_corner(image: Image, at: Vector2i, metal: Color) -> void:
	for y in 7:
		for x in 7:
			var depth := mini(mini(x, 6 - x), mini(y, 6 - y))
			var color := OUTLINE
			if depth == 1:
				color = metal.lightened(0.3) if y == 1 or x == 1 else metal.darkened(0.35)
			elif depth == 2:
				color = metal
			elif depth == 3:
				color = metal.lightened(0.55)
			image.set_pixelv(at + Vector2i(x, y), color)


static func _build_plaque(metal: Color) -> Image:
	var image := Image.create_empty(PLAQUE, PLAQUE, false, Image.FORMAT_RGBA8)
	for y in PLAQUE:
		for x in PLAQUE:
			var dx := mini(x, PLAQUE - 1 - x)
			var dy := mini(y, PLAQUE - 1 - y)
			var depth := mini(mini(dx, dy), dx + dy - 2)
			if depth < 0:
				continue
			var color := OUTLINE
			if depth == 1:
				color = metal.lightened(0.2) if y < PLAQUE / 2 else metal.darkened(0.25)
			elif depth > 2:
				# Three planks with a dark gap and a little grain.
				color = WOOD[clampi((y - 3) / 6, 0, 2)]
				if (y - 3) % 6 == 5:
					color = color.darkened(0.45)
				elif (x * 5 + y * 11) % 17 == 0:
					color = color.darkened(0.18)
			image.set_pixel(x, y, color)
	return image
