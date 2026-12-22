extends Control

const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const PixelTheme := preload("res://scripts/ui/pixel_ui_theme.gd")
const L10n := preload("res://scripts/localization/l10n.gd")
const CLEAR_SECONDS := 1.2
const MAX_PORTRAITS := 8
## Lighter than the panel so dark enemies stay readable.
const SLOT_COLOR := Color("#5a4a48")
const PORTRAIT_SIZE := 28.0
const GAP := 4.0
const PADDING := 8.0
const FONT_SIZE := 20

var room_index := -1
var wave := 1
var entries: Dictionary = {}
var killed := 0
var shown_portraits := 0
var _clear_remaining := 0.0
var _player_panel: Control
var _minimap: Control
var _atlas: Texture2D
var _portrait_regions: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	theme = PixelTheme.load_shared_theme()
	_atlas = Atlas.get_texture()
	if _atlas != null:
		var sheet := _atlas.get_image()
		for archetype in Enemy.Archetype.values():
			var region := Enemy.get_archetype_frames(archetype)[0]
			var bounds := sheet.get_region(Rect2i(region)).get_used_rect()
			if bounds.has_area():
				_portrait_regions[region] = Rect2(region.position + Vector2(bounds.position), Vector2(bounds.size))
	L10n.connect_locale_changed(_on_locale_changed)
	hide()


func _exit_tree() -> void:
	L10n.disconnect_locale_changed(_on_locale_changed)


func setup(player_panel: Control, minimap: Control) -> void:
	_player_panel = player_panel
	_minimap = minimap


func reset() -> void:
	room_index = -1
	entries.clear()
	killed = 0
	shown_portraits = 0
	_clear_remaining = 0.0
	hide()


func start_room(index: int, enemies: Array) -> void:
	reset()
	room_index = index
	wave = 1
	show()
	set_wave(1, enemies)


func set_wave(number: int, enemies: Array) -> void:
	if room_index == -1:
		return
	if wave != number:
		entries.clear()
		killed = 0
	wave = number
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy is Enemy and not enemy is Boss \
				and enemy.is_alive() and not enemy.is_queued_for_deletion():
			add_enemy(enemy)
	_refresh()


func add_enemy(enemy: Enemy) -> void:
	var id := enemy.get_instance_id()
	if entries.has(id):
		return
	entries[id] = {"region": Enemy.get_archetype_frames(enemy.get_archetype())[0], "dead": false}
	_refresh()


func mark_removed(id: int) -> void:
	if entries.has(id) and not entries[id]["dead"]:
		entries[id]["dead"] = true
		killed += 1
		_refresh()


func discard_enemy(id: int) -> void:
	if not entries.has(id):
		return
	if entries[id]["dead"]:
		killed -= 1
	entries.erase(id)
	_refresh()


func room_cleared() -> void:
	room_index = -1
	_clear_remaining = CLEAR_SECONDS
	_refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	if _clear_remaining > 0.0:
		_clear_remaining = maxf(0.0, _clear_remaining - delta)
		if _clear_remaining == 0.0:
			reset()
			return
	# HUD width can change when a status message or a boon appears.
	_refresh()


func _on_locale_changed(_locale: String) -> void:
	_refresh()


func _heading() -> String:
	if _clear_remaining > 0.0:
		return L10n.t("hud.room_cleared")
	return "%s    %d/%d" % [L10n.t("hud.room_wave", [wave]), killed, entries.size()]


func _refresh() -> void:
	if not is_inside_tree() or not visible or _player_panel == null or _minimap == null:
		return
	var viewport_width := get_viewport_rect().size.x
	var font := get_theme_default_font()
	var heading_width := font.get_string_size(_heading(), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x + PADDING * 2.0
	var left := _player_panel.get_global_rect().end.x + PADDING
	var right := _minimap.get_global_rect().position.x - PADDING if _minimap.visible else viewport_width - PADDING
	var top := HUD.PLAYER_HUD_MARGIN_TOP
	if right - left < heading_width:
		left = PADDING
		right = viewport_width - PADDING
		top = _player_panel.get_global_rect().end.y + PADDING
		if _minimap.visible:
			top = maxf(top, _minimap.get_global_rect().end.y + PADDING)
	var available := maxf(right - left, 1.0)
	var count := entries.size()
	shown_portraits = mini(count, MAX_PORTRAITS) if _clear_remaining == 0.0 else 0
	var row_width := 0.0
	while shown_portraits >= 0 and _clear_remaining == 0.0:
		var overflow := count - shown_portraits
		row_width = shown_portraits * (PORTRAIT_SIZE + GAP)
		if overflow > 0:
			row_width += font.get_string_size("+%d" % overflow, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x + GAP
		row_width = maxf(0.0, row_width - GAP)
		if row_width + PADDING * 2.0 <= available or shown_portraits == 0:
			break
		shown_portraits -= 1
	var width := minf(available, maxf(heading_width, row_width + PADDING * 2.0))
	var height := 34.0 if _clear_remaining > 0.0 else 66.0
	var x := clampf((viewport_width - width) * 0.5, left, maxf(left, right - width))
	position = Vector2(roundf(x), roundf(top))
	size = Vector2(ceilf(width), height)
	queue_redraw()


func _draw() -> void:
	if not visible or size.x <= 0.0:
		return
	var font := get_theme_default_font()
	draw_style_box(theme.get_stylebox("panel", "PixelHudPanel"), Rect2(Vector2.ZERO, size))
	var heading_color := PixelTheme.COLOR_VICTORY if _clear_remaining > 0.0 else PixelTheme.COLOR_TEXT_TITLE
	draw_string(font, Vector2(0, 23), _heading(), HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, heading_color)
	if _clear_remaining > 0.0:
		return
	var overflow := entries.size() - shown_portraits
	var row_width := shown_portraits * (PORTRAIT_SIZE + GAP)
	if overflow > 0:
		row_width += font.get_string_size("+%d" % overflow, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x + GAP
	var x := roundf((size.x - maxf(0.0, row_width - GAP)) * 0.5)
	var ids := entries.keys()
	for i in shown_portraits:
		var entry: Dictionary = entries[ids[i]]
		var slot := Rect2(x, 30, PORTRAIT_SIZE, PORTRAIT_SIZE)
		draw_rect(slot, SLOT_COLOR)
		draw_rect(slot, PixelTheme.COLOR_BORDER_DARK, false, 1.0)
		var region: Rect2 = _portrait_regions.get(entry["region"], entry["region"])
		var sprite_size := region.size * minf((PORTRAIT_SIZE - 4.0) / region.size.x, (PORTRAIT_SIZE - 4.0) / region.size.y)
		var sprite_rect := Rect2((slot.get_center() - sprite_size * 0.5).round(), sprite_size.round())
		if _atlas != null:
			draw_texture_rect_region(_atlas, sprite_rect, region, Color(0.75, 0.7, 0.7) if entry["dead"] else Color.WHITE)
		if entry["dead"]:
			draw_line(slot.position + Vector2(4, 4), slot.end - Vector2(4, 4), PixelTheme.COLOR_DANGER, 2.0)
			draw_line(Vector2(slot.end.x - 4, slot.position.y + 4), Vector2(slot.position.x + 4, slot.end.y - 4), PixelTheme.COLOR_DANGER, 2.0)
		x += PORTRAIT_SIZE + GAP
	if overflow > 0:
		draw_string(font, Vector2(x, 50), "+%d" % overflow, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, PixelTheme.COLOR_TEXT_SUBTLE)
