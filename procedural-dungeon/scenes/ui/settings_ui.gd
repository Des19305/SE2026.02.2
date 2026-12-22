class_name SettingsUI
extends Control

signal auto_aim_changed(enabled: bool)
signal ui_sound_changed(enabled: bool)
signal aim_assist_changed(mode: String)
signal volume_changed(volume: float, muted: bool)
signal reduced_motion_changed(enabled: bool)
signal language_changed(locale: String)
signal panel_toggled(is_open: bool)

enum Origin {
	NONE,
	MAIN_MENU,
	PAUSE_MENU,
}

const HudIconsScript := preload("res://scripts/ui/hud_icons.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")
const DEFAULT_SETTINGS_PATH := "user://settings.cfg"
const SECTION_GENERAL := "general"
const SECTION_GAMEPLAY := "gameplay"
const SECTION_AUDIO := "audio"
const KEY_LANGUAGE := "language"
const KEY_AUTO_AIM := "auto_aim"
const KEY_UI_SOUND := "ui_sound"
const KEY_AIM_ASSIST := "aim_assist"
const KEY_VOLUME := "volume"
const KEY_MUTED := "muted"
const AIM_ASSIST_OFF := "off"
const AIM_ASSIST_LIGHT := "light"
const AIM_ASSIST_STRONG := "strong"
const DEFAULT_AIM_ASSIST := AIM_ASSIST_LIGHT
const AIM_ASSIST_MODES := [AIM_ASSIST_OFF, AIM_ASSIST_LIGHT, AIM_ASSIST_STRONG]
const DEFAULT_VOLUME := 0.8
const DEFAULT_MUTED := false
const KEY_REDUCED_MOTION := "reduced_motion"

var settings_path: String = DEFAULT_SETTINGS_PATH

var _player: Player = null
var _sound_manager: Node = null
var _auto_aim_enabled: bool = false
var _ui_sound_enabled: bool = true
var _aim_assist_mode: String = DEFAULT_AIM_ASSIST
var _volume: float = DEFAULT_VOLUME
var _muted: bool = DEFAULT_MUTED
var _syncing_sound: bool = false
var _updating_ui: bool = false
var _reduced_motion_enabled: bool = false
var _language: String = L10nScript.DEFAULT_LOCALE
var _panel_open: bool = false
var _paused_before_open: bool = false
var _open_origin: int = Origin.NONE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var settings_button := get_node_or_null("SettingsButton") as Button
	if settings_button != null:
		settings_button.visible = false
		settings_button.focus_mode = Control.FOCUS_NONE
		if not settings_button.pressed.is_connected(toggle_panel):
			settings_button.pressed.connect(toggle_panel)

	var language_button := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/LanguageButton"
	) as Button
	if language_button != null:
		language_button.focus_mode = Control.FOCUS_NONE
		if not language_button.pressed.is_connected(_on_language_pressed):
			language_button.pressed.connect(_on_language_pressed)

	var toggle_button := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/AutoAimToggle"
	) as Button
	if toggle_button != null:
		toggle_button.focus_mode = Control.FOCUS_NONE
		toggle_button.toggle_mode = true
		if not toggle_button.toggled.is_connected(_on_auto_aim_toggled):
			toggle_button.toggled.connect(_on_auto_aim_toggled)

	var ui_sound_button := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/UISoundToggle"
	) as Button
	if ui_sound_button != null:
		ui_sound_button.focus_mode = Control.FOCUS_NONE
		ui_sound_button.toggle_mode = true
		if not ui_sound_button.toggled.is_connected(_on_ui_sound_toggled):
			ui_sound_button.toggled.connect(_on_ui_sound_toggled)

	var aim_assist_button := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/AimAssistButton"
	) as Button
	if aim_assist_button != null:
		aim_assist_button.focus_mode = Control.FOCUS_NONE
		if not aim_assist_button.pressed.is_connected(_on_aim_assist_pressed):
			aim_assist_button.pressed.connect(_on_aim_assist_pressed)

	var mute_button := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/VolumeRow/MuteButton"
	) as Button
	if mute_button != null:
		mute_button.focus_mode = Control.FOCUS_NONE
		if not mute_button.pressed.is_connected(_on_mute_button_pressed):
			mute_button.pressed.connect(_on_mute_button_pressed)

	var volume_slider := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/VolumeRow/VolumeSlider"
	) as HSlider
	if volume_slider != null:
		volume_slider.focus_mode = Control.FOCUS_NONE
		volume_slider.min_value = 0.0
		volume_slider.max_value = 100.0
		volume_slider.step = 1.0
		if not volume_slider.value_changed.is_connected(_on_volume_slider_changed):
			volume_slider.value_changed.connect(_on_volume_slider_changed)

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

	_language = L10nScript.get_locale()
	L10nScript.connect_locale_changed(_on_locale_changed)
	_panel_open = false
	_refresh_ui()


