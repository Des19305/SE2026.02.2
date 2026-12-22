extends "res://tests/test_case.gd"

const MainMenuScene := preload("res://scenes/ui/main_menu.tscn")
const MainScene := preload("res://main.tscn")
const SettingsUIScene := preload("res://scenes/ui/settings_ui.tscn")
const SettingsUIScript := preload("res://scenes/ui/settings_ui.gd")
const TranslationsScript := preload("res://scripts/localization/translations.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")


func before_each() -> void:
	L10nScript.set_locale(L10nScript.LOCALE_VI, false)
	Main.take_queued_start_seed()
	Main.take_queued_continue()


func after_each() -> void:
	L10nScript.set_locale(L10nScript.LOCALE_VI, false)
	Main.take_queued_start_seed()
	Main.take_queued_continue()


func test_translation_catalog_has_complete_vi_and_en_parity() -> void:
	var report := TranslationsScript.validate_catalog()
	check(bool(report["ok"]), "All translation keys must exist in both vi and en: %s" % str(report))


func test_language_default_vi_and_persistence_round_trip() -> void:
	var temp_dir := "user://test_l10n_%d" % Time.get_ticks_usec()
	var cfg_path := temp_dir.path_join("settings.cfg")
	DirAccess.make_dir_recursive_absolute(temp_dir)

	# Fresh profile defaults to Vietnamese.
	check_eq(L10nScript.read_persisted_locale(cfg_path), L10nScript.LOCALE_VI,
		"Fresh profile without saved config must default to Vietnamese")

	# Persist English via SettingsUI and verify reload.
	var tree := Engine.get_main_loop() as SceneTree
	var settings_ui := SettingsUIScene.instantiate() as SettingsUIScript
	settings_ui.settings_path = cfg_path
	tree.root.add_child(settings_ui)
	settings_ui.setup(null, true)
	check_eq(settings_ui.get_language(), L10nScript.LOCALE_VI, "SettingsUI starts in vi")

	settings_ui.set_language(L10nScript.LOCALE_EN, true)
	check_eq(L10nScript.get_locale(), L10nScript.LOCALE_EN, "Switching to English updates L10n immediately")
	check_eq(L10nScript.read_persisted_locale(cfg_path), L10nScript.LOCALE_EN,
		"English selection persists to settings.cfg")

	# Reset in-memory locale and reload in a fresh SettingsUI.
	L10nScript.set_locale(L10nScript.LOCALE_VI, false)
	var reloaded := SettingsUIScene.instantiate() as SettingsUIScript
	reloaded.settings_path = cfg_path
	tree.root.add_child(reloaded)
	reloaded.setup(null, true)
	check_eq(reloaded.get_language(), L10nScript.LOCALE_EN, "Reloaded SettingsUI restores persisted English")
	check_eq(L10nScript.get_locale(), L10nScript.LOCALE_EN, "Reloaded SettingsUI updates active locale to English")

	settings_ui.queue_free()
	reloaded.queue_free()
	await tree.process_frame


