extends "res://tests/test_case.gd"
## Player HUD icon layout, state sync, and non-overlap geometry tests (Issue #87).

const MainScene := preload("res://main.tscn")
const HUDScene := preload("res://scenes/hud/hud.tscn")
const ItemDataScript := preload("res://scripts/inventory/item_data.gd")
const ItemDatabaseScript := preload("res://scripts/inventory/item_database.gd")
const InventoryManagerScript := preload("res://scripts/inventory/inventory_manager.gd")
const EquipmentManagerScript := preload("res://scripts/inventory/equipment_manager.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const RoomReward := preload("res://scripts/loot/room_reward.gd")


var _saved_paused := false


func _spawn_main(records_dir: String) -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	_saved_paused = tree.paused
	tree.paused = false
	var main := MainScene.instantiate() as Main
	main.records_dir = records_dir
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame
	return main


func _cleanup_main(main: Main, records_dir: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if is_instance_valid(main):
		main.queue_free()
		await tree.process_frame
	tree.paused = _saved_paused
	_remove_dir(records_dir)


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)


func test_player_hud_icons_exist_with_pixel_textures() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var hud: HUD = HUDScene.instantiate() as HUD
	tree.root.add_child(hud)
	await tree.process_frame

	var icon_paths := {
		"HeartIcon": "MarginContainer/VBoxContainer/HPRow/HeartIcon",
		"CoinIcon": "MarginContainer/VBoxContainer/CoinsSpeedRow/CoinGroup/CoinIcon",
		"SpeedIcon": "MarginContainer/VBoxContainer/CoinsSpeedRow/SpeedGroup/SpeedIcon",
		"BagIcon": "MarginContainer/VBoxContainer/BagGearRow/BagGroup/BagIcon",
		"ArmorIcon": "MarginContainer/VBoxContainer/BagGearRow/GearGroup/ArmorIcon",
		"HelmIcon": "MarginContainer/VBoxContainer/BagGearRow/GearGroup/HelmIcon",
		"FloorIcon": "MarginContainer/VBoxContainer/FloorSeedRow/FloorGroup/FloorIcon",
		"BuffIcon": "MarginContainer/VBoxContainer/BuffsRow/BuffIcon",
	}
	for icon_name in icon_paths:
		var icon_rect := hud.get_node_or_null(icon_paths[icon_name]) as TextureRect
		check(icon_rect != null, "%s node should exist" % icon_name)
		if icon_rect != null:
			check(icon_rect.texture != null, "%s must have a non-empty texture" % icon_name)
			if icon_rect.texture != null:
				check_eq(icon_rect.texture.get_size(), Vector2(16, 16), "%s texture should be 16x16" % icon_name)
			check_eq(icon_rect.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "%s must use nearest filtering" % icon_name)
			check_eq(icon_rect.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s must ignore mouse clicks" % icon_name)
			check(not icon_rect.tooltip_text.is_empty(), "%s must define a hover description" % icon_name)

	var hp_bar := hud.get_node_or_null("MarginContainer/VBoxContainer/HPRow/HPBar") as ProgressBar
	check(hp_bar != null, "HPBar must exist")
	if hp_bar != null:
		check(hp_bar.size.x > 0.0 and hp_bar.size.x <= 105.0, "HPBar width (%.1f) should be shortened to ~100px" % hp_bar.size.x)

	var seed_label := hud.get_node_or_null("MarginContainer/VBoxContainer/FloorSeedRow/SeedLabel") as Label
	check(seed_label != null, "SeedLabel must exist")
	if seed_label != null:
		check(seed_label.text.begins_with("Seed:"), "Seed must remain rendered as 'Seed: <value>' text")

	hud.queue_free()
	await tree.process_frame


func test_player_hp_bar_and_label_update_on_damage_heal_and_max_hp() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var item_db := ItemDatabaseScript.new()
	var run_manager := RunManagerScript.new()
	var player: Player = PlayerScript.new()
	player.invulnerability_duration = 0.0
	var inventory := InventoryManagerScript.new(item_db, run_manager)
	var equipment := EquipmentManagerScript.new(item_db, inventory, run_manager, player)
	var hud: HUD = HUDScene.instantiate() as HUD
	tree.root.add_child(hud)
	hud.setup(player, equipment, inventory, run_manager)
	await tree.process_frame

	var hp_label: Label = hud.get_node("MarginContainer/VBoxContainer/HPRow/HPLabel")
	var hp_bar: ProgressBar = hud.get_node("MarginContainer/VBoxContainer/HPRow/HPBar")
	var buffs_row: Control = hud.get_node("MarginContainer/VBoxContainer/BuffsRow")
	var buffs_label: Label = hud.get_node("MarginContainer/VBoxContainer/BuffsRow/BuffsLabel")

	check_eq(hp_label.text, "100 / 100", "Initial HP label shows 100 / 100")
	check_eq(int(hp_bar.value), 100, "Initial HP bar value is 100")
	check_eq(int(hp_bar.max_value), 100, "Initial HP bar max_value is 100")
	var fill_style := hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	check(fill_style != null, "HPBar has a StyleBoxFlat fill")
	if fill_style != null:
		check_eq(fill_style.bg_color, HUD.HP_COLOR_HIGH, "Full HP uses high-HP bar color")

	player.take_damage(50)
	check_eq(hp_label.text, "50 / 100", "Damage updates HPLabel to 50 / 100")
	check_eq(int(hp_bar.value), 50, "Damage updates HPBar value to 50")
	fill_style = hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill_style != null:
		check_eq(fill_style.bg_color, HUD.HP_COLOR_MID, "50% HP switches bar color to mid")

	player.take_damage(30)
	check_eq(hp_label.text, "20 / 100", "Damage updates HPLabel to 20 / 100")
	check_eq(int(hp_bar.value), 20, "Damage updates HPBar value to 20")
	fill_style = hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill_style != null:
		check_eq(fill_style.bg_color, HUD.HP_COLOR_LOW, "20% HP switches bar color to low")

	player.heal(60)
	check_eq(hp_label.text, "80 / 100", "Healing updates HPLabel to 80 / 100")
	check_eq(int(hp_bar.value), 80, "Healing updates HPBar value to 80")
	fill_style = hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill_style != null:
		check_eq(fill_style.bg_color, HUD.HP_COLOR_HIGH, "80% HP restores high-HP bar color")

	player.set_max_hp_effects({
		"test_helm": {
			"type": "stat",
			"stat": "max_hp",
			"operation": "add",
			"value": 20,
			"hp_behavior": "increase_max_only",
		}
	})
	check_eq(hp_label.text, "80 / 120", "Max HP change updates HPLabel to 80 / 120")
	check_eq(int(hp_bar.max_value), 120, "Max HP change updates HPBar max_value to 120")
	check_eq(int(hp_bar.value), 80, "Max-only change keeps HPBar value at 80")
	check(buffs_row.visible and buffs_label.visible and buffs_label.text.contains("Max HP +20"), "BuffsLabel shows Max HP +20")

	hud.queue_free()
	await tree.process_frame
	player.free()
	run_manager.free()


func test_coins_speed_bag_gear_floor_and_seed_update_accurately() -> void:
	var records_dir := "user://test_player_hud_stats/%d" % Time.get_ticks_usec()
	var main := await _spawn_main(records_dir)

	var coins_label: Label = main.hud.get_node("MarginContainer/VBoxContainer/CoinsSpeedRow/CoinGroup/CoinsLabel")
	var speed_label: Label = main.hud.get_node("MarginContainer/VBoxContainer/CoinsSpeedRow/SpeedGroup/SpeedLabel")
	var bag_label: Label = main.hud.get_node("MarginContainer/VBoxContainer/BagGearRow/BagGroup/BagLabel")
	var gear_label: Label = main.hud.get_node("MarginContainer/VBoxContainer/BagGearRow/GearGroup/GearLabel")
	var floor_group: Control = main.hud.get_node("MarginContainer/VBoxContainer/FloorSeedRow/FloorGroup")
	var floor_label: Label = main.hud.get_node("MarginContainer/VBoxContainer/FloorSeedRow/FloorGroup/FloorLabel")
	var seed_label: Label = main.hud.get_node("MarginContainer/VBoxContainer/FloorSeedRow/SeedLabel")

	check_eq(coins_label.text, "0", "CoinsLabel starts at 0")
	check_eq(main.hud.get_coins(), 0, "HUD get_coins starts at 0")
	check_eq(speed_label.text, "100%", "SpeedLabel starts at 100%")
	check_eq(bag_label.text, "0/12", "BagLabel starts at 0/12")
	check_eq(gear_label.text, "0", "GearLabel starts at 0")
	check(floor_group.visible, "FloorGroup visible on 3-floor run")
	check_eq(floor_label.text, "1/3", "FloorLabel shows 1/3")
	check_eq(seed_label.text, "Seed: 42", "SeedLabel shows Seed: 42")
	check(main.get_node_or_null("RewardStatusUI") == null, "Standalone top-right RewardStatusUI sound label is removed")

	main.room_reward_manager.add_coins(15)
	check_eq(coins_label.text, "15", "add_coins updates HUD CoinsLabel")
	check_eq(main.hud.get_coins(), 15, "add_coins updates HUD get_coins")

	main.room_reward_manager._drops[Vector2i(1, 1)] = {"kind": RoomReward.Kind.COIN, "amount": 7}
	main.player.moved.emit(Vector2i(1, 1))
	check_eq(coins_label.text, "22", "Picking up floor coins updates HUD CoinsLabel")

	main.player.set_movement_speed_multiplier("test_slow", 0.5)
	await (Engine.get_main_loop() as SceneTree).process_frame
	check_eq(speed_label.text, "50%", "SpeedLabel reflects movement slow")
	main.player.clear_movement_slow("test_slow")
	await (Engine.get_main_loop() as SceneTree).process_frame
	check_eq(speed_label.text, "100%", "SpeedLabel restores 100% after clearing slow")

	check(main.inventory_manager.add_item("vital_helm", 1), "Add vital_helm to inventory")
	check(main.inventory_manager.add_item("vital_armor", 1), "Add vital_armor to inventory")
	check_eq(bag_label.text, "2/12", "BagLabel reflects 2 used inventory slots")
	check(main.equipment_manager.equip_item("vital_helm", "helmet")["ok"], "Equip vital_helm")
	check_eq(bag_label.text, "1/12", "Equipping moves item out of bag")
	check_eq(gear_label.text, "1", "GearLabel updates to 1 equipped item")
	check(main.equipment_manager.equip_item("vital_armor", "armor")["ok"], "Equip vital_armor")
	check_eq(bag_label.text, "0/12", "BagLabel updates to 0/12")
	check_eq(gear_label.text, "2", "GearLabel updates to 2 equipped items")

	main.hud.set_floor(2, 3)
	check_eq(floor_label.text, "2/3", "FloorLabel updates to 2/3")

	main.run_manager.end_run(false, "reset stats test")
	check(main.start_run(73, Main.DEFAULT_RUN_CONFIG).get("ok", false), "New run should start")
	await (Engine.get_main_loop() as SceneTree).process_frame
	check_eq(coins_label.text, "0", "New run resets HUD CoinsLabel to 0")
	check_eq(gear_label.text, "0", "New run resets HUD GearLabel to 0")
	check_eq(bag_label.text, "0/12", "New run resets HUD BagLabel to 0/12")
	check_eq(floor_label.text, "1/3", "New run resets FloorLabel to 1/3")
	check_eq(seed_label.text, "Seed: 73", "New run updates SeedLabel to Seed: 73")

	await _cleanup_main(main, records_dir)


func test_active_buffs_display_updates_with_run_boons_and_clears_on_reset() -> void:
	var records_dir := "user://test_player_hud_buffs/%d" % Time.get_ticks_usec()
	var main := await _spawn_main(records_dir)

	var buffs_row: Control = main.hud.get_node("MarginContainer/VBoxContainer/BuffsRow")
	var buffs_label: Label = main.hud.get_node("MarginContainer/VBoxContainer/BuffsRow/BuffsLabel")
	check(not buffs_row.visible and not buffs_label.visible, "BuffsRow and BuffsLabel start hidden with no active boons")
	check_eq(buffs_label.text, "", "BuffsLabel text starts empty")
	check(main.hud.get_active_buffs().is_empty(), "Active buffs list starts empty")

	check(main.player.add_run_boon("attack_damage", 5)["ok"], "Damage boon should apply")
	check(buffs_row.visible and buffs_label.visible, "BuffsRow and BuffsLabel become visible when damage boon is active")
	check(buffs_label.text.contains("(1)") and buffs_label.text.contains("Damage +5"), "BuffsLabel displays count and Damage +5")
	check(main.hud.get_active_buffs().has("Damage +5"), "get_active_buffs includes Damage +5")

	check(main.player.add_run_boon("attack_interval", 0.75)["ok"], "Fire rate boon should apply")
	check(buffs_label.text.contains("(2)"), "BuffsLabel displays count (2)")
	check(buffs_label.text.contains("Damage +5"), "BuffsLabel retains Damage +5")
	check(buffs_label.text.contains("Fire Rate +33%"), "BuffsLabel displays Fire Rate +33%")

	main.player.reset_hp()
	check(not buffs_row.visible and not buffs_label.visible, "BuffsRow and BuffsLabel hide after player.reset_hp()")
	check_eq(buffs_label.text, "", "BuffsLabel clears text after player.reset_hp()")
	check(main.hud.get_active_buffs().is_empty(), "Active buffs list clears after player.reset_hp()")

	check(main.player.add_run_boon("pierce_count", 1)["ok"], "Pierce boon should apply")
	check(buffs_label.text.contains("Pierce +1"), "BuffsLabel displays Pierce +1")
	main.player.reset_hp()
	check(not buffs_row.visible, "Reset hides BuffsRow when pierce was the only boon")

	var bow := ItemDataScript.new()
	bow.id = "test_hud_bow"
	bow.name = "Test HUD Bow"
	bow.category = "Equipment"
	bow.item_type = "equipment"
	bow.allowed_slot_types = ["weapon"]
	bow.slots_required = 1
	bow.max_stack = 1
	bow.stats = {"attack_damage": 4, "attack_speed": 0.5, "extra_projectiles": 1, "bounce_count": 2}
	check(main.register_item_definition(bow)["ok"], "Register the HUD test bow")
	check(main.inventory_manager.add_item(bow.id), "Add the HUD test bow to inventory")
	check(main.equipment_manager.equip_item(bow.id, "weapon_1")["ok"], "Equip the HUD test bow")
	check_eq(main.hud.get_active_buffs(), ["Damage +4", "Fire Rate +50%", "Multi-Shot +1", "Bounce +2"],
		"HUD updates matching stats when equipment changes")
	check(main.equipment_manager.unequip_item("weapon_1")["ok"], "Unequip the HUD test bow")
	check(not buffs_row.visible, "Unequipping the bow clears its buffs")

	check(main.player.add_run_boon("attack_damage", 8)["ok"], "Second damage boon should apply")
	check(buffs_row.visible and buffs_label.text.contains("Damage +8"), "BuffsLabel displays Damage +8")

	main.run_manager.end_run(false, "reset boons test")
	check(main.start_run(42, Main.DEFAULT_RUN_CONFIG).get("ok", false), "New run should start")
	await (Engine.get_main_loop() as SceneTree).process_frame
	check(not buffs_row.visible and not buffs_label.visible, "BuffsRow and BuffsLabel stay hidden after new run")
	check_eq(buffs_label.text, "", "BuffsLabel text clears on new run")
	check(main.hud.get_active_buffs().is_empty(), "Active buffs clear on new run")

	await _cleanup_main(main, records_dir)


func test_player_hud_never_overlaps_minimap_or_boss_banner_at_standard_resolutions() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var original_size := tree.root.size
	var records_dir := "user://test_player_hud_geometry/%d" % Time.get_ticks_usec()
	var main := await _spawn_main(records_dir)

	var boss_banner: Control = main.hud.get_node("BossHealthBanner")
	var settings_button: Control = main.settings_ui.get_node("SettingsButton") as Control
	var hud_margin: MarginContainer = main.hud.get_node("MarginContainer") as MarginContainer

	check_eq(hud_margin.anchor_left, 0.0, "Player HUD anchor_left must stay 0.0")
	check_eq(hud_margin.anchor_top, 0.0, "Player HUD anchor_top must stay 0.0")
	check_eq(hud_margin.anchor_right, 0.0, "Player HUD anchor_right must stay 0.0")
	check_eq(hud_margin.anchor_bottom, 0.0, "Player HUD anchor_bottom must stay 0.0")

	var initial_rect: Rect2 = main.hud.get_player_hud_rect()
	check(initial_rect.size.x > 160.0 and initial_rect.size.x < 260.0,
		"Initial Player HUD width (%.1f) must fit its compact state tightly" % initial_rect.size.x)
	check(initial_rect.size.y > 60.0 and initial_rect.size.y < 160.0,
		"Initial Player HUD height (%.1f) must be compact and content-fitted" % initial_rect.size.y)

	# Activate boons and max HP modifiers + boss banner (normal active gameplay HUD).
	main.player.add_run_boon("attack_damage", 10)
	main.player.add_run_boon("attack_interval", 0.75)
	main.player.set_max_hp_effects({
		"stress_armor": {
			"type": "stat",
			"stat": "max_hp",
			"operation": "add",
			"value": 30,
			"hp_behavior": "increase_max_and_current",
		}
	})
	main.room_reward_manager.add_coins(250)
	main.hud.show_boss_health_bar()

	for viewport_size in [Vector2i(1152, 648), Vector2i(1280, 720)]:
		tree.root.size = viewport_size
		await tree.process_frame
		await tree.process_frame

		var player_hud_rect: Rect2 = main.hud.get_player_hud_rect()
		var minimap_rect: Rect2 = main.minimap.get_global_rect()
		var boss_banner_rect: Rect2 = boss_banner.get_global_rect()
		var settings_button_rect: Rect2 = settings_button.get_global_rect()
		var content_min_height: float = hud_margin.get_combined_minimum_size().y

		check(player_hud_rect.size.x > 0.0 and player_hud_rect.size.x <= HUD.PLAYER_HUD_MAX_WIDTH,
			"Player HUD width (%.1f) must stay bounded at %s" % [player_hud_rect.size.x, str(viewport_size)])
		check(player_hud_rect.size.y > 60.0 and player_hud_rect.size.y < 220.0,
			"Player HUD height (%.1f) must stay under 220px at %s" % [player_hud_rect.size.y, str(viewport_size)])
		check(player_hud_rect.size.y <= content_min_height + 1.0,
			"Player HUD height (%.1f) must match content minimum height (%.1f) at %s" % [player_hud_rect.size.y, content_min_height, str(viewport_size)])
		check(minimap_rect.size.x > 0.0 and minimap_rect.size.y > 0.0,
			"Minimap rect must be non-empty at %s" % str(viewport_size))
		check_eq(minimap_rect.position.y, HUD.PLAYER_HUD_MARGIN_TOP,
			"Minimap top edge (%.1f) must align with top-left Player HUD margin (%.1f) at %s" % [minimap_rect.position.y, HUD.PLAYER_HUD_MARGIN_TOP, str(viewport_size)])
		check(not player_hud_rect.intersects(minimap_rect),
			"Player HUD %s must not intersect Minimap %s at %s" % [str(player_hud_rect), str(minimap_rect), str(viewport_size)])
		check(player_hud_rect.end.x < minimap_rect.position.x,
			"Player HUD right edge (%.1f) must stay left of Minimap (%.1f) at %s" % [player_hud_rect.end.x, minimap_rect.position.x, str(viewport_size)])
		check(not player_hud_rect.intersects(boss_banner_rect),
			"Player HUD %s must not intersect BossHealthBanner %s at %s" % [str(player_hud_rect), str(boss_banner_rect), str(viewport_size)])
		check(not settings_button_rect.intersects(minimap_rect),
			"SettingsButton %s must not intersect Minimap %s at %s" % [str(settings_button_rect), str(minimap_rect), str(viewport_size)])
		check(settings_button_rect.position.y > minimap_rect.end.y and settings_button_rect.position.y - minimap_rect.end.y <= 12.0,
			"SettingsButton (top=%.1f) must sit neatly below Minimap (bottom=%.1f) at %s" % [settings_button_rect.position.y, minimap_rect.end.y, str(viewport_size)])
		check(not settings_button_rect.intersects(boss_banner_rect),
			"SettingsButton %s must not intersect BossHealthBanner %s at %s" % [str(settings_button_rect), str(boss_banner_rect), str(viewport_size)])

	# Clearing boons must shrink the panel tightly back down.
	main.player.reset_hp()
	await tree.process_frame
	await tree.process_frame
	var compact_rect: Rect2 = main.hud.get_player_hud_rect()
	check(compact_rect.size.x > 160.0 and compact_rect.size.x < 260.0,
		"Player HUD width (%.1f) must shrink back tightly after clearing boons" % compact_rect.size.x)
	check(compact_rect.size.y > 60.0 and compact_rect.size.y < 160.0,
		"Player HUD height (%.1f) must shrink back tightly after clearing boons" % compact_rect.size.y)
	check(compact_rect.size.y <= hud_margin.get_combined_minimum_size().y + 1.0,
		"Compact Player HUD height (%.1f) must match content height (%.1f)" % [compact_rect.size.y, hud_margin.get_combined_minimum_size().y])

	tree.root.size = original_size
	await _cleanup_main(main, records_dir)


func test_player_hud_controls_ignore_mouse_clicks() -> void:
	var hud: HUD = HUDScene.instantiate() as HUD
	var paths := [
		"MarginContainer",
		"MarginContainer/Background",
		"MarginContainer/VBoxContainer",
		"MarginContainer/VBoxContainer/HPRow",
		"MarginContainer/VBoxContainer/HPRow/HeartIcon",
		"MarginContainer/VBoxContainer/HPRow/HPLabel",
		"MarginContainer/VBoxContainer/HPRow/HPBar",
		"MarginContainer/VBoxContainer/CoinsSpeedRow",
		"MarginContainer/VBoxContainer/CoinsSpeedRow/CoinGroup/CoinIcon",
		"MarginContainer/VBoxContainer/CoinsSpeedRow/CoinGroup/CoinsLabel",
		"MarginContainer/VBoxContainer/CoinsSpeedRow/SpeedGroup/SpeedIcon",
		"MarginContainer/VBoxContainer/CoinsSpeedRow/SpeedGroup/SpeedLabel",
		"MarginContainer/VBoxContainer/BagGearRow",
		"MarginContainer/VBoxContainer/BagGearRow/BagGroup/BagIcon",
		"MarginContainer/VBoxContainer/BagGearRow/BagGroup/BagLabel",
		"MarginContainer/VBoxContainer/BagGearRow/GearGroup/ArmorIcon",
		"MarginContainer/VBoxContainer/BagGearRow/GearGroup/HelmIcon",
		"MarginContainer/VBoxContainer/BagGearRow/GearGroup/GearLabel",
		"MarginContainer/VBoxContainer/FloorSeedRow",
		"MarginContainer/VBoxContainer/FloorSeedRow/FloorGroup/FloorIcon",
		"MarginContainer/VBoxContainer/FloorSeedRow/FloorGroup/FloorLabel",
		"MarginContainer/VBoxContainer/FloorSeedRow/SeedLabel",
		"MarginContainer/VBoxContainer/BuffsRow",
		"MarginContainer/VBoxContainer/BuffsRow/BuffIcon",
		"MarginContainer/VBoxContainer/BuffsRow/BuffsLabel",
		"MarginContainer/VBoxContainer/AttackLabel",
		"MarginContainer/VBoxContainer/PromptLabel",
		"MarginContainer/VBoxContainer/LootLabel",
		"IconTooltip",
		"IconTooltip/TooltipLabel",
	]
	for path in paths:
		var ctrl := hud.get_node_or_null(path) as Control
		check(ctrl != null, "HUD node %s should exist" % path)
		if ctrl != null:
			check_eq(ctrl.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s must ignore mouse clicks" % path)
	hud.free()


func test_pointing_at_hud_icon_displays_description_tooltip() -> void:
	var records_dir := "user://test_player_hud_tooltip/%d" % Time.get_ticks_usec()
	var main := await _spawn_main(records_dir)
	main.player.add_run_boon("attack_damage", 5)
	await (Engine.get_main_loop() as SceneTree).process_frame

	check_eq(main.hud.get_icon_tooltip_state()["visible"], false, "IconTooltip starts hidden")

	for node_path in HUD.ICON_TOOLTIPS:
		var icon_rect := main.hud.get_node_or_null(node_path) as Control
		check(icon_rect != null and icon_rect.is_visible_in_tree(), "%s should be visible for tooltip check" % node_path)
		if icon_rect != null and icon_rect.is_visible_in_tree():
			var center := icon_rect.get_global_rect().get_center()
			main.hud.update_icon_tooltip(center)
			var state: Dictionary = main.hud.get_icon_tooltip_state()
			check(state["visible"], "Pointing at %s shows IconTooltip" % node_path)
			check_eq(state["text"], HUD.ICON_TOOLTIPS[node_path], "IconTooltip shows description for %s" % node_path)

	main.hud.update_icon_tooltip(Vector2(700.0, 500.0))
	check_eq(main.hud.get_icon_tooltip_state()["visible"], false, "Moving pointer away hides IconTooltip")

	await _cleanup_main(main, records_dir)
