class_name ScreenTransition
extends CanvasLayer
## Non-blocking fade-to-black screen transition helper (Issue #129).
##
## Used strictly for actual screen / scene transitions (e.g., Main Menu <-> Main).
## In-game modals, panels, and popups preserve lightweight open/close behavior.
## Never blocks mouse/keyboard input (MOUSE_FILTER_IGNORE) and never alters fixed ticks.

const OVERLAY_NAME := "ScreenTransitionOverlay"
const DEFAULT_DURATION := 0.24
const TRANSITION_LAYER := 120

var _veil: ColorRect = null
var _tween: Tween = null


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
	visible = false


static func ensure_overlay(tree: SceneTree) -> ScreenTransition:
	if tree == null or tree.root == null:
		return null
	var existing := tree.root.get_node_or_null(OVERLAY_NAME)
	if existing is ScreenTransition:
		return existing as ScreenTransition
	var overlay := ScreenTransition.new()
	tree.root.add_child(overlay)
	return overlay


static func change_scene_with_fade(
	tree: SceneTree,
	scene_path: String,
	duration: float = DEFAULT_DURATION
) -> Error:
	if tree == null:
		return ERR_UNCONFIGURED
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		return ERR_CANT_OPEN
	var overlay := ensure_overlay(tree)
	var err := tree.change_scene_to_file(scene_path)
	if err != OK:
		if overlay != null:
			overlay.cancel_fade()
		return err
	if overlay != null:
		overlay.play_fade_from_black(duration)
	return OK


func play_fade_from_black(duration: float = DEFAULT_DURATION) -> void:
	cancel_fade()
	if _veil == null:
		return
	visible = true
	_veil.position = Vector2.ZERO
	_veil.color = Color(0.0, 0.0, 0.0, 1.0)
	var safe_duration := maxf(duration, 0.01)
	if not is_inside_tree():
		return
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.tween_property(_veil, "color:a", 0.0, safe_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(
		func() -> void:
			_tween = null
			visible = false
	)


func cancel_fade() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	if _veil != null:
		_veil.color = Color(0.0, 0.0, 0.0, 0.0)
	visible = false


func get_veil_alpha() -> float:
	return _veil.color.a if _veil != null else 0.0


func get_veil_rect() -> ColorRect:
	return _veil