func test_main_menu_dark_fantasy_settings_and_seed_entry_flow() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var menu := MainMenuScene.instantiate() as MainMenu
	menu.auto_refresh_continue_state = false
	tree.root.add_child(menu)
	await tree.process_frame

	# Animated illustrated dungeon background exists, loads texture, uses nearest filter, and does not block input.
	check(menu.background != null, "MainMenu must have animated Dark Fantasy background")
	check(menu.background.has_background_texture(), "MainMenu background must load illustrated dungeon texture")
	check_eq(menu.background.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST,
		"Pixel-art dungeon background must use nearest-neighbor filtering")
	check_eq(menu.background.mouse_filter, Control.MOUSE_FILTER_IGNORE,
		"Animated background must not block mouse input")

	# Default Vietnamese labels.
	check_eq(menu.start_button.text, "Chơi mới", "New Game button defaults to Vietnamese")
	check_eq(menu.continue_button.text, "Tiếp tục", "Continue button defaults to Vietnamese")
	check_eq(menu.settings_button.text, "Cài đặt", "Settings button defaults to Vietnamese")
	check_eq(menu.quit_button.text, "Thoát", "Quit button defaults to Vietnamese")
	check(menu.continue_button.disabled, "Continue must be disabled when no unfinished run")

	# Main Menu -> Settings -> change language -> Back -> Main Menu (localized immediately).
	menu.open_settings()
	check(menu.settings_ui.is_panel_open(), "Settings opens from Main Menu")
	check_eq(menu.settings_ui.get_open_origin(), SettingsUIScript.Origin.MAIN_MENU,
		"Settings tracks MAIN_MENU origin")
	menu.settings_ui.set_language(L10nScript.LOCALE_EN, false)
	check_eq(menu.start_button.text, "New Game", "MainMenu updates to English immediately")
	check_eq(menu.settings_button.text, "Settings", "Settings button updates to English immediately")
	menu.close_settings()
	check(not menu.settings_ui.is_panel_open(), "Settings closes back to Main Menu")
	check(menu.center_panel.visible, "Main Menu center panel is visible after closing Settings")

	# Main Menu -> New Game -> Seed Entry -> Back (no run started).
	var started_seeds: Array[int] = []
	menu.new_game_handler = func(s: int) -> Dictionary:
		started_seeds.append(s)
		return {"ok": true}

	menu._on_start_pressed()
	check(menu.is_seed_entry_open(), "Selecting New Game opens dedicated Seed Entry screen")
	menu._on_seed_back_pressed()
	check(not menu.is_seed_entry_open(), "Back closes Seed Entry screen")
	check_eq(started_seeds.size(), 0, "Back must not start a run")

	# Whitespace-only input uses random seed.
	menu._on_start_pressed()
	menu.seed_input.text = "   "
	menu._on_seed_start_pressed()
	check_eq(started_seeds.size(), 1, "Whitespace seed starts run")
	check_eq(started_seeds[0], Main.RANDOM_SEED, "Whitespace seed resolves to Main.RANDOM_SEED")

	# Invalid seed rejected with localized English error.
	menu._on_start_pressed()
	menu.seed_input.text = "abc"
	menu._on_seed_start_pressed()
	check_eq(started_seeds.size(), 1, "Invalid seed must not start a run")
	check(not menu.seed_error_label.text.is_empty(), "Invalid seed must display localized error")

	# Valid manual seed passes verbatim.
	menu.seed_input.text = "12345"
	menu._on_seed_start_pressed()
	check_eq(started_seeds.size(), 2, "Valid manual seed starts run")
	check_eq(started_seeds[1], 12345, "Valid manual seed passed verbatim")

	menu.queue_free()
	await tree.process_frame


func test_pause_to_settings_language_switch_preserves_pause_and_hides_hud_settings() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	tree.paused = false
	var main := MainScene.instantiate() as Main
	main.records_dir = "user://test_pause_l10n_%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	# HUD must NOT show a Settings button.
	var hud_settings_btn := main.settings_ui.get_node_or_null("SettingsButton") as Button
	check(hud_settings_btn == null or not hud_settings_btn.visible,
		"Settings button must not be visible in the in-game HUD")

	# Active Run -> Pause -> Settings -> change language -> Back -> Pause (still paused).
	check(main.open_pause_menu(), "Pause menu opens")
	check(main.get_tree().paused, "Game is paused")
	var ticks_before := main.tick_counter

	main.pause_menu.get_node("PanelContainer/VBoxContainer/Buttons/SettingsButton").emit_signal("pressed")
	check(main.settings_ui.is_panel_open(), "Settings opens from Pause Menu")
	check(main.get_tree().paused, "Game remains paused while Settings is open")
	check(not main.pause_menu.visible, "Pause Menu hidden while Settings is open")

	main.settings_ui.set_language(L10nScript.LOCALE_EN, false)
	main._process(Main.FIXED_TICK_SECONDS * 3.0)
	check_eq(main.tick_counter, ticks_before, "Ticks stay frozen while Settings is open")

	main.settings_ui.close_panel()
	check(not main.settings_ui.is_panel_open(), "Settings closes")
	check(main.pause_menu.is_pause_open() and main.pause_menu.visible,
		"Closing Settings returns to Pause Menu")
	check(main.get_tree().paused, "Game remains paused after closing Settings")
	check_eq(
		(main.pause_menu.get_node("PanelContainer/VBoxContainer/TitleLabel") as Label).text,
		"Paused",
		"Pause Menu reflects English immediately on return from Settings"
	)

	# Resume from Pause works normally.
	main.pause_menu.get_node("PanelContainer/VBoxContainer/Buttons/ContinueButton").emit_signal("pressed")
	check(not main.pause_menu.is_pause_open(), "Continue closes Pause Menu")
	check(not main.get_tree().paused, "Continue resumes gameplay")

	main.queue_free()
	await tree.process_frame