func setup(
	player_instance: Player,
	load_from_disk: bool = true,
	sound_manager_instance: Node = null
) -> void:
	_player = player_instance
	if sound_manager_instance != null:
		_connect_sound_manager(sound_manager_instance)
	if load_from_disk and not settings_path.is_empty():
		load_settings()
	else:
		_reset_defaults()
		_apply_to_player()
		_apply_to_sound_manager()
		_refresh_ui()


static func read_persisted_ui_sound_enabled(path: String = DEFAULT_SETTINGS_PATH) -> bool:
	if path.is_empty() or not FileAccess.file_exists(path):
		return true
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return true
	return bool(config.get_value(SECTION_AUDIO, KEY_UI_SOUND, true))


func bind_sound_manager(sound_manager_instance: Node) -> void:
	_connect_sound_manager(sound_manager_instance)
	_apply_to_sound_manager()
	_refresh_ui()


func _reset_defaults() -> void:
	_auto_aim_enabled = false
	_aim_assist_mode = DEFAULT_AIM_ASSIST
	_volume = DEFAULT_VOLUME
	_muted = DEFAULT_MUTED
	_ui_sound_enabled = true
	_language = L10nScript.get_locale()
	set_reduced_motion_enabled(false, false)


func _connect_sound_manager(sound_manager_instance: Node) -> void:
	if _sound_manager == sound_manager_instance:
		return
	if is_instance_valid(_sound_manager) and _sound_manager.has_signal("volume_changed"):
		if _sound_manager.volume_changed.is_connected(_on_sound_manager_volume_changed):
			_sound_manager.volume_changed.disconnect(_on_sound_manager_volume_changed)
	_sound_manager = sound_manager_instance
	if is_instance_valid(_sound_manager) and _sound_manager.has_signal("volume_changed"):
		if not _sound_manager.volume_changed.is_connected(_on_sound_manager_volume_changed):
			_sound_manager.volume_changed.connect(_on_sound_manager_volume_changed)


static func normalize_aim_assist_mode(mode: String) -> String:
	match mode.strip_edges().to_lower():
		AIM_ASSIST_OFF:
			return AIM_ASSIST_OFF
		AIM_ASSIST_LIGHT:
			return AIM_ASSIST_LIGHT
		AIM_ASSIST_STRONG:
			return AIM_ASSIST_STRONG
		_:
			return DEFAULT_AIM_ASSIST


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


func get_aim_assist_mode() -> String:
	return _aim_assist_mode


func set_aim_assist_mode(mode: String, persist: bool = true) -> void:
	var normalized := normalize_aim_assist_mode(mode)
	var changed := _aim_assist_mode != normalized
	_aim_assist_mode = normalized
	_apply_to_player()
	_refresh_ui()
	if persist:
		save_settings()
	if changed:
		aim_assist_changed.emit(_aim_assist_mode)


func cycle_aim_assist_mode(persist: bool = true) -> String:
	var idx := AIM_ASSIST_MODES.find(_aim_assist_mode)
	var next_idx := (idx + 1) % AIM_ASSIST_MODES.size() if idx >= 0 else 0
	set_aim_assist_mode(AIM_ASSIST_MODES[next_idx], persist)
	return _aim_assist_mode


func get_volume() -> float:
	return _volume


func get_volume_percent() -> int:
	return roundi(_volume * 100.0)


func is_muted() -> bool:
	return _muted


func set_volume(new_volume: float, persist: bool = true) -> void:
	var clamped := clampf(snappedf(new_volume, 0.01), 0.0, 1.0)
	var changed := not is_equal_approx(_volume, clamped)
	_volume = clamped
	_apply_to_sound_manager()
	_refresh_ui()
	if persist:
		save_settings()
	if changed:
		volume_changed.emit(_volume, _muted)


func set_volume_percent(percent: float, persist: bool = true) -> void:
	set_volume(percent / 100.0, persist)


