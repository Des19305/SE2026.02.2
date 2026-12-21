extends "res://tests/test_case.gd"
## Issue #129 — Shared Classic Fantasy RPG Theme, UI-only click audio & Settings
## persistence, fade-to-black screen transitions, language split, and 1280x720 /
## 1920x1080 responsive layout bounds.

const PixelUIThemeScript := preload("res://scripts/ui/pixel_ui_theme.gd")
const ScreenTransitionScript := preload("res://scripts/ui/screen_transition.gd")
const MainScene := preload("res://main.tscn")
const MainMenuScene := preload("res://scenes/ui/main_menu.tscn")
const PauseMenuScene := preload("res://scenes/ui/pause_menu.tscn")
const ResultPopupScene := preload("res://scenes/ui/result_popup.tscn")
const InventoryUIScene := preload("res://scenes/ui/inventory_ui.tscn")
const ChestLootUIScene := preload("res://scenes/ui/chest_loot_ui.tscn")
const SettingsUIScene := preload("res://scenes/ui/settings_ui.tscn")
const SettingsUIScript := preload("res://scenes/ui/settings_ui.gd")
const HotbarUIScene := preload("res://scenes/ui/hotbar_ui.tscn")
const HUDScene := preload("res://scenes/hud/hud.tscn")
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


func _cleanup_overlay() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var overlay := tree.root.get_node_or_null(ScreenTransitionScript.OVERLAY_NAME)
		if overlay != null:
			overlay.queue_free()
			await tree.process_frame


func test_shared_classic_fantasy_theme_and_pixel_button_states() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var shared_theme := PixelUIThemeScript.load_shared_theme()
	check(shared_theme != null, "Shared Classic Fantasy RPG Theme loads from res://assets/ui/pixel_ui_theme.tres")
	if shared_theme == null:
		return

	# Verify Normal, Hover, Pressed, and Disabled button StyleBoxes are crisp pixel-art and distinct.
	var normal_box := shared_theme.get_stylebox("normal", "Button") as StyleBoxFlat
	var hover_box := shared_theme.get_stylebox("hover", "Button") as StyleBoxFlat
	var pressed_box := shared_theme.get_stylebox("pressed", "Button") as StyleBoxFlat
	var disabled_box := shared_theme.get_stylebox("disabled", "Button") as StyleBoxFlat
	for pair in [
		["normal", normal_box],
		["hover", hover_box],
		["pressed", pressed_box],
		["disabled", disabled_box],
	]:
		var state_name: String = pair[0]
		var box: StyleBoxFlat = pair[1]
		check(box != null, "Button %s StyleBoxFlat exists" % state_name)
		if box != null:
			check(not box.anti_aliasing, "Button %s keeps anti_aliasing disabled for crisp pixels" % state_name)
			check_eq(box.corner_radius_top_left, 0, "Button %s has zero top-left corner radius" % state_name)
			check_eq(box.corner_radius_bottom_right, 0, "Button %s has zero bottom-right corner radius" % state_name)

	if normal_box != null and hover_box != null and pressed_box != null and disabled_box != null:
		check(normal_box.bg_color != hover_box.bg_color, "Hover background differs from Normal")
		check(normal_box.bg_color != pressed_box.bg_color, "Pressed background differs from Normal")
		check(normal_box.bg_color != disabled_box.bg_color, "Disabled background differs from Normal")
		check(hover_box.border_color != disabled_box.border_color, "Hover border differs from Disabled")

	# Verify every target screen and HUD surface references the single shared Theme resource.
	var menu := MainMenuScene.instantiate() as Control
	var pause := PauseMenuScene.instantiate() as Control
	var result := ResultPopupScene.instantiate() as Control
	var inventory := InventoryUIScene.instantiate() as Control
	var chest := ChestLootUIScene.instantiate() as Control
	var settings := SettingsUIScene.instantiate() as Control
	var hotbar := HotbarUIScene.instantiate() as Control
	var hud := HUDScene.instantiate() as HUD
	for node in [menu, pause, result, inventory, chest, settings, hotbar, hud]:
		tree.root.add_child(node)
	await tree.process_frame

	for pair in [
		["MainMenu", menu.theme],
		["PauseMenu", pause.theme],
		["ResultPopup", result.theme],
		["InventoryUI", inventory.theme],
		["ChestLootUI", chest.theme],
		["SettingsUI", settings.theme],
		["HotbarUI", hotbar.theme],
		["HUD.MarginContainer", (hud.get_node("MarginContainer") as Control).theme],
		["HUD.BossHealthBanner", (hud.get_node("BossHealthBanner") as Control).theme],
		["HUD.IconTooltip", (hud.get_node("IconTooltip") as Control).theme],
	]:
		var surface_name: String = pair[0]
		var surface_theme: Theme = pair[1]
		check(surface_theme != null, "%s has shared Theme assigned" % surface_name)
		if surface_theme != null:
			check_eq(surface_theme.resource_path, PixelUIThemeScript.THEME_PATH, "%s uses centralized Theme" % surface_name)

	# Verify the visible Vietnamese labels and icon-only hotbar.
	check_eq((menu.get_node("Background/CenterPanel/MarginContainer/VBoxContainer/SubtitleLabel") as Label).text, "Menu chính", "Main Menu subtitle is Vietnamese")
	check_eq((menu.get_node("Background/CenterPanel/MarginContainer/VBoxContainer/PrimaryActions/StartButton") as Button).text, "Chơi mới", "Main Menu Start button is Vietnamese")
	check_eq((menu.get_node("Background/CenterPanel/MarginContainer/VBoxContainer/Actions/QuitButton") as Button).text, "Thoát", "Main Menu Quit button is Vietnamese")
	check_eq((pause.get_node("PanelContainer/VBoxContainer/TitleLabel") as Label).text, "Tạm dừng", "Pause Menu title is Vietnamese")
	check_eq((settings.get_node("SettingsPanel/MarginContainer/VBoxContainer/TitleLabel") as Label).text, "Settings", "Settings title is English")
	check_eq((inventory.get_node("MarginContainer/VBoxContainer/TitleLabel") as Label).text, "Túi đồ [E]", "Inventory title is Vietnamese")
	check_eq((chest.get_node("CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/ChestTitleLabel") as Label).text, "Rương đồ", "Chest title is Vietnamese")
	check_eq(hotbar.get_node("Slots").get_child_count(), 4, "Hotbar contains four icon slots")
	for button in hotbar.get_node("Slots").get_children():
		check(button.text.is_empty(), "Hotbar slot has no text label")

	for node in [menu, pause, result, inventory, chest, settings, hotbar, hud]:
		node.queue_free()
	await tree.process_frame


