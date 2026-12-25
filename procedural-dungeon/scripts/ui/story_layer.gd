class_name StoryLayer
extends CanvasLayer
## Tells the player what to do and why: the current goal under the player panel,
## and one line at a time from the dungeon itself or a first-time hint.
## Text only. It never reads input, never uses the run RNG and is not part of a
## run record, so replays stay the same.

const L10nScript := preload("res://scripts/localization/l10n.gd")
const ScreenTransitionScript := preload("res://scripts/ui/screen_transition.gd")
const PixelTheme := preload("res://scripts/ui/pixel_ui_theme.gd")

const FILE_NAME := "story.cfg"
const SECTION := "story"
const LINE_SECONDS := 5.0
const FADE_SECONDS := 0.35
const VOICE_COLOR := Color("#ff9a7a")
const HINT_COLOR := Color("#ffe9a8")
const GOAL_COLOR := Color("#ffd65c")

var goal_label: Label
var line_label: Label
var player_panel: Control

var _path := ""
var _memory := ConfigFile.new()
## [translation key, arguments] of the texts on screen, to follow the language.
var _goal: Array = []
var _line: Array = []
var _line_left := 0.0
var _queue: Array = []


func _init() -> void:
	name = "StoryLayer"
	goal_label = _add_label(18, GOAL_COLOR)
	line_label = _add_label(24, VOICE_COLOR)
	line_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	line_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	line_label.offset_top = -190.0
	line_label.offset_bottom = -118.0
	line_label.modulate.a = 0.0


func _ready() -> void:
	for label: Label in [goal_label, line_label]:
		label.theme = PixelTheme.load_shared_theme()
	L10nScript.connect_locale_changed(_on_locale_changed)


func _exit_tree() -> void:
	L10nScript.disconnect_locale_changed(_on_locale_changed)


func setup(folder: String, panel: Control) -> void:
	_path = folder.path_join(FILE_NAME)
	_memory = ConfigFile.new()
	_memory.load(_path)
	player_panel = panel


func _add_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.04, 0.95))
	label.add_theme_constant_override("outline_size", 6)
	add_child(label)
	return label


func _process(delta: float) -> void:
	if is_instance_valid(player_panel):
		var rect := player_panel.get_global_rect()
		goal_label.position = Vector2(rect.position.x + 2.0, rect.end.y + 6.0)
	# Nobody can read a line behind the black screen, so its time waits.
	if ScreenTransitionScript.covering_overlay(get_tree()) != null:
		return
	if _line_left <= 0.0:
		return
	_line_left -= delta
	line_label.modulate.a = clampf(minf(LINE_SECONDS - _line_left, _line_left) / FADE_SECONDS, 0.0, 1.0)
	if _line_left <= 0.0 and not _queue.is_empty():
		_show(_queue.pop_front())


func _on_locale_changed(_locale: String) -> void:
	_refresh()


func _refresh() -> void:
	goal_label.text = L10nScript.t("story.goal", [L10nScript.t(_goal[0], _goal[1])]) if not _goal.is_empty() else ""
	line_label.text = L10nScript.t(_line[0], _line[1]) if not _line.is_empty() else ""


func set_goal(key: String, args: Array = []) -> void:
	_goal = [key, args] if not key.is_empty() else []
	_refresh()


## A line from the dungeon. It replaces whatever is being said.
func say(key: String, args: Array = []) -> void:
	_queue.clear()
	_show([key, args, VOICE_COLOR])


## Explains something once per player, after the current line.
func hint_once(id: String) -> void:
	if not remember(id):
		return
	var entry := ["story.hint." + id, [], HINT_COLOR]
	if _line_left > 0.0:
		_queue.append(entry)
	else:
		_show(entry)


func _show(entry: Array) -> void:
	_line = entry
	_line_left = LINE_SECONDS
	line_label.modulate.a = 0.0
	line_label.add_theme_color_override("font_color", entry[2])
	_refresh()


func silence() -> void:
	_queue.clear()
	_line_left = 0.0
	line_label.modulate.a = 0.0
	set_goal("")


## True if an id has already been saved as seen. Does not modify disk state.
func has_seen(id: String) -> bool:
	return bool(_memory.get_value(SECTION, id, false))


## Marks an id as seen and saves it between games. Returns true if newly marked.
func mark_seen(id: String) -> bool:
	if has_seen(id):
		return false
	_memory.set_value(SECTION, id, true)
	_save()
	return true


## True the first time an id is seen; saved between games.
func remember(id: String) -> bool:
	return mark_seen(id)


func get_deaths() -> int:
	return int(_memory.get_value(SECTION, "deaths", 0))


func add_death() -> int:
	_memory.set_value(SECTION, "deaths", get_deaths() + 1)
	_save()
	return get_deaths()


## A lost story file only repeats the hints, so a failed write is not an error.
func _save() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_path.get_base_dir()))
	_memory.save(_path)
