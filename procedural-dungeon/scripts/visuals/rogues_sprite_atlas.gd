class_name RoguesSpriteAtlas
extends RefCounted
## Safe loader and 32x32 AtlasTexture slicer for local 32rogues sprite sheets.
## Returns null cleanly when PNG files are absent (CI / headless / no-asset runs).

const TILE_SIZE: int = 32

const ROGUES_SHEET_PATH := "res://assets/32rogues/rogues.png"
const ITEMS_SHEET_PATH := "res://assets/32rogues/items.png"
const MONSTERS_SHEET_PATH := "res://assets/32rogues/monsters.png"

## 1.c. ranger in rogues.txt: row 1, col 3 (0-indexed: col=2, row=0).
const RANGER_REGION := Rect2(2 * TILE_SIZE, 0 * TILE_SIZE, TILE_SIZE, TILE_SIZE)
## 24.a. arrow in items.txt: row 24, col 1 (0-indexed: col=0, row=23).
const ARROW_REGION := Rect2(0 * TILE_SIZE, 23 * TILE_SIZE, TILE_SIZE, TILE_SIZE)
## 1.e. orc warchief in monsters.txt: row 1, col 5 (0-indexed: col=4, row=0).
const ORC_WARCHIEF_REGION := Rect2(4 * TILE_SIZE, 0 * TILE_SIZE, TILE_SIZE, TILE_SIZE)

## Arrow icon in items.png is oriented diagonally up-right (Vector2(1, -1)).
const ARROW_ICON_BASE_ANGLE: float = -PI * 0.25

static var _sheet_cache: Dictionary = {}


static func load_sheet(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _sheet_cache.has(path):
		var cached: Variant = _sheet_cache[path]
		if cached is Texture2D:
			return cached as Texture2D
		return null

	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		texture = ResourceLoader.load(path) as Texture2D
	elif FileAccess.file_exists(path):
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		if image != null and not image.is_empty():
			texture = ImageTexture.create_from_image(image)

	if texture != null:
		_sheet_cache[path] = texture
	return texture


static func create_atlas_texture(sheet_path: String, region: Rect2) -> AtlasTexture:
	var sheet := load_sheet(sheet_path)
	if sheet == null:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = region
	return atlas


static func get_region_for_player_class(player_class: String = "ranger") -> Rect2:
	match player_class.to_lower():
		"ranger", "":
			return RANGER_REGION
		_:
			return RANGER_REGION


static func get_player_atlas(player_class: String = "ranger") -> AtlasTexture:
	return create_atlas_texture(
		ROGUES_SHEET_PATH,
		get_region_for_player_class(player_class)
	)


static func get_arrow_atlas() -> AtlasTexture:
	return create_atlas_texture(ITEMS_SHEET_PATH, ARROW_REGION)


static func get_boss_atlas() -> AtlasTexture:
	return create_atlas_texture(MONSTERS_SHEET_PATH, ORC_WARCHIEF_REGION)


static func arrow_rotation_for_direction(dir: Vector2i) -> float:
	if dir == Vector2i.ZERO:
		return 0.0
	return Vector2(dir).angle() - ARROW_ICON_BASE_ANGLE


static func apply_nearest_filter(item: CanvasItem) -> void:
	if item != null:
		item.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


static func clear_cache() -> void:
	_sheet_cache.clear()