func test_shared_ui_theme_enforces_50_percent_panel_transparency_with_opaque_borders_and_text() -> void:
	var theme := PixelUITheme.load_shared_theme()
	check(theme != null, "Shared PixelUITheme must load")

	for variation in [
		&"PanelContainer",
		&"PixelDialogPanel",
		&"PixelModalBackdrop",
		&"PixelBagPanel",
		&"PixelChestPanel",
	]:
		var style := theme.get_stylebox("panel", variation) as StyleBoxFlat
		check(style != null, "%s must have a StyleBoxFlat" % str(variation))
		if style != null:
			check(is_equal_approx(style.bg_color.a, 0.50),
				"%s background opacity must be 50%% (got %.2f)" % [str(variation), style.bg_color.a])
			check(is_equal_approx(style.border_color.a, 1.0),
				"%s border opacity must remain 100%% (got %.2f)" % [str(variation), style.border_color.a])

	for hud_var in [&"PixelHudPanel", &"PixelHotbarPanel", &"PixelBannerPanel"]:
		var hud_style := theme.get_stylebox("panel", hud_var) as StyleBoxFlat
		check(hud_style != null, "%s must have a StyleBoxFlat" % str(hud_var))
		if hud_style != null:
			check(hud_style.bg_color.a >= 0.25 and hud_style.bg_color.a <= 0.35,
				"%s HUD opacity must be 25-35%% (got %.2f)" % [str(hud_var), hud_style.bg_color.a])
			check(is_equal_approx(hud_style.border_color.a, 1.0),
				"%s HUD border opacity must remain 100%%" % str(hud_var))

	var btn_normal := theme.get_stylebox("normal", "Button") as StyleBoxFlat
	check(btn_normal != null and btn_normal.bg_color.a >= 0.65 and btn_normal.bg_color.a <= 0.80,
		"Button normal background opacity must be 65-80%%")
	check(is_equal_approx(theme.get_color("font_color", "Label").a, 1.0),
		"Label text must remain 100%% opaque")
	check(is_equal_approx(theme.get_color("font_color", "Button").a, 1.0),
		"Button text must remain 100%% opaque")


func test_bilingual_item_catalog_dynamic_strings_and_vietnamese_glyphs() -> void:
	# Every item in HudIcons.ITEMS must have a matching English entry in HudIcons.ITEMS_EN.
	for item_id in HudIcons.ITEMS.keys():
		check(HudIcons.ITEMS_EN.has(item_id), "HudIcons.ITEMS_EN missing key: %s" % str(item_id))

	# Verify runtime switching updates item names and parameterized strings cleanly.
	L10nScript.set_locale(L10nScript.LOCALE_VI, false)
	check_eq(HudIcons.item_info("healing_potion")[0], "Bình máu", "VI item name")
	check_eq(HudIcons.item_info("piercing_arrows")[0], "Tên xuyên", "VI boon name")
	check_eq(L10nScript.t("shop.buy", [1]), "Mua [1]", "VI parameterized shop buy")
	check_eq(L10nScript.t("hud.floor_banner", [2, 3]), "Tầng 2 / 3", "VI floor banner")

	L10nScript.set_locale(L10nScript.LOCALE_EN, false)
	check_eq(HudIcons.item_info("healing_potion")[0], "Healing Potion", "EN item name")
	check_eq(HudIcons.item_info("piercing_arrows")[0], "Piercing Arrows", "EN boon name")
	check_eq(L10nScript.t("shop.buy", [1]), "Buy [1]", "EN parameterized shop buy")
	check_eq(L10nScript.t("hud.floor_banner", [2, 3]), "Floor 2 / 3", "EN floor banner")

	# Verify VT323 pixel font covers all Vietnamese diacritics.
	var glyph_report := PixelUITheme.verify_vietnamese_glyph_coverage()
	check(bool(glyph_report["ok"]), "VT323 pixel font must cover all Vietnamese glyphs: %s" % str(glyph_report))


