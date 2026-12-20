class_name SettingsUI
extends Control

signal auto_aim_changed(enabled: bool)
signal reduced_motion_changed(enabled: bool)
signal panel_toggled(is_open: bool)

const DEFAULT_SETTINGS_PATH := "user://settings.cfg"
const SECTION_GAMEPLAY := "gameplay"
const KEY_AUTO_AIM := "auto_aim"
const KEY_REDUCED_MOTION := "reduced_motion"

var settings_path: String = DEFAULT_SETTINGS_PATH

var _player: Player = null
var _auto_aim_enabled: bool = false
var _reduced_motion_enabled: bool = false
var _panel_open: bool = false


func _ready() -> void:
	var settings_button := get_node_or_null("SettingsButton") as Button
	if settings_button != null:
		settings_button.focus_mode = Control.FOCUS_NONE
		if not settings_button.pressed.is_connected(toggle_panel):
			settings_button.pressed.connect(toggle_panel)

	var toggle_button := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/AutoAimToggle"
	) as Button
	if toggle_button != null:
		toggle_button.focus_mode = Control.FOCUS_NONE
		toggle_button.toggle_mode = true
		if not toggle_button.toggled.is_connected(_on_auto_aim_toggled):
			toggle_button.toggled.connect(_on_auto_aim_toggled)

	var motion_toggle := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/ReducedMotionToggle"
	) as Button
	if motion_toggle != null:
		motion_toggle.toggled.connect(set_reduced_motion_enabled)

	var close_button := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/CloseButton"
	) as Button
	if close_button != null:
		close_button.focus_mode = Control.FOCUS_NONE
		if not close_button.pressed.is_connected(close_panel):
			close_button.pressed.connect(close_panel)

	_panel_open = false
	_refresh_ui()


func setup(player_instance: Player, load_from_disk: bool = true) -> void:
	_player = player_instance
	if load_from_disk and not settings_path.is_empty():
		load_settings()
	else:
		_auto_aim_enabled = false
		set_reduced_motion_enabled(false, false)
		_apply_to_player()
		_refresh_ui()


func is_auto_aim_enabled() -> bool:
	return _auto_aim_enabled


func set_auto_aim_enabled(enabled: bool, persist: bool = true) -> void:
	var changed := _auto_aim_enabled != enabled
	_auto_aim_enabled = enabled
	_apply_to_player()
	_refresh_ui()
	if persist:
		save_settings()
	if changed:
		auto_aim_changed.emit(_auto_aim_enabled)


func toggle_auto_aim(persist: bool = true) -> bool:
	set_auto_aim_enabled(not _auto_aim_enabled, persist)
	return _auto_aim_enabled


func is_reduced_motion_enabled() -> bool:
	return _reduced_motion_enabled


func set_reduced_motion_enabled(enabled: bool, persist: bool = true) -> void:
	var changed := _reduced_motion_enabled != enabled
	_reduced_motion_enabled = enabled
	_refresh_ui()
	if persist:
		save_settings()
	if changed:
		reduced_motion_changed.emit(enabled)


func is_panel_open() -> bool:
	return _panel_open


func open_panel() -> void:
	if _panel_open:
		return
	_panel_open = true
	_refresh_ui()
	panel_toggled.emit(true)


func close_panel() -> void:
	if not _panel_open:
		return
	_panel_open = false
	_refresh_ui()
	panel_toggled.emit(false)


func toggle_panel() -> void:
	if _panel_open:
		close_panel()
	else:
		open_panel()


func is_pointer_over_ui() -> bool:
	if not visible:
		return false
	var viewport := get_viewport()
	if viewport == null:
		return false
	var hovered := viewport.gui_get_hovered_control()
	if hovered == null:
		return false
	return hovered == self or is_ancestor_of(hovered)


func load_settings() -> Dictionary:
	if settings_path.is_empty() or not FileAccess.file_exists(settings_path):
		_auto_aim_enabled = false
		set_reduced_motion_enabled(false, false)
		_apply_to_player()
		_refresh_ui()
		return {"ok": true, "loaded": false, "auto_aim": _auto_aim_enabled, "reduced_motion": _reduced_motion_enabled}

	var config := ConfigFile.new()
	var err := config.load(settings_path)
	if err != OK:
		_auto_aim_enabled = false
		set_reduced_motion_enabled(false, false)
		_apply_to_player()
		_refresh_ui()
		return {"ok": false, "loaded": false, "auto_aim": _auto_aim_enabled, "reduced_motion": _reduced_motion_enabled, "error": error_string(err)}

	_auto_aim_enabled = bool(config.get_value(SECTION_GAMEPLAY, KEY_AUTO_AIM, false))
	set_reduced_motion_enabled(bool(config.get_value(SECTION_GAMEPLAY, KEY_REDUCED_MOTION, false)), false)
	_apply_to_player()
	_refresh_ui()
	return {"ok": true, "loaded": true, "auto_aim": _auto_aim_enabled, "reduced_motion": _reduced_motion_enabled}


func save_settings() -> Dictionary:
	if settings_path.is_empty():
		return {"ok": false, "error": "settings_path_empty"}

	var base_dir := settings_path.get_base_dir()
	if not base_dir.is_empty() and base_dir != "user:":
		DirAccess.make_dir_recursive_absolute(base_dir)

	var config := ConfigFile.new()
	if FileAccess.file_exists(settings_path):
		config.load(settings_path)
	config.set_value(SECTION_GAMEPLAY, KEY_AUTO_AIM, _auto_aim_enabled)
	config.set_value(SECTION_GAMEPLAY, KEY_REDUCED_MOTION, _reduced_motion_enabled)
	var err := config.save(settings_path)
	if err != OK:
		return {"ok": false, "error": error_string(err)}
	return {"ok": true, "error": ""}


func get_display_state() -> Dictionary:
	return {
		"panel_open": _panel_open,
		"auto_aim": _auto_aim_enabled,
		"reduced_motion": _reduced_motion_enabled,
		"settings_path": settings_path,
	}


func _apply_to_player() -> void:
	if _player != null and is_instance_valid(_player):
		_player.set_auto_target_enabled(_auto_aim_enabled)


func _on_auto_aim_toggled(pressed: bool) -> void:
	set_auto_aim_enabled(pressed, true)


func _refresh_ui() -> void:
	var panel := get_node_or_null("SettingsPanel") as Control
	if panel != null:
		panel.visible = _panel_open

	var toggle_button := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/AutoAimToggle"
	) as Button
	if toggle_button != null:
		toggle_button.set_pressed_no_signal(_auto_aim_enabled)
		toggle_button.text = "Auto-Aim: ON" if _auto_aim_enabled else "Auto-Aim: OFF"

	var motion_toggle := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/ReducedMotionToggle"
	) as Button
	if motion_toggle != null:
		motion_toggle.set_pressed_no_signal(_reduced_motion_enabled)
		motion_toggle.text = "Reduce Shake: ON" if _reduced_motion_enabled else "Reduce Shake: OFF"