func test_vt323_pixel_font_integration_license_and_vietnamese_glyph_coverage() -> void:
	check(PixelUIThemeScript.has_approved_pixel_font(), "Approved VT323 pixel font asset exists at res://assets/fonts/VT323-Regular.ttf")
	check(FileAccess.file_exists(PixelUIThemeScript.APPROVED_FONT_LICENSE_PATH), "SIL Open Font License 1.1 file exists at res://assets/fonts/OFL.txt")
	if FileAccess.file_exists(PixelUIThemeScript.APPROVED_FONT_LICENSE_PATH):
		var license_text := FileAccess.get_file_as_string(PixelUIThemeScript.APPROVED_FONT_LICENSE_PATH)
		check(license_text.contains("SIL OPEN FONT LICENSE Version 1.1"), "OFL.txt declares SIL Open Font License Version 1.1")
		check(license_text.contains("VT323"), "OFL.txt attributes The VT323 Project Authors")

	var shared_theme := PixelUIThemeScript.load_shared_theme()
	check(shared_theme != null, "Shared Theme loads with VT323")
	if shared_theme == null:
		return

	var default_font := shared_theme.default_font as FontFile
	check(default_font != null, "Shared Theme defines a FontFile default_font")
	if default_font == null:
		return

	check_eq(default_font.resource_path, PixelUIThemeScript.APPROVED_FONT_PATH, "Shared Theme default_font points to VT323-Regular.ttf")
	check_eq(default_font.get_font_name(), "VT323", "Loaded font family is VT323")
	check_eq(default_font.antialiasing, TextServer.FONT_ANTIALIASING_NONE, "VT323 disables antialiasing for crisp pixel rendering")
	check_eq(default_font.subpixel_positioning, TextServer.SUBPIXEL_POSITIONING_DISABLED, "VT323 disables subpixel positioning")
	check(not default_font.allow_system_fallback, "VT323 disables silent system font fallback")

	# Verify complete Vietnamese alphabet, special letters, all 120 tone-diacritic vowels, and representative sentence.
	for group in [
		["Vietnamese alphabet lowercase", PixelUIThemeScript.VIETNAMESE_ALPHABET_LOWER],
		["Vietnamese alphabet uppercase", PixelUIThemeScript.VIETNAMESE_ALPHABET_UPPER],
		["Vietnamese special lowercase (ă â ê ô ơ ư đ)", PixelUIThemeScript.VIETNAMESE_SPECIAL_LOWER],
		["Vietnamese special uppercase (Ă Â Ê Ô Ơ Ư Đ)", PixelUIThemeScript.VIETNAMESE_SPECIAL_UPPER],
		["Vietnamese accented vowels + tones lowercase", PixelUIThemeScript.VIETNAMESE_TONES_LOWER],
		["Vietnamese accented vowels + tones uppercase", PixelUIThemeScript.VIETNAMESE_TONES_UPPER],
		["Vietnamese representative sentence", PixelUIThemeScript.VIETNAMESE_REPRESENTATIVE_SENTENCE],
		["Main Menu Vietnamese UI copy", "PROCEDURAL DUNGEON Menu chính Nhập seed Để trống để tạo seed ngẫu nhiên Ví dụ: 1000 Bắt đầu Thoát Không thể mở màn chơi."],
		["UI punctuation and HUD symbols", "0123456789 — ° | / % ( ) [ ] : + - . , ! ?"],
	]:
		var label: String = group[0]
		var sample: String = group[1]
		var report: Dictionary = PixelUIThemeScript.verify_vietnamese_glyph_coverage(default_font, sample)
		check(bool(report["ok"]), "%s has 100%% VT323 glyph coverage (missing=%s, zero_glyph=%s)" % [
			label,
			str(report["missing"]),
			str(report["zero_glyph"]),
		])