func set_muted(is_muted_now: bool, persist: bool = true) -> void:
	var changed := _muted != is_muted_now
	_muted = is_muted_now
	_apply_to_sound_manager()
	_refresh_ui()
	if persist:
		save_settings()
	if changed:
		volume_changed.emit(_volume, _muted)


func toggle_mute(persist: bool = true) -> bool:
	set_muted(not _muted, persist)
	return _muted


func is_reduced_motion_enabled() -> bool:
	return _reduced_motion_enabled


func set_reduced_motion_enabled(enabled: bool, persist: bool = true) -> void:
	var changed := _reduced_motion_enabled != enabled
	_reduced_motion_enabled = enabled
	_apply_to_player()
	_refresh_ui()
	if persist:
		save_settings()
	if changed:
		reduced_motion_changed.emit(enabled)


func is_ui_sound_enabled() -> bool:
	return _ui_sound_enabled


func set_ui_sound_enabled(enabled: bool, persist: bool = true) -> void:
	var changed := _ui_sound_enabled != enabled
	_ui_sound_enabled = enabled
	_refresh_ui()
	if persist:
		save_settings()
	if changed:
		ui_sound_changed.emit(_ui_sound_enabled)


func toggle_ui_sound(persist: bool = true) -> bool:
	set_ui_sound_enabled(not _ui_sound_enabled, persist)
	return _ui_sound_enabled


func get_language() -> String:
	return _language


func set_language(locale: String, persist: bool = true) -> void:
	var normalized := L10nScript.normalize_locale(locale)
	var changed := _language != normalized or L10nScript.get_locale() != normalized
	_language = normalized
	L10nScript.set_locale(_language, false)
	_refresh_ui()
	if persist:
		save_settings()
	if changed:
		language_changed.emit(_language)


func toggle_language(persist: bool = true) -> String:
	var next_locale := L10nScript.LOCALE_EN if _language == L10nScript.LOCALE_VI else L10nScript.LOCALE_VI
	set_language(next_locale, persist)
	return _language


func get_open_origin() -> int:
	return _open_origin


func is_panel_open() -> bool:
	return _panel_open


func open_panel() -> void:
	open_panel_from(Origin.PAUSE_MENU)


func open_panel_from(origin: int) -> void:
	if _panel_open:
		return
	_open_origin = origin
	if is_inside_tree() and get_tree() != null:
		_paused_before_open = get_tree().paused
		if origin != Origin.MAIN_MENU:
			get_tree().paused = true
	else:
		_paused_before_open = false
	_panel_open = true
	_refresh_ui()
	panel_toggled.emit(true)


func close_panel() -> void:
	if not _panel_open:
		return
	var prev_origin := _open_origin
	_panel_open = false
	_open_origin = Origin.NONE
	_refresh_ui()
	if prev_origin != Origin.MAIN_MENU and is_inside_tree() and get_tree() != null:
		get_tree().paused = _paused_before_open
	panel_toggled.emit(false)


