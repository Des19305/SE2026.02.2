extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const SettingsUIScene := preload("res://scenes/ui/settings_ui.tscn")
const SettingsUIScript := preload("res://scenes/ui/settings_ui.gd")
const SoundManagerScript := preload("res://scripts/audio/sound_manager.gd")
const PlayerScript := preload("res://scenes/player/player.gd")


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)


func _spawn_main(records_dir: String) -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var main := MainScene.instantiate() as Main
	main.records_dir = records_dir
	tree.root.add_child(main)
	main.set_process(false)
	await tree.process_frame
	await tree.process_frame
	return main


func _send_key(main: Main, keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	main._unhandled_input(ev)


func test_standalone_sound_hud_removed_and_minimap_repositioned_above_settings() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var temp_dir := "user://test_sound_layout_%d" % Time.get_ticks_usec()
	var main := await _spawn_main(temp_dir)

	check(main.get_node_or_null("RewardStatusUI") == null,
		"Standalone top-right RewardStatusUI Sound label must be removed")

	for child in main.ui_layer.get_children():
		if child is Label:
			check(not (child as Label).text.contains("Sound:"),
				"No standalone Sound label in UI layer")

	var player_hud_rect: Rect2 = main.hud.get_player_hud_rect()
	var minimap_rect: Rect2 = main.minimap.get_global_rect()
	var settings_btn := main.settings_ui.get_node("SettingsButton") as Button
	var settings_btn_rect: Rect2 = settings_btn.get_global_rect()
	var settings_panel := main.settings_ui.get_node("SettingsPanel") as Control

	check_eq(minimap_rect.position.y, HUD.PLAYER_HUD_MARGIN_TOP,
		"Minimap top margin must align with top-left Player HUD top margin")
	check(not minimap_rect.intersects(player_hud_rect),
		"Minimap must not overlap top-left Player HUD")
	check(not minimap_rect.intersects(settings_btn_rect),
		"Minimap must not overlap SettingsButton")
	check(settings_btn_rect.position.y > minimap_rect.end.y,
		"SettingsButton must sit underneath Minimap")
	check(settings_btn_rect.position.y - minimap_rect.end.y <= 12.0,
		"SettingsButton must stay tightly anchored under Minimap with no awkward gap")
	check_eq(settings_btn_rect.end.x, minimap_rect.end.x,
		"SettingsButton right edge must align cleanly with Minimap right edge")
	check(settings_panel.offset_top > settings_btn_rect.end.y,
		"SettingsPanel must open cleanly below SettingsButton")

	main.queue_free()
	await tree.process_frame
	_remove_dir(temp_dir)


func test_settings_ui_volume_slider_mute_persistence_and_keyboard_shortcuts_sync() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var temp_dir := "user://test_settings_audio_%d" % Time.get_ticks_usec()
	var cfg_path := temp_dir.path_join("settings.cfg")
	DirAccess.make_dir_recursive_absolute(temp_dir)

	# Pre-populate stale audio settings to confirm headless Main does not leak user://settings.cfg.
	var stale := ConfigFile.new()
	stale.set_value(SettingsUIScript.SECTION_AUDIO, SettingsUIScript.KEY_VOLUME, 0.2)
	stale.set_value(SettingsUIScript.SECTION_AUDIO, SettingsUIScript.KEY_MUTED, true)
	stale.save(cfg_path)

	var main := await _spawn_main(temp_dir.path_join("runs"))

	var mute_btn := main.settings_ui.get_node(
		"SettingsPanel/MarginContainer/VBoxContainer/VolumeRow/MuteButton"
	) as Button
	var slider := main.settings_ui.get_node(
		"SettingsPanel/MarginContainer/VBoxContainer/VolumeRow/VolumeSlider"
	) as HSlider
	var value_label := main.settings_ui.get_node(
		"SettingsPanel/MarginContainer/VBoxContainer/VolumeRow/VolumeValueLabel"
	) as Label

	check(mute_btn != null and slider != null and value_label != null,
		"VolumeRow controls (MuteButton, VolumeSlider, VolumeValueLabel) must exist")
	check_eq(mute_btn.focus_mode, Control.FOCUS_NONE, "MuteButton must not steal gameplay focus")
	check_eq(slider.focus_mode, Control.FOCUS_NONE, "VolumeSlider must not steal gameplay focus")
	check_eq(slider.min_value, 0.0, "VolumeSlider min_value must be 0")
	check_eq(slider.max_value, 100.0, "VolumeSlider max_value must be 100")
	check_eq(slider.step, 1.0, "VolumeSlider step must be 1")
	check(mute_btn.icon != null, "MuteButton must display a speaker icon")

	# Default headless startup state: 80%, unmuted.
	check_eq(main.sound_manager.volume, SoundManagerScript.DEFAULT_VOLUME,
		"Headless Main must default SoundManager volume to 80%")
	check(not main.sound_manager.muted, "Headless Main must default SoundManager unmuted")
	check_eq(slider.value, 80.0, "VolumeSlider must start at 80")
	check_eq(value_label.text, "80%", "VolumeValueLabel must start at 80%")

	# Point SettingsUI at isolated temp cfg_path and test slider -> SoundManager + persistence.
	main.settings_ui.settings_path = cfg_path
	slider.value = 35.0
	check(is_equal_approx(main.sound_manager.volume, 0.35),
		"Changing VolumeSlider must immediately update SoundManager volume to 0.35")
	check_eq(value_label.text, "35%", "VolumeValueLabel must update to 35%")
	check_eq(main.settings_ui.get_display_state()["volume_percent"], 35,
		"Display state must report updated volume_percent")

	# MuteButton toggles mute -> SoundManager muted + label shows Muted.
	mute_btn.pressed.emit()
	check(main.sound_manager.muted, "Clicking MuteButton must mute SoundManager")
	check_eq(value_label.text, "Muted", "VolumeValueLabel must display Muted when muted")

	# Verify persistence into a fresh SettingsUI + SoundManager + Player instance.
	var reloaded_ui := SettingsUIScene.instantiate() as SettingsUIScript
	reloaded_ui.settings_path = cfg_path
	tree.root.add_child(reloaded_ui)
	var fresh_player := PlayerScript.new()
	var fresh_sound := SoundManagerScript.new()
	tree.root.add_child(fresh_sound)
	reloaded_ui.setup(fresh_player, true, fresh_sound)
	check(is_equal_approx(fresh_sound.volume, 0.35),
		"Reloaded SettingsUI must restore persisted volume 0.35 onto SoundManager")
	check(fresh_sound.muted, "Reloaded SettingsUI must restore persisted muted = true onto SoundManager")
	check_eq((reloaded_ui.get_node("SettingsPanel/MarginContainer/VBoxContainer/VolumeRow/VolumeSlider") as HSlider).value, 35.0,
		"Reloaded VolumeSlider must match persisted 35")

	# Keyboard shortcuts N, =, - on Main must still update SoundManager AND sync back to SettingsUI slider & label.
	_send_key(main, KEY_N)
	check(not main.sound_manager.muted, "Pressing N must unmute SoundManager")
	check(not main.settings_ui.is_muted(), "Pressing N must sync unmute back to SettingsUI")
	check_eq(value_label.text, "35%", "Pressing N must restore 35% label")

	_send_key(main, KEY_EQUAL)
	check(is_equal_approx(main.sound_manager.volume, 0.45),
		"Pressing = must raise SoundManager volume by 10% to 0.45")
	check_eq(slider.value, 45.0, "Pressing = must sync VolumeSlider to 45")
	check_eq(value_label.text, "45%", "Pressing = must sync VolumeValueLabel to 45%")

	_send_key(main, KEY_MINUS)
	check(is_equal_approx(main.sound_manager.volume, 0.35),
		"Pressing - must lower SoundManager volume by 10% to 0.35")
	check_eq(slider.value, 35.0, "Pressing - must sync VolumeSlider to 35")
	check_eq(value_label.text, "35%", "Pressing - must sync VolumeValueLabel to 35%")

	reloaded_ui.queue_free()
	fresh_sound.queue_free()
	fresh_player.free()
	main.queue_free()
	await tree.process_frame
	_remove_dir(temp_dir)


func test_opening_settings_button_freezes_gameplay_until_closed() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var temp_dir := "user://test_settings_freeze_%d" % Time.get_ticks_usec()
	var main := await _spawn_main(temp_dir)

	var settings_btn := main.settings_ui.get_node("SettingsButton") as Button
	var close_btn := main.settings_ui.get_node(
		"SettingsPanel/MarginContainer/VBoxContainer/CloseButton"
	) as Button
	var slider := main.settings_ui.get_node(
		"SettingsPanel/MarginContainer/VBoxContainer/VolumeRow/VolumeSlider"
	) as HSlider

	check(not main.get_tree().paused, "Gameplay starts unpaused")
	var start_ticks: int = main.tick_counter
	main._process(Main.FIXED_TICK_SECONDS * 3.0)
	check_eq(main.tick_counter, start_ticks + 3, "Before opening Settings, fixed ticks advance normally")

	# Clicking SettingsButton opens panel and pauses SceneTree (freezes gameplay).
	settings_btn.pressed.emit()
	check(main.settings_ui.is_panel_open(), "Clicking SettingsButton opens SettingsPanel")
	check(main.get_tree().paused, "Opening SettingsPanel must freeze SceneTree just like Esc pause")
	check_eq(main.settings_ui.process_mode, Node.PROCESS_MODE_ALWAYS,
		"SettingsUI must stay interactive while SceneTree is paused")

	var frozen_ticks: int = main.tick_counter
	var frozen_play_time: float = main.play_time_seconds
	main._process(Main.FIXED_TICK_SECONDS * 5.0)
	check_eq(main.tick_counter, frozen_ticks, "Main._process must not advance fixed ticks while Settings is open")
	check_eq(main.play_time_seconds, frozen_play_time, "Play time must stay frozen while Settings is open")

	# Controls inside SettingsPanel remain interactive while paused.
	slider.value = 60.0
	check(is_equal_approx(main.sound_manager.volume, 0.60),
		"VolumeSlider continues to update SoundManager while paused")

	# Closing via CloseButton unfreezes gameplay.
	close_btn.pressed.emit()
	check(not main.settings_ui.is_panel_open(), "Clicking CloseButton closes SettingsPanel")
	check(main.pause_menu.is_pause_open() and main.get_tree().paused, "Closing SettingsPanel returns to the paused PauseMenu")
	main.handle_escape()
	check(not main.get_tree().paused, "Closing PauseMenu unfreezes SceneTree")

	main._process(Main.FIXED_TICK_SECONDS * 2.0)
	check_eq(main.tick_counter, frozen_ticks + 2, "Fixed ticks resume after closing SettingsPanel")

	# Opening via SettingsButton and closing via SettingsUI._unhandled_input(Esc) while paused also unfreezes.
	settings_btn.pressed.emit()
	check(main.get_tree().paused, "SettingsButton re-freezes SceneTree")
	main.handle_escape()
	check(not main.settings_ui.is_panel_open(), "Esc closes SettingsPanel")
	check(main.pause_menu.is_pause_open() and main.get_tree().paused, "Esc in Settings returns to the paused PauseMenu")
	main.handle_escape()
	check(not main.get_tree().paused, "Second Esc resumes gameplay")

	main.queue_free()
	await tree.process_frame
	_remove_dir(temp_dir)