func test_single_visible_panel_stack_and_close_first_shortcuts() -> void:
	var tree := Engine.get_main_loop() as SceneTree

	# 1. MainMenu -> SeedEntry -> ConfirmNewGame -> Cancel -> Back stack behavior
	var menu := MainMenuScene.instantiate() as MainMenu
	menu.auto_refresh_continue_state = false
	tree.root.add_child(menu)
	await tree.process_frame

	check(menu.center_panel.visible, "Main Menu center panel is initially visible")
	menu.set_unfinished_run_state(true, {"floor": 2, "hp": 80, "coins": 20, "seed": 42})

	menu.open_seed_entry()
	check(menu.seed_entry_overlay.visible, "Seed Entry becomes visible")
	check(not menu.center_panel.visible, "Main Menu center panel is hidden while Seed Entry is open")

	menu.seed_input.text = "777"
	menu._on_seed_start_pressed()
	check(menu.confirm_new_game_overlay.visible, "Confirm New Game becomes visible")
	check(not menu.seed_entry_overlay.visible, "Seed Entry is hidden while Confirm New Game is open")
	check(not menu.center_panel.visible, "Main Menu stays hidden while Confirm New Game is open")

	menu._on_cancel_new_game_pressed()
	check(not menu.confirm_new_game_overlay.visible, "Confirm New Game closes on cancel")
	check(menu.seed_entry_overlay.visible, "Seed Entry is restored on cancel")
	check_eq(menu.seed_input.text, "777", "Restored Seed Entry preserves entered seed text")

	menu.close_seed_entry()
	check(not menu.seed_entry_overlay.visible, "Seed Entry closes on back")
	check(menu.center_panel.visible, "Main Menu center panel is restored on back")

	menu.queue_free()
	await tree.process_frame

	# 2. Gameplay Close First policy for R and ESC
	tree.paused = false
	var main := MainScene.instantiate() as Main
	main.records_dir = "user://test_panel_stack_%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	# R while PauseMenu is active must NOT open Inventory
	check(main.open_pause_menu(), "Pause Menu opens")
	var r_event := InputEventKey.new()
	r_event.keycode = KEY_R
	r_event.pressed = true
	main.inventory_ui._input(r_event)
	check(not main.inventory_ui.is_inventory_open(), "R while Pause Menu is active must not open Inventory")

	# R while Settings is active must NOT open Inventory
	main.pause_menu.get_node("PanelContainer/VBoxContainer/Buttons/SettingsButton").emit_signal("pressed")
	check(main.settings_ui.is_panel_open(), "Settings opens from Pause Menu")
	check(not main.pause_menu.visible, "Pause Menu hidden while Settings is open")
	main.inventory_ui._input(r_event)
	check(not main.inventory_ui.is_inventory_open(), "R while Settings is active must not open Inventory")

	main.settings_ui.close_panel()
	main.close_pause_menu()

	# ESC while Inventory is active closes Inventory ONLY (does not open Pause Menu)
	check(main.inventory_ui.open_inventory(), "Inventory opens during gameplay")
	var esc_event := InputEventKey.new()
	esc_event.keycode = KEY_ESCAPE
	esc_event.pressed = true
	main.inventory_ui._input(esc_event)
	check(not main.inventory_ui.is_inventory_open(), "ESC closes Inventory")
	check(not main.pause_menu.is_pause_open(), "ESC closing Inventory must not open Pause Menu")

	main.queue_free()
	await tree.process_frame