func _exit_tree() -> void:
	L10nScript.disconnect_locale_changed(_on_locale_changed)
	if _panel_open and _open_origin != Origin.MAIN_MENU and is_inside_tree() and get_tree() != null:
		get_tree().paused = _paused_before_open
	_panel_open = false
	_open_origin = Origin.NONE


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
		_reset_defaults()
		_apply_to_player()
		_apply_to_sound_manager()
		_refresh_ui()
		return {
			"ok": true,
			"loaded": false,
			"auto_aim": _auto_aim_enabled,
			"ui_sound": _ui_sound_enabled,
			"aim_assist": _aim_assist_mode,
			"reduced_motion": _reduced_motion_enabled,
			"volume": _volume,
			"muted": _muted,
		}

	var config := ConfigFile.new()
	var err := config.load(settings_path)
	if err != OK:
		_reset_defaults()
		_apply_to_player()
		_apply_to_sound_manager()
		_refresh_ui()
		return {
			"ok": false,
			"loaded": false,
			"auto_aim": _auto_aim_enabled,
			"ui_sound": _ui_sound_enabled,
			"aim_assist": _aim_assist_mode,
			"reduced_motion": _reduced_motion_enabled,
			"volume": _volume,
			"muted": _muted,
			"error": error_string(err),
		}

	var prev_ui_sound := _ui_sound_enabled
	_language = L10nScript.normalize_locale(
		str(config.get_value(SECTION_GENERAL, KEY_LANGUAGE, L10nScript.DEFAULT_LOCALE))
	)
	L10nScript.set_locale(_language, false)
	_auto_aim_enabled = bool(config.get_value(SECTION_GAMEPLAY, KEY_AUTO_AIM, false))
	_ui_sound_enabled = bool(config.get_value(SECTION_AUDIO, KEY_UI_SOUND, true))
	_aim_assist_mode = normalize_aim_assist_mode(
		str(config.get_value(SECTION_GAMEPLAY, KEY_AIM_ASSIST, DEFAULT_AIM_ASSIST))
	)
	_volume = clampf(
		snappedf(float(config.get_value(SECTION_AUDIO, KEY_VOLUME, DEFAULT_VOLUME)), 0.01),
		0.0,
		1.0
	)
	_muted = bool(config.get_value(SECTION_AUDIO, KEY_MUTED, DEFAULT_MUTED))
	set_reduced_motion_enabled(bool(config.get_value(SECTION_GAMEPLAY, KEY_REDUCED_MOTION, false)), false)
	_apply_to_player()
	_apply_to_sound_manager()
	_refresh_ui()
	if prev_ui_sound != _ui_sound_enabled:
		ui_sound_changed.emit(_ui_sound_enabled)
	return {
		"ok": true,
		"loaded": true,
		"auto_aim": _auto_aim_enabled,
		"ui_sound": _ui_sound_enabled,
		"aim_assist": _aim_assist_mode,
		"reduced_motion": _reduced_motion_enabled,
		"volume": _volume,
		"muted": _muted,
	}


func save_settings() -> Dictionary:
	if settings_path.is_empty():
		return {"ok": false, "error": "settings_path_empty"}

	var base_dir := settings_path.get_base_dir()
	if not base_dir.is_empty() and base_dir != "user:":
		DirAccess.make_dir_recursive_absolute(base_dir)

	var config := ConfigFile.new()
	if FileAccess.file_exists(settings_path):
		config.load(settings_path)
	config.set_value(SECTION_GENERAL, KEY_LANGUAGE, _language)
	config.set_value(SECTION_GAMEPLAY, KEY_AUTO_AIM, _auto_aim_enabled)
	config.set_value(SECTION_AUDIO, KEY_UI_SOUND, _ui_sound_enabled)
	config.set_value(SECTION_GAMEPLAY, KEY_AIM_ASSIST, _aim_assist_mode)
	config.set_value(SECTION_AUDIO, KEY_VOLUME, _volume)
	config.set_value(SECTION_AUDIO, KEY_MUTED, _muted)
	config.set_value(SECTION_GAMEPLAY, KEY_REDUCED_MOTION, _reduced_motion_enabled)
	var err := config.save(settings_path)
	if err != OK:
		return {"ok": false, "error": error_string(err)}
	return {"ok": true, "error": ""}


func get_display_state() -> Dictionary:
	return {
		"panel_open": _panel_open,
		"auto_aim": _auto_aim_enabled,
		"ui_sound": _ui_sound_enabled,
		"aim_assist": _aim_assist_mode,
		"volume": _volume,
		"volume_percent": get_volume_percent(),
		"muted": _muted,
		"reduced_motion": _reduced_motion_enabled,
		"language": _language,
		"settings_path": settings_path,
	}


func _apply_to_player() -> void:
	if _player != null and is_instance_valid(_player):
		_player.set_auto_target_enabled(_auto_aim_enabled)
		_player.set_aim_assist_mode(_aim_assist_mode)
		if _player.has_method("set_reduced_motion"):
			_player.set_reduced_motion(_reduced_motion_enabled)


func _apply_to_sound_manager() -> void:
	if not is_instance_valid(_sound_manager):
		return
	_syncing_sound = true
	if _sound_manager.has_method("set_volume"):
		var current_vol: Variant = _sound_manager.get("volume")
		if current_vol == null or not is_equal_approx(float(current_vol), _volume):
			_sound_manager.set_volume(_volume)
	var current_muted: Variant = _sound_manager.get("muted")
	if current_muted != null and bool(current_muted) != _muted:
		if _sound_manager.has_method("set_muted"):
			_sound_manager.set_muted(_muted)
		elif _sound_manager.has_method("toggle_mute"):
			_sound_manager.toggle_mute()
	_syncing_sound = false


