class_name PauseMenu
extends Control

signal continue_requested
signal replay_requested
signal back_to_menu_requested

var _pause_open := false
var _paused_before_open := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	visible = false

	var continue_button := get_node_or_null(
		"PanelContainer/VBoxContainer/Buttons/ContinueButton"
	) as Button
	if continue_button != null:
		continue_button.pressed.connect(_on_continue_pressed)

	var replay_button := get_node_or_null(
		"PanelContainer/VBoxContainer/Buttons/ReplayButton"
	) as Button
	if replay_button != null:
		replay_button.pressed.connect(_on_replay_pressed)

	var back_button := get_node_or_null(
		"PanelContainer/VBoxContainer/Buttons/BackToMenuButton"
	) as Button
	if back_button != null:
		back_button.pressed.connect(_on_back_to_menu_pressed)

	set_error("")


func open_pause() -> bool:
	if _pause_open:
		return false
	if not is_inside_tree():
		return false

	_paused_before_open = get_tree().paused
	_pause_open = true
	visible = true
	set_error("")
	get_tree().paused = true
	return true


func close_pause() -> bool:
	if not _pause_open:
		return false

	_pause_open = false
	visible = false
	set_error("")
	if is_inside_tree():
		get_tree().paused = _paused_before_open
	return true


func is_pause_open() -> bool:
	return _pause_open


func set_error(error: String) -> void:
	var error_label := get_node_or_null("PanelContainer/VBoxContainer/ErrorLabel") as Label
	if error_label == null:
		return
	error_label.text = error
	error_label.visible = not error.is_empty()


func _on_continue_pressed() -> void:
	continue_requested.emit()


func _on_replay_pressed() -> void:
	replay_requested.emit()


func _on_back_to_menu_pressed() -> void:
	back_to_menu_requested.emit()
