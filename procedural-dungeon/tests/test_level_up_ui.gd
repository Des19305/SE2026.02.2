extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const ModalScene := preload("res://scenes/ui/level_up_ui.tscn")
const L10nScript := preload("res://scripts/localization/l10n.gd")
const TranslationsScript := preload("res://scripts/localization/translations.gd")
const PixelTheme := preload("res://assets/ui/pixel_ui_theme.tres")

func test_core_translation_glyphs() -> void:
	var font: Font = PixelTheme.default_font
	for locale in ["vi", "en"]:
		var catalog: Dictionary = TranslationsScript.CATALOG[locale]
		for key in catalog:
			if not key.begins_with("core."):
				continue
			var value: String = catalog[key]
			for i in value.length():
				var code := value.unicode_at(i)
				if code > 32:
					check(font.has_char(code), "%s %s missing glyph U+%04X" % [locale, key, code])

func test_core_icons_are_distinct() -> void:
	var images := {}
	check_eq(UpgradeCores.CORE_IDS.size(), 14, "14 core types")
	for id in UpgradeCores.CORE_IDS:
		var data := HudIcons.core_icon(id).get_image().get_data()
		for previous_id in images:
			check(data != images[previous_id], "Distinct icons for %s and %s" % [id, previous_id])
		images[id] = data