func _on_sound_manager_volume_changed(new_volume: float, new_muted: bool) -> void:
	if _syncing_sound:
		return
	var normalized := clampf(snappedf(new_volume, 0.01), 0.0, 1.0)
	var changed := not is_equal_approx(_volume, normalized) or _muted != new_muted
	_volume = normalized
	_muted = new_muted
	_refresh_ui()
	if changed:
		if not settings_path.is_empty():
			save_settings()
		volume_changed.emit(_volume, _muted)


func _on_language_pressed() -> void:
	toggle_language(true)


func _on_locale_changed(new_locale: String) -> void:
	_language = new_locale
	_refresh_ui()


func _on_auto_aim_toggled(pressed: bool) -> void:
	set_auto_aim_enabled(pressed, true)


func _on_ui_sound_toggled(pressed: bool) -> void:
	set_ui_sound_enabled(pressed, true)


func _on_aim_assist_pressed() -> void:
	cycle_aim_assist_mode(true)


func _on_mute_button_pressed() -> void:
	toggle_mute(true)


func _on_volume_slider_changed(new_value: float) -> void:
	if _updating_ui:
		return
	set_volume_percent(new_value, true)


static func _aim_assist_label(mode: String) -> String:
	match normalize_aim_assist_mode(mode):
		AIM_ASSIST_OFF:
			return L10nScript.t("settings.aim_assist_off")
		AIM_ASSIST_STRONG:
			return L10nScript.t("settings.aim_assist_strong")
		_:
			return L10nScript.t("settings.aim_assist_light")


func _refresh_ui() -> void:
	_updating_ui = true
	var panel := get_node_or_null("SettingsPanel") as Control
	if panel != null:
		panel.visible = _panel_open

	var title_label := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/TitleLabel"
	) as Label
	if title_label != null:
		title_label.text = L10nScript.t("settings.title")

	var language_button := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/LanguageButton"
	) as Button
	if language_button != null:
		language_button.text = L10nScript.t(
			"settings.language",
			[L10nScript.get_locale_display_name(_language)]
		)

	var toggle_button := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/AutoAimToggle"
	) as Button
	if toggle_button != null:
		toggle_button.set_pressed_no_signal(_auto_aim_enabled)
		toggle_button.text = L10nScript.t("settings.auto_aim_on" if _auto_aim_enabled else "settings.auto_aim_off")

	var ui_sound_button := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/UISoundToggle"
	) as Button
	if ui_sound_button != null:
		ui_sound_button.set_pressed_no_signal(_ui_sound_enabled)
		ui_sound_button.text = L10nScript.t("settings.ui_sound_on" if _ui_sound_enabled else "settings.ui_sound_off")

	var motion_toggle := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/ReducedMotionToggle"
	) as Button
	if motion_toggle != null:
		motion_toggle.set_pressed_no_signal(_reduced_motion_enabled)
		motion_toggle.text = L10nScript.t("settings.reduced_motion_on" if _reduced_motion_enabled else "settings.reduced_motion_off")

	var aim_assist_button := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/AimAssistButton"
	) as Button
	if aim_assist_button != null:
		aim_assist_button.text = _aim_assist_label(_aim_assist_mode)

	var aim_hint_label := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/AimHintLabel"
	) as Label
	if aim_hint_label != null:
		aim_hint_label.text = L10nScript.t("settings.aim_hint")

	var mute_button := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/VolumeRow/MuteButton"
	) as Button
	if mute_button != null:
		var show_muted := _muted or _volume <= 0.0
		mute_button.icon = HudIconsScript.get_icon("speaker_muted" if show_muted else "speaker")
		mute_button.tooltip_text = L10nScript.t("settings.tooltip_unmute" if _muted else "settings.tooltip_mute")

	var volume_slider := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/VolumeRow/VolumeSlider"
	) as HSlider
	if volume_slider != null:
		volume_slider.set_value_no_signal(float(get_volume_percent()))

	var volume_label := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/VolumeRow/VolumeValueLabel"
	) as Label
	if volume_label != null:
		volume_label.text = L10nScript.t("settings.muted") if _muted else "%d%%" % get_volume_percent()

	var close_button := get_node_or_null(
		"SettingsPanel/MarginContainer/VBoxContainer/CloseButton"
	) as Button
	if close_button != null:
		close_button.text = L10nScript.t("settings.back" if _open_origin != Origin.NONE else "settings.close")
	_updating_ui = false
