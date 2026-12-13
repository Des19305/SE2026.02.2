class_name Staircase
extends Node2D
## Stairs down to the next floor. Main places one on the boss cell when the
## boss of a floor that is not the last one dies; stepping on it starts the
## next floor. Visual only: Main decides when the player has used it.

const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")

const FALLBACK_COLOR := Color("#4c566a")
const FALLBACK_STEP_COLOR := Color("#d8dee9")
const GLOW_COLOR := Color(0.92, 0.80, 0.55, 0.35)

var cell := Vector2i(-1, -1)
var _time := 0.0


func setup(p_cell: Vector2i) -> void:
	cell = p_cell
	position = Vector2(cell * DungeonGrid.CELL_SIZE) + Vector2.ONE * (DungeonGrid.CELL_SIZE * 0.5)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var tile_size := float(DungeonGrid.CELL_SIZE)
	var cell_rect := Rect2(Vector2.ONE * (-tile_size * 0.5), Vector2.ONE * tile_size)
	# Soft pulsing glow so the stairs are easy to spot after the boss fight.
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	draw_circle(Vector2.ZERO, tile_size * (0.55 + 0.1 * pulse), Color(GLOW_COLOR, GLOW_COLOR.a * (0.6 + 0.4 * pulse)))
	var sheet: Texture2D = null
	if get_parent() != null and "tileset" in get_parent():
		sheet = get_parent().get("tileset") as Texture2D
	if sheet == null:
		sheet = Atlas.get_texture()
	if sheet != null:
		draw_texture_rect_region(sheet, cell_rect, Atlas.FLOOR_STAIRS)
		return
	draw_rect(cell_rect.grow(-4.0), FALLBACK_COLOR)
	for step in 3:
		var y := cell_rect.position.y + 8.0 + step * 6.0
		draw_line(Vector2(cell_rect.position.x + 8.0 + step * 2.0, y),
			Vector2(cell_rect.end.x - 8.0 - step * 2.0, y), FALLBACK_STEP_COLOR, 2.0)
