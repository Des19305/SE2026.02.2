class_name ScreenTransition
extends CanvasLayer
## Black fade between screens (Issue #129): out, change behind the black, back in.
##
## Used strictly for actual screen changes (Main Menu <-> Main, a new floor, a
## restarted run). In-game modals, panels, and popups animate themselves.
## Never alters fixed ticks: Main holds its own timeline while it is covered.

const OVERLAY_NAME := "ScreenTransitionOverlay"
const DEFAULT_DURATION := 0.24
const REVEAL_DURATION := 0.45
## Long enough to read the floor name on the black screen.
const TITLE_HOLD := 0.75
## The opening story leaves on any key, or by itself after this long.
const STORY_HOLD := 15.0
const STORY_WIDTH := 900.0
## A frame longer than this is still loading: revealing during it would skip the fade.
const SETTLED_FRAME_SECONDS := 0.05
const MAX_SETTLE_FRAMES := 30
const TRANSITION_LAYER := 120
const PixelTheme := preload("res://assets/ui/pixel_ui_theme.tres")

## The black is about to lift and the picture behind it may start moving.
signal revealing

## Changes at once, without the fade. Headless runs have no picture to fade.
static var instant := DisplayServer.get_name() == "headless"

var _veil: ColorRect = null
var _tween: Tween = null
var _covering := false
var _titles: VBoxContainer
var _title: Label
var _subtitle: Label
var _story_box: VBoxContainer
var _story: Label
var _story_hint: Label
var _story_open := false
var _story_finished_callback: Callable = Callable()


func _init() -> void:
	name = OVERLAY_NAME
	layer = TRANSITION_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_veil = ColorRect.new()
	_veil.name = "BlackVeil"
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.anchor_right = 1.0
	_veil.anchor_bottom = 1.0
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.color = Color(0.0, 0.0, 0.0, 0.0)
	add_child(_veil)
	_titles = _add_box()
	_title = _add_title(_titles, 44, Color("#ffd65c"))
	_subtitle = _add_title(_titles, 26, Color("#e8dcc4"))
	_story_box = _add_box()
	_story_box.add_theme_constant_override("separation", 36)
	_story = _add_title(_story_box, 26, Color("#e8dcc4"))
	_story.custom_minimum_size.x = STORY_WIDTH
	_story.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_story_hint = _add_title(_story_box, 18, Color("#9a8c78"))
	visible = false


func _add_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.theme = PixelTheme
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.modulate.a = 0.0
	add_child(box)
	return box


