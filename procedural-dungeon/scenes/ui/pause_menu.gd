class_name PauseMenu
extends Control

signal continue_requested
signal replay_requested
signal back_to_menu_requested
signal settings_requested
signal escape_pressed

const L10nScript := preload("res://scripts/localization/l10n.gd")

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

	var settings_button := get_node_or_null(
		"PanelContainer/VBoxContainer/Buttons/SettingsButton"
	) as Button
	if settings_button != null:
		settings_button.pressed.connect(_on_settings_pressed)

	var back_button := get_node_or_null(
		"PanelContainer/VBoxContainer/Buttons/BackToMenuButton"
	) as Button
	if back_button != null:
		back_button.pressed.connect(_on_back_to_menu_pressed)

	L10nScript.connect_locale_changed(_on_locale_changed)
	_refresh_localized_texts()
	set_error("")


func _exit_tree() -> void:
	L10nScript.disconnect_locale_changed(_on_locale_changed)


func _on_locale_changed(_new_locale: String) -> void:
	_refresh_localized_texts()


func _refresh_localized_texts() -> void:
	var title_label := get_node_or_null("PanelContainer/VBoxContainer/TitleLabel") as Label
	if title_label != null:
		title_label.text = L10nScript.t("pause.title")
	var continue_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/ContinueButton") as Button
	if continue_button != null:
		continue_button.text = L10nScript.t("pause.continue")
	var replay_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/ReplayButton") as Button
	if replay_button != null:
		replay_button.text = L10nScript.t("pause.replay")
	var settings_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/SettingsButton") as Button
	if settings_button != null:
		settings_button.text = L10nScript.t("pause.settings")
	var back_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/BackToMenuButton") as Button
	if back_button != null:
		back_button.text = L10nScript.t("pause.back_to_menu")


func open_pause() -> bool:
	if _pause_open:
		return false
	if not is_inside_tree():
		return false

	_paused_before_open = get_tree().paused
	_pause_open = true
	visible = true
	_refresh_localized_texts()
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


func _on_settings_pressed() -> void:
	settings_requested.emit()


## Runs only while the tree is paused (PROCESS_MODE_WHEN_PAUSED); forwards ESC to
## the single controller in main.gd, which owns the NONE/PAUSED/SETTING state.
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		escape_pressed.emit()