func test_ui_click_sound_no_hover_sound_and_ui_only_settings_isolation() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var temp_dir := "user://test_issue129_audio_%d" % Time.get_ticks_usec()
	var cfg_path := temp_dir.path_join("settings.cfg")
	DirAccess.make_dir_recursive_absolute(temp_dir)

	var main := MainScene.instantiate() as Main
	main.records_dir = temp_dir.path_join("runs")
	tree.root.add_child(main)
	main.set_process(false)
	await tree.process_frame
	await tree.process_frame

	main.settings_ui.settings_path = cfg_path
	check(main.settings_ui.is_ui_sound_enabled(), "UI Sound defaults to ON")
	check(main.sound_manager.is_ui_sound_enabled(), "SoundManager UI sound starts ON")

	var ui_sound_btn := main.settings_ui.get_node(
		"SettingsPanel/MarginContainer/VBoxContainer/UISoundToggle"
	) as Button
	check(ui_sound_btn != null, "SettingsPanel exposes UISoundToggle")
	check_eq(ui_sound_btn.focus_mode, Control.FOCUS_NONE, "UISoundToggle does not steal gameplay focus")
	check_eq(ui_sound_btn.text, "UI Sound: ON", "UISoundToggle displays ON initially")

	# Hovering a button must never trigger any UI sound.
	var settings_btn := main.settings_ui.get_node("SettingsButton") as Button
	settings_btn.mouse_entered.emit()
	check_eq(main.sound_manager.ui_history.size(), 0, "Hovering a button plays no hover sound")

	# Clicking an active button plays exactly one ui_click without polluting gameplay SFX history.
	var gameplay_history_before: int = main.sound_manager.history.size()
	settings_btn.pressed.emit()
	check_eq(main.sound_manager.ui_history, ["ui_click"] as Array[String], "Button click records one ui_click")
	check_eq(main.sound_manager.history.size(), gameplay_history_before, "UI click stays isolated from gameplay SFX history")

	# Disabled buttons must not play UI click audio.
	var equip_btn := main.inventory_ui.get_node("MarginContainer/VBoxContainer/Actions/EquipButton") as Button
	equip_btn.disabled = true
	equip_btn.pressed.emit()
	check_eq(main.sound_manager.ui_history.size(), 1, "Disabled button does not play UI click sound")
	equip_btn.disabled = false

	# Turning UI Sound OFF persists to settings.cfg, mutes UI clicks, and leaves gameplay SFX & global volume untouched.
	var volume_before: float = main.sound_manager.volume
	var muted_before: bool = main.sound_manager.muted
	ui_sound_btn.button_pressed = false
	check(not main.settings_ui.is_ui_sound_enabled(), "UISoundToggle turns UI Sound OFF")
	check(not main.sound_manager.is_ui_sound_enabled(), "SettingsUI syncs UI Sound OFF to SoundManager")
	check_eq(ui_sound_btn.text, "UI Sound: OFF", "UISoundToggle label updates to OFF")
	check_eq(main.sound_manager.volume, volume_before, "UI Sound toggle does not change global volume")
	check_eq(main.sound_manager.muted, muted_before, "UI Sound toggle does not mute global SoundManager")

	var ui_count_after_off: int = main.sound_manager.ui_history.size()
	settings_btn.pressed.emit()
	check_eq(main.sound_manager.ui_history.size(), ui_count_after_off, "UI button clicks are silent while UI Sound is OFF")

	check(main.sound_manager.play("coin"), "Gameplay SFX still plays while UI Sound is OFF")
	check(main.sound_manager.history.has("coin"), "Gameplay SFX history still records coin while UI Sound is OFF")

	# Reloading SettingsUI from disk preserves UI Sound OFF.
	var reloaded := SettingsUIScene.instantiate() as SettingsUIScript
	reloaded.settings_path = cfg_path
	tree.root.add_child(reloaded)
	var dummy_player := PlayerScript.new()
	reloaded.setup(dummy_player, true)
	check(not reloaded.is_ui_sound_enabled(), "Persisted UI Sound OFF reloads from settings.cfg")

	reloaded.queue_free()
	dummy_player.free()
	main.get_tree().paused = false
	main.queue_free()
	await tree.process_frame
	_remove_dir(temp_dir)


