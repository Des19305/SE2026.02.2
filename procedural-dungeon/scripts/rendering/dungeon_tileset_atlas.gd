class_name DungeonTilesetAtlas
extends RefCounted
## Shared sprite sheet definitions for 0x72's 16x16 DungeonTileset II v1.7 (CC0).
## Pixel regions come directly from assets/dungeontileset_ii/tile_list_v1.7.

const SHEET_PATH := "res://assets/dungeontileset_ii/0x72_DungeonTilesetII_v1.7.png"

# --- Map tiles (16x16 source pixels, scaled to 32x32 cells with NEAREST) ---
const WALL_MID := Rect2(32, 16, 16, 16)
const WALL_LEFT := Rect2(16, 16, 16, 16)
const WALL_RIGHT := Rect2(48, 16, 16, 16)
const WALL_HOLE_1 := Rect2(48, 32, 16, 16)
const WALL_HOLE_2 := Rect2(48, 48, 16, 16)
const WALL_BANNER_RED := Rect2(16, 32, 16, 16)
const WALL_BANNER_BLUE := Rect2(32, 32, 16, 16)
const WALL_BANNER_GREEN := Rect2(16, 48, 16, 16)
const WALL_BANNER_YELLOW := Rect2(32, 48, 16, 16)

const FLOOR_TILES: Array[Rect2] = [
	Rect2(16, 64, 16, 16),  # floor_1 (plain)
	Rect2(32, 64, 16, 16),  # floor_2
	Rect2(48, 64, 16, 16),  # floor_3
	Rect2(16, 80, 16, 16),  # floor_4
	Rect2(32, 80, 16, 16),  # floor_5
	Rect2(48, 80, 16, 16),  # floor_6
	Rect2(16, 96, 16, 16),  # floor_7
	Rect2(32, 96, 16, 16),  # floor_8
]

# --- Doors (32x32 source pixels) ---
const DOOR_CLOSED := Rect2(32, 240, 32, 32)  # doors_leaf_closed
const DOOR_OPEN := Rect2(80, 240, 32, 32)    # doors_leaf_open

# --- Room Props ---
const FLOOR_LADDER := Rect2(48, 96, 16, 16)
const FLOOR_STAIRS := Rect2(80, 192, 16, 16)
const CHEST_CLOSED := Rect2(304, 416, 16, 16)  # chest_full_open_anim_f0
const CHEST_OPEN := Rect2(336, 416, 16, 16)    # chest_full_open_anim_f2
const SKULL := Rect2(288, 432, 16, 16)
const CRATE := Rect2(288, 408, 16, 24)
const FLOOR_SPIKES_IDLE := Rect2(16, 192, 16, 16)
const FLOOR_SPIKES_LOW := Rect2(32, 192, 16, 16)
const FLASK_RED := Rect2(288, 352, 16, 16)
const FLASK_BLUE := Rect2(304, 352, 16, 16)
const FLASK_GREEN := Rect2(320, 352, 16, 16)
const FLASK_YELLOW := Rect2(336, 352, 16, 16)
const FLASK_BIG_RED := Rect2(288, 336, 16, 16)
const FLASK_BIG_BLUE := Rect2(304, 336, 16, 16)
const FLASK_BIG_YELLOW := Rect2(336, 336, 16, 16)
const BOMB := Rect2(288, 320, 16, 16)

# --- Player: Elf Ranger (16x28 source pixels) ---
const PLAYER_IDLE_FRAMES: Array[Rect2] = [
	Rect2(128, 36, 16, 28),
	Rect2(144, 36, 16, 28),
	Rect2(160, 36, 16, 28),
	Rect2(176, 36, 16, 28),
]
const PLAYER_RUN_FRAMES: Array[Rect2] = [
	Rect2(192, 36, 16, 28),
	Rect2(208, 36, 16, 28),
	Rect2(224, 36, 16, 28),
	Rect2(240, 36, 16, 28),
]
const PLAYER_HIT_FRAMES: Array[Rect2] = [Rect2(256, 36, 16, 28)]

# --- Projectile: Arrow (7x21 source pixels, pointing UP) ---
const WEAPON_ARROW := Rect2(324, 202, 7, 21)

# --- Enemies (distinct per archetype) ---
# CRAWLER -> Skeleton (16x16)
const SKELET_IDLE_FRAMES: Array[Rect2] = [
	Rect2(368, 88, 16, 16),
	Rect2(384, 88, 16, 16),
	Rect2(400, 88, 16, 16),
	Rect2(416, 88, 16, 16),
]
const SKELET_RUN_FRAMES: Array[Rect2] = [
	Rect2(432, 88, 16, 16),
	Rect2(448, 88, 16, 16),
	Rect2(464, 88, 16, 16),
	Rect2(480, 88, 16, 16),
]

# SPITTER -> Necromancer (16x23)
const NECROMANCER_FRAMES: Array[Rect2] = [
	Rect2(368, 225, 16, 23),
	Rect2(384, 225, 16, 23),
	Rect2(400, 225, 16, 23),
	Rect2(416, 225, 16, 23),
]

# RUSHER -> Wogol (16x23)
const WOGOL_IDLE_FRAMES: Array[Rect2] = [
	Rect2(368, 249, 16, 23),
	Rect2(384, 249, 16, 23),
	Rect2(400, 249, 16, 23),
	Rect2(416, 249, 16, 23),
]
const WOGOL_RUN_FRAMES: Array[Rect2] = [
	Rect2(432, 249, 16, 23),
	Rect2(448, 249, 16, 23),
	Rect2(464, 249, 16, 23),
	Rect2(480, 249, 16, 23),
]

# POISON_SLIME -> Swampy green slime (16x16)
const SWAMPY_FRAMES: Array[Rect2] = [
	Rect2(432, 112, 16, 16),
	Rect2(448, 112, 16, 16),
	Rect2(464, 112, 16, 16),
	Rect2(480, 112, 16, 16),
]

# EXPLODER -> Chort fiery demon (16x23)
const CHORT_IDLE_FRAMES: Array[Rect2] = [
	Rect2(368, 273, 16, 23),
	Rect2(384, 273, 16, 23),
	Rect2(400, 273, 16, 23),
	Rect2(416, 273, 16, 23),
]
const CHORT_RUN_FRAMES: Array[Rect2] = [
	Rect2(432, 273, 16, 23),
	Rect2(448, 273, 16, 23),
	Rect2(464, 273, 16, 23),
	Rect2(480, 273, 16, 23),
]

# BOSS -> Big Demon (32x36)
const BIG_DEMON_IDLE_FRAMES: Array[Rect2] = [
	Rect2(16, 428, 32, 36),
	Rect2(48, 428, 32, 36),
	Rect2(80, 428, 32, 36),
	Rect2(112, 428, 32, 36),
]
const BIG_DEMON_RUN_FRAMES: Array[Rect2] = [
	Rect2(144, 428, 32, 36),
	Rect2(176, 428, 32, 36),
	Rect2(208, 428, 32, 36),
	Rect2(240, 428, 32, 36),
]

static var _cached_texture: Texture2D = null
static var _load_attempted: bool = false


static func get_texture() -> Texture2D:
	if not _load_attempted:
		_load_attempted = true
		if ResourceLoader.exists(SHEET_PATH):
			_cached_texture = load(SHEET_PATH) as Texture2D
	return _cached_texture


static func clear_cache() -> void:
	_cached_texture = null
	_load_attempted = false