func _add_title(box: VBoxContainer, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	box.add_child(label)
	return label


## Clicks and keys must not reach a screen that is on its way out.
func _input(event: InputEvent) -> void:
	if _covering:
		if _story_open and (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed() and not event.is_echo():
			_story_open = false
		get_viewport().set_input_as_handled()


static func ensure_overlay(tree: SceneTree) -> ScreenTransition:
	if tree == null or tree.root == null:
		return null
	var existing := tree.root.get_node_or_null(OVERLAY_NAME)
	if existing is ScreenTransition:
		return existing as ScreenTransition
	var overlay := ScreenTransition.new()
	tree.root.add_child(overlay)
	return overlay


## The overlay while it hides a change, null when the screen is visible.
static func covering_overlay(tree: SceneTree) -> ScreenTransition:
	if tree == null or tree.root == null:
		return null
	var overlay := tree.root.get_node_or_null(OVERLAY_NAME) as ScreenTransition
	return overlay if overlay != null and overlay._covering else null


static func change_scene_with_fade(
	tree: SceneTree,
	scene_path: String,
	duration: float = DEFAULT_DURATION
) -> Error:
	if tree == null:
		return ERR_UNCONFIGURED
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		return ERR_CANT_OPEN
	if instant:
		return tree.change_scene_to_file(scene_path)
	# Load first, so a broken scene is reported while the caller can still react.
	var scene := load(scene_path) as PackedScene
	if scene == null or not scene.can_instantiate():
		return ERR_CANT_OPEN
	run_covered(tree, func() -> void: tree.change_scene_to_packed(scene), duration)
	return OK


## Fades to black, runs [param change] behind it, then fades back in. Ignored
## while another change is still covered.
static func run_covered(tree: SceneTree, change: Callable, duration: float = DEFAULT_DURATION) -> void:
	if instant:
		change.call()
		return
	var overlay := ensure_overlay(tree)
	if overlay._covering:
		return
	overlay._cover_and_run(change, duration)


## Text on the black screen; it also keeps the black up long enough to read it.
func set_titles(title: String, subtitle: String = "") -> void:
	_title.text = title
	_subtitle.text = subtitle
	_subtitle.visible = not subtitle.is_empty()


## The opening story, read on the black screen before the titles.
## [param on_finished] is invoked only after the story is actually displayed and
## completes (either skipped by input or after [constant STORY_HOLD]).
func set_story(text: String, hint: String, on_finished: Callable = Callable()) -> void:
	_story.text = text
	_story_hint.text = hint
	_story_finished_callback = on_finished


func _complete_story_callback() -> void:
	var callback := _story_finished_callback
	_story_finished_callback = Callable()
	if callback.is_valid():
		callback.call()


func _tell_story() -> void:
	_story_open = true
	_start_tween().tween_property(_story_box, "modulate:a", 1.0, 0.5)
	var left := STORY_HOLD
	while _covering and _story_open and left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()
	_story_open = false
	if not _covering:
		return
	_complete_story_callback()
	_start_tween().tween_property(_story_box, "modulate:a", 0.0, 0.25)
	await _tween.finished


func _cover_and_run(change: Callable, duration: float) -> void:
	_kill_tween()
	_covering = true
	visible = true
	set_titles("")
	set_story("", "")
	_titles.modulate.a = 0.0
	_story_box.modulate.a = 0.0
	_start_tween().tween_property(_veil, "color:a", 1.0, maxf(duration, 0.01)) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _tween.finished
	await get_tree().process_frame
	if change.is_valid():
		change.call()
	await _wait_until_settled()
	if not _story.text.is_empty():
		await _tell_story()
	if not _title.text.is_empty():
		_start_tween().tween_property(_titles, "modulate:a", 1.0, 0.18)
		_tween.tween_interval(TITLE_HOLD)
		await _tween.finished
	_covering = false
	revealing.emit()
	_fade_out(REVEAL_DURATION, Tween.TRANS_SINE, Tween.EASE_IN_OUT)


## Building a screen stalls a frame or two, and a fade started there would be
## over before the first picture.
func _wait_until_settled() -> void:
	await get_tree().process_frame
	for i in MAX_SETTLE_FRAMES:
		await get_tree().process_frame
		if i > 0 and get_process_delta_time() < SETTLED_FRAME_SECONDS:
			return


func play_fade_from_black(duration: float = DEFAULT_DURATION) -> void:
	cancel_fade()
	if _veil == null:
		return
	visible = true
	_veil.position = Vector2.ZERO
	_veil.color = Color(0.0, 0.0, 0.0, 1.0)
	if not is_inside_tree():
		return
	_fade_out(maxf(duration, 0.01), Tween.TRANS_QUAD, Tween.EASE_OUT)


func _fade_out(duration: float, transition: Tween.TransitionType, easing: Tween.EaseType) -> void:
	_start_tween().tween_property(_veil, "color:a", 0.0, duration).set_trans(transition).set_ease(easing)
	_tween.parallel().tween_property(_titles, "modulate:a", 0.0, duration * 0.6)
	_tween.tween_callback(
		func() -> void:
			_tween = null
			visible = false
	)


func _start_tween() -> Tween:
	_kill_tween()
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	return _tween


func _kill_tween() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null


func cancel_fade() -> void:
	_kill_tween()
	_covering = false
	_story_open = false
	_story_finished_callback = Callable()
	if _veil != null:
		_veil.color = Color(0.0, 0.0, 0.0, 0.0)
		_titles.modulate.a = 0.0
		_story_box.modulate.a = 0.0
	if _story != null:
		_story.text = ""
	if _story_hint != null:
		_story_hint.text = ""
	visible = false


func get_veil_alpha() -> float:
	return _veil.color.a if _veil != null else 0.0


func get_veil_rect() -> ColorRect:
	return _veil