func test_fade_to_black_applies_to_screen_transitions_not_in_game_modals() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await _cleanup_overlay()

	var temp_dir := "user://test_issue129_fade_%d" % Time.get_ticks_usec()
	var main := MainScene.instantiate() as Main
	main.records_dir = temp_dir.path_join("runs")
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	# Opening and closing in-game modals/panels must not spawn or show ScreenTransitionOverlay.
	main.open_pause_menu()
	check(tree.root.get_node_or_null(ScreenTransitionScript.OVERLAY_NAME) == null, "PauseMenu modal does not trigger full-screen black fade")
	main.close_pause_menu()

	main.inventory_ui.open_inventory()
	check(tree.root.get_node_or_null(ScreenTransitionScript.OVERLAY_NAME) == null, "InventoryUI modal does not trigger full-screen black fade")
	main.inventory_ui.close_inventory()

	main.settings_ui.open_panel()
	check(tree.root.get_node_or_null(ScreenTransitionScript.OVERLAY_NAME) == null, "SettingsPanel does not trigger full-screen black fade")
	main.settings_ui.close_panel()

	# Actual screen transition creates a non-blocking black fade veil (no slide offset).
	var overlay := ScreenTransitionScript.ensure_overlay(tree)
	check(overlay != null, "ScreenTransition overlay attaches to SceneTree root")
	if overlay != null:
		overlay.play_fade_from_black(0.20)
		var veil := overlay.get_veil_rect()
		check(overlay.visible, "ScreenTransition veil becomes visible on screen transition")
		check_eq(veil.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Fade veil never blocks mouse input")
		check_eq(veil.position, Vector2.ZERO, "Screen transition uses fade-to-black with zero slide offset")
		check_eq(Color(veil.color.r, veil.color.g, veil.color.b, 1.0), Color.BLACK, "Fade veil color is pure black")
		overlay.cancel_fade()

	main.get_tree().paused = false
	main.queue_free()
	await tree.process_frame
	await _cleanup_overlay()
	_remove_dir(temp_dir)


func test_responsive_16_by_9_layouts_at_1280x720_and_1920x1080() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var original_size: Vector2i = tree.root.size
	var temp_dir := "user://test_issue129_res_%d" % Time.get_ticks_usec()

	var main := MainScene.instantiate() as Main
	main.records_dir = temp_dir.path_join("runs")
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	var menu := MainMenuScene.instantiate() as Control
	tree.root.add_child(menu)
	await tree.process_frame

	for target_res in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		tree.root.size = target_res
		await tree.process_frame
		await tree.process_frame
		var vp := Rect2(Vector2.ZERO, Vector2(target_res))

		# Main Menu CenterPanel stays centered and inside viewport.
		var menu_panel := menu.get_node("Background/CenterPanel") as Control
		check(vp.encloses(menu_panel.get_global_rect()), "MainMenu CenterPanel fits inside %s" % str(target_res))

		# Pause Menu panel fits inside viewport.
		main.open_pause_menu()
		await tree.process_frame
		var pause_panel := main.pause_menu.get_node("PanelContainer") as Control
		check(vp.encloses(pause_panel.get_global_rect()), "PauseMenu PanelContainer fits inside %s" % str(target_res))
		main.close_pause_menu()

		# Inventory & Hotbar fit inside viewport without overlapping each other.
		main.inventory_ui.open_inventory()
		await tree.process_frame
		var inv_rect := (main.inventory_ui.get_node("MarginContainer") as Control).get_global_rect()
		var hotbar_rect := (main.hotbar_ui.get_node("Slots") as Control).get_global_rect()
		check(vp.encloses(inv_rect), "InventoryUI fits inside %s" % str(target_res))
		check(vp.encloses(hotbar_rect), "HotbarUI fits inside %s" % str(target_res))
		check(inv_rect.end.y <= hotbar_rect.position.y, "InventoryUI does not overlap HotbarUI at %s" % str(target_res))
		main.inventory_ui.close_inventory()

		# Chest dual panels fit inside viewport without overlapping each other.
		var chests: Array[TreasureChest] = main.get_treasure_chests()
		if not chests.is_empty():
			main.chest_loot_ui.open_chest(chests[0])
			await tree.process_frame
			var bag_rect := (main.chest_loot_ui.get_node("CenterContainer/MainLayout/DualPanels/PlayerInventoryPanel") as Control).get_global_rect()
			var chest_rect := (main.chest_loot_ui.get_node("CenterContainer/MainLayout/DualPanels/ChestLootPanel") as Control).get_global_rect()
			check(vp.encloses(bag_rect), "Chest PlayerInventoryPanel fits inside %s" % str(target_res))
			check(vp.encloses(chest_rect), "Chest ChestLootPanel fits inside %s" % str(target_res))
			check(not bag_rect.intersects(chest_rect), "Chest dual panels do not overlap at %s" % str(target_res))
			main.chest_loot_ui.close_chest()

		# ResultPopup and SettingsPanel fit inside viewport.
		main.result_popup.show_result(true, "boss defeated", 42, 95.0, 5, 3, 18)
		await tree.process_frame
		var result_rect := (main.result_popup.get_node("PanelContainer") as Control).get_global_rect()
		check(vp.encloses(result_rect), "ResultPopup fits inside %s" % str(target_res))
		main.result_popup.hide_result()

		main.settings_ui.open_panel()
		await tree.process_frame
		var settings_rect := (main.settings_ui.get_node("SettingsPanel") as Control).get_global_rect()
		check(vp.encloses(settings_rect), "SettingsPanel fits inside %s" % str(target_res))
		main.settings_ui.close_panel()

	tree.root.size = original_size
	await tree.process_frame
	menu.queue_free()
	main.get_tree().paused = false
	main.queue_free()
	await tree.process_frame
	_remove_dir(temp_dir)