func _collect_label_texts(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	for child in node.get_children():
		_collect_label_texts(child, out)


func test_modal_text_and_input() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var ui := ModalScene.instantiate()
	tree.root.add_child(ui)
	var picked: Array[int] = []
	var pause_count := [0]
	ui.choice_selected.connect(func(index: int) -> void: picked.append(index))
	ui.pause_requested.connect(func() -> void: pause_count[0] += 1)
	for locale in ["vi", "en"]:
		L10nScript.set_locale(locale, false)
		ui.open_choices(3, ["power", "multishot", "heal"], {"power": 1})
		check_eq(ui.get_node("%Cards").get_child_count(), 3, "Three cards")
		check_eq(ui.get_node("%Title").text, L10nScript.t("core.level_up", [3]), "Title localized")
		check_eq(ui.get_node("%Subtitle").text, L10nScript.t("core.choose"), "Subtitle localized")
		var cards := ui.get_node("%Cards")
		var texts: Array[String] = []
		for card in cards.get_children():
			check_eq(card.focus_mode, Control.FOCUS_NONE, "No initial keyboard focus")
			_collect_label_texts(card, texts)
		for value in ["1", "2", "3", UpgradeCores.name_of("power"), UpgradeCores.describe("power", 2),
			L10nScript.t("core.next", [1, 2]), UpgradeCores.name_of("multishot"),
			L10nScript.t("core.new"), L10nScript.t("character.ranger.name"),
			UpgradeCores.describe("multishot", 1), UpgradeCores.describe("heal", 1)]:
			check(texts.has(value), "Localized card text: %s" % value)
		cards.get_child(0).pressed.emit()
		check_eq(picked.size(), 0, "Mouse choice guarded")
		var event := InputEventKey.new()
		event.keycode = KEY_1
		event.pressed = true
		ui._input(event)
		check_eq(picked.size(), 0, "Guard")
		ui._process(0.34)
		ui._input(event)
		check_eq(picked.size(), 0, "Still guarded")
		ui._process(0.02)
		for key in [KEY_F, KEY_R, KEY_SPACE]:
			event.keycode = key
			ui._input(event)
			check(ui.visible, "Non-choice key cannot close modal")
		# ESC requests pause without closing the core modal
		var before_pause: int = pause_count[0]
		event.keycode = KEY_ESCAPE
		ui._input(event)
		check_eq(pause_count[0], before_pause + 1, "ESC emits pause_requested")
		check(ui.visible, "ESC does not close modal")
		# External overlay (PauseMenu) blocks core selection
		ui.set_external_overlay_active(true)
		event.keycode = KEY_1
		ui._input(event)
		ui._process(0.5)
		check_eq(picked.size(), 0, "Overlay blocks selection")
		ui.set_external_overlay_active(false)
		# Each key 1, 2, 3 selects exactly once per turn and blocks double-selection
		for expected_index in range(3):
			ui.open_choices(3, ["power", "fan_shot", "heal"], {"power": 1})
			ui._process(0.4)
			event.keycode = KEY_1 + expected_index
			ui._input(event)
			# Simultaneous second key and mouse click in the same turn must be ignored
			event.keycode = KEY_1 + ((expected_index + 1) % 3)
			ui._input(event)
			ui.get_node("%Cards").get_child((expected_index + 2) % 3).pressed.emit()
			check(ui.is_selection_locked(), "Selection locked during confirmation")
			ui._process(0.5)
			ui.close_choices()
		check_eq(picked, [0, 1, 2], "Number keys each select once")
		picked.clear()
		# Mouse click selects the exact same way
		ui.open_choices(3, ["power", "fan_shot", "heal"], {"power": 1})
		ui._process(0.4)
		ui.get_node("%Cards").get_child(2).pressed.emit()
		ui._process(0.5)
		check_eq(picked, [2], "Mouse click selects card")
		picked.clear()
		ui.close_choices()
	ui.queue_free()
	await tree.process_frame
	L10nScript.set_locale("vi", false)

func test_layout_and_hud() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main := MainScene.instantiate() as Main
	main.auto_start_run = false
	main.records_dir = "user://level_ui/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	main.set_process(false)
	await tree.process_frame
	check(main.start_run(42, Main.DEFAULT_RUN_CONFIG.merged({"upgrade_cores": true}, true))["ok"], "Start")
	var levels := {}
	for id in UpgradeCores.CORE_IDS:
		levels[id] = 1
	main.player._core_levels = levels
	main.player.cores_changed.emit()
	main.level_progress.add(8)
	var unlock_levels := levels.duplicate()
	unlock_levels.erase("fan_shot")
	unlock_levels.erase("explosive_arrow")
	var layout_cases := [
		{"offers": ["explosive_arrow", "wide_slash", "poison"], "levels": levels},
		{"offers": ["fan_shot", "explosive_arrow", "poison"], "levels": unlock_levels},
	]
	for locale in ["vi", "en"]:
		L10nScript.set_locale(locale, false)
		for viewport_size in [Vector2i(1280, 720), Vector2i(960, 540)]:
			tree.root.size = viewport_size
			for layout_case in layout_cases:
				main.level_up_ui.open_choices(2, layout_case["offers"], layout_case["levels"])
				await tree.process_frame
				await tree.process_frame
				var rect: Rect2 = main.level_up_ui.get_node("%Panel").get_global_rect()
				check(main.get_viewport().get_visible_rect().encloses(rect), "Modal inside viewport: %s" % rect)
				for card in main.level_up_ui.get_node("%Cards").get_children():
					check(rect.encloses(card.get_global_rect()), "Card inside panel")
					for element in card.get_child(0).get_children():
						check(card.get_global_rect().encloses(element.get_global_rect()), "Card content inside card")
				for badge in main.level_up_ui.get_node("%Owned").get_children():
					check(rect.encloses(badge.get_global_rect()), "Owned icon inside panel")
				main.level_up_ui.close_choices()
			for badge in main.hud.get_node("%CoreIcons").get_children():
				check(main.hud.get_player_hud_rect().encloses(badge.get_global_rect()), "HUD icon inside HUD")
				check(not badge.tooltip_text.is_empty(), "HUD icon tooltip")
			check_eq(main.hud.get_node("%CoreIcons").get_child_count(), 14, "14 icons")
			check_eq(main.hud.get_node("%LevelLabel").text, L10nScript.t("core.level", [2]), "Level text")
			check_eq(main.hud.get_node("%XPLabel").text, "3/7", "XP text")
			check_eq(main.hud.get_node("%XPBar").value, 3.0, "XP bar")
			check(main.get_viewport().get_visible_rect().encloses(main.hud.get_player_hud_rect()), "HUD inside viewport")
	main.queue_free()
	await tree.process_frame
	L10nScript.set_locale("vi", false)

