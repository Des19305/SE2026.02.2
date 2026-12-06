class_name DungeonTilesetSprites
extends RefCounted
## Safe loader for 0x72 DungeonTileset II v1.7 (CC0 1.0) sprite frames.
## Uses 2x pixel-art scaling (16px base -> 32px cell) and TEXTURE_FILTER_NEAREST.
## Returns null / empty arrays cleanly when PNG files are absent.

const FRAMES_DIR := "res://assets/0x72_dungeon/frames/"
const PIXEL_SCALE: float = 2.0
const PLAYER_IDLE_FPS: float = 6.0
const PLAYER_RUN_FPS: float = 10.0
const BOSS_IDLE_FPS: float = 6.0

## weapon_arrow.png points straight up (Vector2(0, -1)).
const ARROW_BASE_ANGLE: float = -PI * 0.5

static var _texture_cache: Dictionary = {}


static func load_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _texture_cache.has(path):
		var cached: Variant = _texture_cache[path]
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
		_texture_cache[path] = texture
	return texture


static func load_frames(frame_names: Array) -> Array[Texture2D]:
	var frames: Array[Texture2D] = []
	for name in frame_names:
		var tex := load_texture(FRAMES_DIR + str(name))
		if tex != null:
			frames.append(tex)
	return frames


static func get_player_frame_names(
	_player_class: String = "ranger",
	state: String = "idle"
) -> Array[String]:
	match state:
		"run":
			return [
				"elf_m_run_anim_f0.png",
				"elf_m_run_anim_f1.png",
				"elf_m_run_anim_f2.png",
				"elf_m_run_anim_f3.png",
			]
		"hit":
			return ["elf_m_hit_anim_f0.png"]
		_:
			return [
				"elf_m_idle_anim_f0.png",
				"elf_m_idle_anim_f1.png",
				"elf_m_idle_anim_f2.png",
				"elf_m_idle_anim_f3.png",
			]


static func get_player_frames(
	player_class: String = "ranger",
	state: String = "idle"
) -> Array[Texture2D]:
	return load_frames(get_player_frame_names(player_class, state))


static func get_boss_frame_names(state: String = "idle") -> Array[String]:
	match state:
		"run":
			return [
				"big_demon_run_anim_f0.png",
				"big_demon_run_anim_f1.png",
				"big_demon_run_anim_f2.png",
				"big_demon_run_anim_f3.png",
			]
		_:
			return [
				"big_demon_idle_anim_f0.png",
				"big_demon_idle_anim_f1.png",
				"big_demon_idle_anim_f2.png",
				"big_demon_idle_anim_f3.png",
			]


static func get_boss_frames(state: String = "idle") -> Array[Texture2D]:
	return load_frames(get_boss_frame_names(state))


static func get_arrow_texture() -> Texture2D:
	return load_texture(FRAMES_DIR + "weapon_arrow.png")


static func arrow_rotation_for_direction(dir: Vector2i) -> float:
	if dir == Vector2i.ZERO:
		return 0.0
	return Vector2(dir).angle() - ARROW_BASE_ANGLE


static func apply_nearest_filter(item: CanvasItem) -> void:
	if item != null:
		item.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


static func clear_cache() -> void:
	_texture_cache.clear()
