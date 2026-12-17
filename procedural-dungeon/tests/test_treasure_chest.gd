extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const TreasureChestScript := preload("res://scripts/rooms/treasure_chest.gd")
const TreasureLootScript := preload("res://scripts/inventory/treasure_loot.gd")
const TreasureChoiceScript := preload("res://scripts/loot/treasure_choice.gd")
const RoomTypesScript := preload("res://scripts/rooms/room_types.gd")


func _spawn_main(run_seed: int, records_dir: String) -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var main := MainScene.instantiate() as Main
	main.records_dir = records_dir
	tree.root.add_child(main)
	await tree.process_frame
	if run_seed != 42:
		main.start_run(run_seed, main.DEFAULT_RUN_CONFIG)
		await tree.process_frame
	return main


func _cleanup_main(main: Main) -> void:
	if is_instance_valid(main):
		if main.is_inside_tree():
			main.get_tree().paused = false
		main.queue_free()
		var tree := Engine.get_main_loop() as SceneTree
		await tree.process_frame


func _process_frame() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame


func _find_adjacent_walkable_cell(grid: DungeonGrid, target: Vector2i) -> Vector2i:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var candidate := target + Vector2i(dx, dy)
			if grid.is_walkable(candidate):
				return candidate
	return Vector2i(-1, -1)


## Walkable cell 3-4 tiles from [param target]. Staying this close keeps the
## player inside the chest's own room, so no combat room locks and blocks
## equipping later in the test (larger floors put combat rooms first in scan order).
func _find_far_walkable_cell(grid: DungeonGrid, target: Vector2i) -> Vector2i:
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var candidate := target + Vector2i(dx, dy)
			if not grid.is_walkable(candidate):
				continue
			if maxi(absi(dx), absi(dy)) >= 3:
				return candidate
	return Vector2i(-1, -1)


func _push_key(main: Main, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.echo = false
	event.keycode = keycode
	main.get_viewport().push_input(event)


func test_treasure_room_spawns_closed_chest_aligned_with_room_center() -> void:
	var records_dir := "user://test_treasure_chest/%d" % Time.get_ticks_usec()
	var main := await _spawn_main(42, records_dir)

	var chests: Array[TreasureChest] = main.get_treasure_chests()
	check(chests.size() >= 1, "Default run should spawn at least one Treasure Room chest")
	if chests.is_empty():
		await _cleanup_main(main)
		return

	var chest: TreasureChest = chests[0]
	check(not chest.is_opened(), "Chest should start closed")
	check_eq(chest.get_sprite_state(), "closed", "Initial sprite state should be closed")
	check_eq(chest.get_atlas_region(), Atlas.CHEST_CLOSED, "Initial atlas region should be CHEST_CLOSED")
	check(not chest.is_empty(), "Chest should start with rolled loot")
	check(
		main.dungeon_renderer.managed_chest_cells.has(chest.cell),
		"DungeonRenderer should know chest cell is managed by TreasureChest"
	)
	var rect: Rect2i = main.room_controller.get_room_rect(chest.room_index)
	check_eq(
		main.room_types[chest.room_index],
		RoomTypesScript.Type.TREASURE,
		"Chest room_index should be a TREASURE room"
	)
	check_eq(
		chest.cell,
		TreasureChestScript.get_chest_cell_for_room(rect, main.dungeon_grid),
		"Chest cell should match deterministic Treasure Room placement"
	)

	await _cleanup_main(main)


func test_consumable_stacking_max_3_and_equipment_never_stacks() -> void:
	var records_dir := "user://test_treasure_chest_stack/%d" % Time.get_ticks_usec()
	var main := await _spawn_main(42, records_dir)

	var add_4: Dictionary = main.inventory_manager.add_item_with_remainder("healing_potion", 4)
	check(add_4.get("ok", false), "Adding 4 healing potions should succeed")
	check_eq(add_4.get("added", 0), 4, "All 4 potions should fit")
	check_eq(add_4.get("remainder", -1), 0, "Remainder should be 0")
	check_eq(main.inventory_manager.get_used_slots(), 2, "4 potions (max stack 3) should use 2 slots")

	var items_after_potions: Array = main.inventory_manager.get_items()
	check_eq(items_after_potions.size(), 2, "get_items() should return 2 potion stacks")
	check_eq(items_after_potions[0]["amount"], 3, "First stack should be 3")
	check_eq(items_after_potions[1]["amount"], 1, "Second stack should be 1")

	check(main.inventory_manager.add_item("vital_helm", 1), "First vital_helm should fit")
	check(main.inventory_manager.add_item("vital_helm", 1), "Second vital_helm should fit")
	check_eq(main.inventory_manager.get_used_slots(), 4, "2 identical equipment items must use 2 separate slots")

	await _cleanup_main(main)


func test_dual_inventory_chest_ui_open_take_persist_and_close() -> void:
	var records_dir := "user://test_treasure_chest_ui/%d" % Time.get_ticks_usec()
	var main := await _spawn_main(42, records_dir)

	var chests: Array[TreasureChest] = main.get_treasure_chests()
	check(chests.size() >= 1, "Should have a chest")
	if chests.is_empty():
		await _cleanup_main(main)
		return
	var chest: TreasureChest = chests[0]

	var far_cell := _find_far_walkable_cell(main.dungeon_grid, chest.cell)
	check(far_cell != Vector2i(-1, -1), "Should find far walkable cell")
	main.player.cell = far_cell
	main.player.moved.emit(far_cell)
	check(not chest.can_interact(main.player.cell), "Far player cannot interact with chest")
	check_eq(main.hud.get_interaction_prompt(), "", "HUD prompt should be empty when far")
	check(
		main.hud.get_node_or_null("MarginContainer/VBoxContainer/ControlsLabel") == null,
		"HUD should not contain static ControlsLabel"
	)

	_push_key(main, KEY_F)
	await _process_frame()
	check(not chest.is_opened(), "Pressing F far from chest should not open it")
	check(not main.chest_loot_ui.is_chest_open(), "ChestLootUI should stay closed when far")

	var adj_cell := _find_adjacent_walkable_cell(main.dungeon_grid, chest.cell)
	check(adj_cell != Vector2i(-1, -1), "Should find adjacent walkable cell")
	main.player.cell = adj_cell
	main.player.moved.emit(adj_cell)
	check(chest.can_interact(main.player.cell), "Adjacent player (Chebyshev <= 1) can interact")
	check_eq(main.hud.get_interaction_prompt(), "[F] Open Chest", "HUD prompt should show [F] Open Chest")

	_push_key(main, KEY_F)
	await _process_frame()

	check(chest.is_opened(), "Pressing F adjacent to chest should switch it to open")
	check_eq(chest.get_sprite_state(), "open", "Opened chest sprite state should be open")
	check_eq(chest.get_atlas_region(), Atlas.CHEST_OPEN, "Opened atlas region should be CHEST_OPEN")
	check(main.chest_loot_ui.is_chest_open(), "ChestLootUI should open on F")
	check(main.get_tree().paused, "Opening ChestLootUI should pause gameplay in background")

	var ui_state: Dictionary = main.chest_loot_ui.get_ui_state()
	check_eq(ui_state["chest_items"].size(), 3, "Chest UI should show 3 offers to choose from")
	check(ui_state["choice_mode"], "A spawned chest should be a choose-1-of-3 chest")
	check_eq(ui_state["bag_used"], 0, "Player bag should start at 0 used slots")
	check_eq(ui_state["bag_capacity"], 12, "Player bag capacity should be 12")

	var player_panel := main.chest_loot_ui.get_node(
		"CenterContainer/MainLayout/DualPanels/PlayerInventoryPanel"
	) as PanelContainer
	var chest_panel := main.chest_loot_ui.get_node(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel"
	) as PanelContainer
	check(player_panel != null and chest_panel != null, "Both separate PanelContainers should exist")
	check(player_panel != chest_panel, "Player and Chest panels must be separate nodes")
	check(
		player_panel.global_position.x < chest_panel.global_position.x,
		"Player Inventory panel should be on the left of Chest Loot panel"
	)

	var chest_box: Node = main.chest_loot_ui.get_node(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/ChestScroll/ChestItemsContainer"
	)
	check(
		main.chest_loot_ui.get_node_or_null("CenterContainer/MainLayout/HoverTooltipPanel") == null,
		"Bottom HoverTooltipPanel should be removed to prevent layout shift"
	)
	check(chest_box.get_child_count() >= 1, "ChestItemsContainer should have item buttons")
	var first_chest_btn := chest_box.get_child(0) as Button
	check(first_chest_btn != null, "Chest item row should be a Button")
	check(not first_chest_btn.tooltip_text.is_empty(), "Offer button should have a tooltip")
	var pos_before_hover: Vector2 = chest_panel.global_position
	var size_before_hover: Vector2 = chest_panel.size
	first_chest_btn.mouse_entered.emit()
	await _process_frame()
	check_eq(chest_panel.global_position, pos_before_hover, "Chest panel position must stay stationary on hover")
	check_eq(chest_panel.size, size_before_hover, "Chest panel size must stay stationary on hover")
	first_chest_btn.mouse_exited.emit()

	# Choose-1-of-3 chest: give the chest 3 known item offers so the rest of
	# the flow (bag, close/reopen, equip, potion) stays deterministic.
	chest.loot_items = [
		TreasureChoiceScript.make_entry("vital_helm"),
		TreasureChoiceScript.make_entry("potion_pack"),
		TreasureChoiceScript.make_entry("vital_armor"),
	]
	main.chest_loot_ui.open_chest(chest)

	var close_btn := main.chest_loot_ui.get_node(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/Actions/CloseButton"
	) as Button
	close_btn.pressed.emit()
	await _process_frame()
	check(not main.chest_loot_ui.is_chest_open(), "Close button should close ChestLootUI")
	check(not main.get_tree().paused, "Closing ChestLootUI should unpause gameplay")
	check_eq(chest.get_loot_items().size(), 3, "Untaken offers should stay in chest after closing")

	_push_key(main, KEY_F)
	await _process_frame()
	check(main.chest_loot_ui.is_chest_open(), "Pressing F again should reopen ChestLootUI")
	check_eq(
		main.chest_loot_ui.get_ui_state()["chest_items"].size(),
		3,
		"Reopened ChestLootUI should still show the 3 offers"
	)

	var take_first: Dictionary = main.chest_loot_ui.take_item_at(0)
	check(take_first.get("ok", false), "Choosing the first offer should succeed")
	check_eq(main.inventory_manager.get_item_count("vital_helm"), 1, "Chosen helm should be in InventoryManager")
	check(chest.is_empty(), "The other two offers should disappear after a choice")
	check_eq(main.chest_loot_ui.get_ui_state()["status"], "You took: Vital Helm", "UI should name the choice")

	var bag_box: Node = main.chest_loot_ui.get_node(
		"CenterContainer/MainLayout/DualPanels/PlayerInventoryPanel/VBoxContainer/BagScroll/BagItemsContainer"
	)
	var bag_btn := bag_box.get_child(0) as Button
	check(bag_btn != null, "Bag item row should be a Button")
	check(bag_btn.tooltip_text.contains("(testing)"), "Bag item tooltip_text should include (testing)")

	var take_second: Dictionary = main.chest_loot_ui.take_item_at(0)
	check(not take_second.get("ok", false), "A second pick from the same chest should fail")
	check_eq(main.inventory_manager.get_item_count("healing_potion"), 0, "No potions after the single pick")

	main.chest_loot_ui.close_chest()
	await _process_frame()

	var equip_res: Dictionary = main.equipment_manager.equip_item("vital_helm", "helmet")
	check(equip_res.get("ok", false), "Chosen +Max HP equipment should equip cleanly")
	check(main.player.get_max_hp() > 100, "Equipping +Max HP gear should increase player max HP")

	await _cleanup_main(main)


func test_inventory_full_and_partial_stack_transfer_atomic() -> void:
	var records_dir := "user://test_treasure_chest_full/%d" % Time.get_ticks_usec()
	var main := await _spawn_main(42, records_dir)

	var chests: Array[TreasureChest] = main.get_treasure_chests()
	check(chests.size() >= 1, "Should have a chest")
	if chests.is_empty():
		await _cleanup_main(main)
		return
	var chest: TreasureChest = chests[0]

	# Fill 11 slots with unstackable equipment + 1 slot with 2/3 potions = 12/12 slots full.
	for _i in range(11):
		check(main.inventory_manager.add_item("vital_charm", 1), "Should fill equipment slot")
	check(main.inventory_manager.add_item("healing_potion", 2), "Should fill 12th slot with 2/3 potions")
	check_eq(main.inventory_manager.get_used_slots(), 12, "Inventory should be full (12/12)")

	chest.loot_items = [
		{"item_id": "vital_armor", "amount": 1},
		{"item_id": "healing_potion", "amount": 3},
	]
	var adj_cell := _find_adjacent_walkable_cell(main.dungeon_grid, chest.cell)
	main.player.cell = adj_cell
	main.try_interact_with_chest()
	await _process_frame()
	check(main.chest_loot_ui.is_chest_open(), "ChestLootUI should open")

	# Taking equipment when 12/12 full must transfer 0 and keep it in chest.
	var equip_attempt: Dictionary = main.chest_loot_ui.take_item_at(0)
	check(not equip_attempt.get("ok", false), "Taking equipment when 12/12 full should fail")
	check_eq(equip_attempt.get("added", 0), 0, "Should transfer 0 equipment")
	check_eq(main.inventory_manager.get_item_count("vital_armor"), 0, "Bag should not receive vital_armor")
	check_eq(chest.loot_items[0]["item_id"], "vital_armor", "vital_armor should remain in chest")
	check_eq(main.chest_loot_ui.get_ui_state()["status"], "Inventory Full!", "UI should show Inventory Full!")

	# Taking 3 potions when bag has 2/3 potions at 12/12 should transfer 1 (completing 3/3) and leave 2 in chest.
	var potion_attempt: Dictionary = main.chest_loot_ui.take_item_at(1)
	check(potion_attempt.get("ok", false), "Partial stack transfer should succeed")
	check_eq(potion_attempt.get("added", 0), 1, "Should transfer 1 potion to complete stack of 3")
	check_eq(potion_attempt.get("remainder", 0), 2, "Should leave 2 potions in chest")
	check_eq(main.inventory_manager.get_item_count("healing_potion"), 3, "Bag potion stack should be 3/3")
	check_eq(chest.loot_items[1]["amount"], 2, "Chest should safely retain 2 remaining potions")
	check_eq(main.chest_loot_ui.get_ui_state()["status"], "Inventory Full!", "UI should show Inventory Full! for remainder")

	main.chest_loot_ui.close_chest()
	await _cleanup_main(main)


func test_key_e_and_key_f_do_not_conflict() -> void:
	var records_dir := "user://test_treasure_chest/%d" % Time.get_ticks_usec()
	var main := await _spawn_main(42, records_dir)

	check(InputMap.has_action("interact"), "interact input action should be registered")
	var has_f := false
	for ev in InputMap.action_get_events("interact"):
		if ev is InputEventKey and ((ev as InputEventKey).keycode == KEY_F or (ev as InputEventKey).physical_keycode == KEY_F):
			has_f = true
	check(has_f, "interact action should be bound to KEY_F")

	main.get_tree().paused = false
	_push_key(main, KEY_F)
	await _process_frame()
	check(not main.inventory_ui.is_inventory_open(), "KEY_F should not open Inventory")

	_push_key(main, KEY_E)
	await _process_frame()
	check(main.inventory_ui.is_inventory_open(), "KEY_E should still open Inventory")

	main.inventory_ui.close_inventory()
	await _process_frame()
	await _cleanup_main(main)


func test_same_seed_deterministic_loot_and_replay_resets_chest_state() -> void:
	var records_dir_1 := "user://test_treasure_chest_det_1/%d" % Time.get_ticks_usec()
	var records_dir_2 := "user://test_treasure_chest_det_2/%d" % Time.get_ticks_usec()
	var main_a := await _spawn_main(777, records_dir_1)
	var main_b := await _spawn_main(777, records_dir_2)

	var chests_a: Array[TreasureChest] = main_a.get_treasure_chests()
	var chests_b: Array[TreasureChest] = main_b.get_treasure_chests()
	check_eq(chests_a.size(), chests_b.size(), "Same seed should spawn same chest count")
	if chests_a.size() >= 1 and chests_b.size() >= 1:
		check_eq(chests_a[0].cell, chests_b[0].cell, "Same seed should place chest at same cell")
		check_eq(
			chests_a[0].get_loot_items(),
			chests_b[0].get_loot_items(),
			"Same seed should roll identical chest loot"
		)

	if chests_a.size() >= 1:
		var adj := _find_adjacent_walkable_cell(main_a.dungeon_grid, chests_a[0].cell)
		main_a.player.cell = adj
		var open_res: Dictionary = main_a.try_interact_with_chest()
		check(open_res.get("ok", false), "Should open chest before replay")
		check(chests_a[0].is_opened(), "Chest should be opened before replay")
		chests_a[0].loot_items = [TreasureChoiceScript.make_entry("potion_pack")]
		var pick: Dictionary = main_a.chest_loot_ui.take_item_at(0)
		check(pick.get("ok", false), "Choosing an offer before replay should succeed")
		check(not main_a.inventory_manager.get_items().is_empty(), "Inventory should have loot before replay")

		var end_res: Dictionary = main_a.run_manager.end_run(true, "victory")
		check(end_res.get("ok", false), "Ending run before replay should succeed")
		var replay_res: Dictionary = main_a.replay_last_run()
		check(replay_res.get("ok", false), "Replay should succeed")
		await _process_frame()

		check(not main_a.chest_loot_ui.is_chest_open(), "ChestLootUI should close on replay")
		var chests_after: Array[TreasureChest] = main_a.get_treasure_chests()
		check(chests_after.size() >= 1, "Replay should respawn chest")
		if chests_after.size() >= 1:
			check(not chests_after[0].is_opened(), "Chest should be closed again after replay")
			check_eq(chests_after[0].get_sprite_state(), "closed", "Sprite state should reset to closed")
			check(not chests_after[0].is_empty(), "Chest loot should be restored on replay")
		check(main_a.inventory_manager.get_items().is_empty(), "Inventory should reset on replay")

	await _cleanup_main(main_a)
	await _cleanup_main(main_b)


func test_take_all_partial_transfer_and_hud_status() -> void:
	var records_dir := "user://test_treasure_chest_take_all_partial/%d" % Time.get_ticks_usec()
	var main := await _spawn_main(42, records_dir)

	var chests: Array[TreasureChest] = main.get_treasure_chests()
	check(chests.size() >= 1, "Should have a chest")
	if chests.is_empty():
		await _cleanup_main(main)
		return
	var chest: TreasureChest = chests[0]

	# 10 slots equipment + 1 slot with 2/3 potions = 11/12 used (1 free slot, 1 potion headroom).
	for _i in range(10):
		check(main.inventory_manager.add_item("vital_charm", 1), "Should fill equipment slot")
	check(main.inventory_manager.add_item("healing_potion", 2), "Should fill 11th slot with 2/3 potions")
	check_eq(main.inventory_manager.get_used_slots(), 11, "Inventory should be at 11/12")

	chest.loot_items = [
		{"item_id": "vital_armor", "amount": 1},
		{"item_id": "healing_potion", "amount": 3},
		{"item_id": "vital_helm", "amount": 1},
	]
	var adj_cell := _find_adjacent_walkable_cell(main.dungeon_grid, chest.cell)
	main.player.cell = adj_cell
	main.try_interact_with_chest()
	await _process_frame()
	check(main.chest_loot_ui.is_chest_open(), "ChestLootUI should open")

	var take_all_res: Dictionary = main.chest_loot_ui.take_all()
	check(take_all_res.get("ok", false), "Partial take_all should succeed for fitting items")
	check(take_all_res.get("inventory_full", false), "Partial take_all should flag inventory_full")
	check_eq(main.inventory_manager.get_item_count("vital_armor"), 1, "vital_armor should take the 12th slot")
	check_eq(main.inventory_manager.get_item_count("healing_potion"), 3, "healing_potion should top up to 3/3")
	check_eq(main.inventory_manager.get_item_count("vital_helm"), 0, "vital_helm should not fit")

	check_eq(chest.loot_items.size(), 2, "Chest should retain 2 uncollected entries")
	check_eq(chest.loot_items[0]["item_id"], "healing_potion", "Remaining first entry should be healing_potion")
	check_eq(chest.loot_items[0]["amount"], 2, "Chest should retain 2 remaining potions")
	check_eq(chest.loot_items[1]["item_id"], "vital_helm", "Chest should retain vital_helm")

	check(
		str(main.chest_loot_ui.get_ui_state()["status"]).contains("Inventory Full!"),
		"ChestLootUI should show Inventory Full! status on partial transfer"
	)
	var hud_loot: String = main.hud.get_loot_status()
	check(hud_loot.contains("+1 Vital Armor"), "HUD loot status should list +1 Vital Armor")
	check(hud_loot.contains("+1 Healing Potion"), "HUD loot status should list +1 Healing Potion")
	check(not hud_loot.contains("Vital Helm"), "HUD loot status must not list uncollected Vital Helm")
	check_eq(main.get_items_collected(), 2, "Partial chest transfer counts only collected items")

	main.chest_loot_ui.close_chest()
	await _cleanup_main(main)


func test_take_all_when_inventory_completely_full_transfers_zero_and_skips_hud() -> void:
	var records_dir := "user://test_treasure_chest_take_all_full/%d" % Time.get_ticks_usec()
	var main := await _spawn_main(42, records_dir)

	var chests: Array[TreasureChest] = main.get_treasure_chests()
	check(chests.size() >= 1, "Should have a chest")
	if chests.is_empty():
		await _cleanup_main(main)
		return
	var chest: TreasureChest = chests[0]

	for _i in range(12):
		check(main.inventory_manager.add_item("vital_charm", 1), "Should fill all 12 slots")
	check_eq(main.inventory_manager.get_used_slots(), 12, "Inventory should be 12/12 full")
	main.hud.show_loot_status("")

	chest.loot_items = [
		{"item_id": "vital_armor", "amount": 1},
		{"item_id": "healing_potion", "amount": 2},
	]
	var adj_cell := _find_adjacent_walkable_cell(main.dungeon_grid, chest.cell)
	main.player.cell = adj_cell
	main.try_interact_with_chest()
	await _process_frame()

	var take_all_res: Dictionary = main.chest_loot_ui.take_all()
	check(not take_all_res.get("ok", false), "take_all when 12/12 full should return ok=false")
	check(take_all_res.get("taken", []).is_empty(), "Zero items should be transferred")
	check_eq(chest.loot_items.size(), 2, "All chest items should remain intact")
	check_eq(main.chest_loot_ui.get_ui_state()["status"], "Inventory Full!", "UI should show Inventory Full!")
	var status_lbl := main.chest_loot_ui.get_node(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/StatusLabel"
	) as Label
	check(status_lbl.visible, "StatusLabel should be visible when take_all fails with 0 transferred")
	check_eq(status_lbl.text, "Inventory Full!", "StatusLabel text should show Inventory Full!")
	check_eq(main.hud.get_loot_status(), "", "HUD loot status must not trigger when 0 items taken")
	check_eq(main.get_items_collected(), 0, "Rejected chest transfer does not increase items collected")

	main.chest_loot_ui.close_chest()
	await _cleanup_main(main)


func test_fallback_chest_cell_alignment_between_main_and_renderer() -> void:
	var records_dir := "user://test_treasure_chest_fallback/%d" % Time.get_ticks_usec()
	var main := await _spawn_main(42, records_dir)

	var chests: Array[TreasureChest] = main.get_treasure_chests()
	check(chests.size() >= 1, "Should have a chest")
	if chests.is_empty():
		await _cleanup_main(main)
		return
	var chest: TreasureChest = chests[0]
	var room_idx: int = chest.room_index
	var rect: Rect2i = main.room_controller.get_room_rect(room_idx)
	var center: Vector2i = rect.position + rect.size / 2
	var preferred: Vector2i = center + Vector2i(0, -2)

	# Block the preferred cell (center + (0, -2)) in the grid so placement falls back to center.
	main.dungeon_grid.set_cell_locked(preferred, true)
	var resolved_chest: Vector2i = TreasureChestScript.get_chest_cell_for_room(rect, main.dungeon_grid)
	var resolved_renderer: Vector2i = main.dungeon_renderer.get_treasure_chest_cell_for_room(room_idx)
	check_eq(resolved_chest, center, "TreasureChest should fall back to center when preferred is blocked")
	check_eq(resolved_renderer, center, "DungeonRenderer should resolve the exact same fallback cell")

	main._spawn_treasure_chests(42, {"rooms": main.room_controller.rooms}, main.dungeon_grid)
	var respawned: Array[TreasureChest] = main.get_treasure_chests()
	check_eq(respawned[0].cell, center, "Respawned chest should sit at fallback center cell")
	check(
		main.dungeon_renderer.managed_chest_cells.has(center),
		"DungeonRenderer should suppress static prop at fallback center cell"
	)
	check(
		not main.dungeon_renderer.managed_chest_cells.has(preferred),
		"Blocked preferred cell should not be marked as a managed chest cell"
	)

	await _cleanup_main(main)


func test_chest_loot_ui_and_inventory_ui_mutual_exclusion_and_pause_safety() -> void:
	var records_dir := "user://test_treasure_chest_mutex/%d" % Time.get_ticks_usec()
	var main := await _spawn_main(42, records_dir)

	var chests: Array[TreasureChest] = main.get_treasure_chests()
	check(chests.size() >= 1, "Should have a chest")
	if chests.is_empty():
		await _cleanup_main(main)
		return
	var chest: TreasureChest = chests[0]
	var adj_cell := _find_adjacent_walkable_cell(main.dungeon_grid, chest.cell)
	main.player.cell = adj_cell

	main.get_tree().paused = false
	_push_key(main, KEY_F)
	await _process_frame()
	check(main.chest_loot_ui.is_chest_open(), "ChestLootUI should open on F")
	check(main.get_tree().paused, "ChestLootUI should pause the tree")

	# Pressing E or calling open_inventory() while ChestLootUI is open must not open InventoryUI.
	_push_key(main, KEY_E)
	await _process_frame()
	check(not main.inventory_ui.is_inventory_open(), "KEY_E must not open InventoryUI while ChestLootUI is open")
	check(not main.inventory_ui.visible, "InventoryUI must stay hidden while ChestLootUI is open")
	check(not main.inventory_ui.open_inventory(), "open_inventory() must return false while ChestLootUI is open")
	check(main.chest_loot_ui.is_chest_open(), "ChestLootUI should remain open")
	check(main.get_tree().paused, "Tree should remain paused while ChestLootUI is open")

	main.chest_loot_ui.close_chest()
	await _process_frame()
	check(not main.chest_loot_ui.is_chest_open(), "ChestLootUI should close")
	check(not main.get_tree().paused, "Closing ChestLootUI should restore paused=false")

	# Now open InventoryUI via E and verify F / try_interact_with_chest() cannot open ChestLootUI.
	_push_key(main, KEY_E)
	await _process_frame()
	check(main.inventory_ui.is_inventory_open(), "InventoryUI should open on E after ChestLootUI closes")
	check(main.get_tree().paused, "InventoryUI should pause the tree")

	_push_key(main, KEY_F)
	await _process_frame()
	var interact_while_inv: Dictionary = main.try_interact_with_chest()
	check(not interact_while_inv.get("ok", false), "try_interact_with_chest() must be rejected while InventoryUI is open")
	check(not main.chest_loot_ui.is_chest_open(), "ChestLootUI must not open while InventoryUI is open")
	check(main.inventory_ui.is_inventory_open(), "InventoryUI should remain open")

	main.inventory_ui.close_inventory()
	await _process_frame()
	check(not main.get_tree().paused, "Closing InventoryUI should restore paused=false")

	await _cleanup_main(main)


func test_strict_walkable_chest_cell_resolution_and_unwalkable_room_skips_spawn() -> void:
	var records_dir := "user://test_treasure_chest_strict_walkable/%d" % Time.get_ticks_usec()
	var main := await _spawn_main(42, records_dir)

	var chests: Array[TreasureChest] = main.get_treasure_chests()
	check(chests.size() >= 1, "Should have a chest")
	if chests.is_empty():
		await _cleanup_main(main)
		return
	var chest: TreasureChest = chests[0]
	var room_idx: int = chest.room_index
	var rect: Rect2i = main.room_controller.get_room_rect(room_idx)
	var center: Vector2i = rect.position + rect.size / 2
	var preferred: Vector2i = center + Vector2i(0, -2)

	# Block both preferred and center: must pick another valid walkable cell inside rect.
	main.dungeon_grid.set_cell_locked(preferred, true)
	main.dungeon_grid.set_cell_locked(center, true)
	var third_choice: Vector2i = TreasureChestScript.get_chest_cell_for_room(rect, main.dungeon_grid)
	check(third_choice != Vector2i(-1, -1), "Should find another walkable cell when preferred and center are blocked")
	check(third_choice != preferred and third_choice != center, "Should not return blocked preferred or center")
	check(rect.has_point(third_choice), "Fallback cell must be inside room rect")
	check(main.dungeon_grid.is_walkable(third_choice), "Fallback cell must be walkable")
	check_eq(
		main.dungeon_renderer.get_treasure_chest_cell_for_room(room_idx),
		third_choice,
		"Renderer must resolve the exact same third-choice cell"
	)

	# Block every cell in the room: must return Vector2i(-1, -1) and skip spawning.
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			main.dungeon_grid.set_cell_locked(Vector2i(x, y), true)
	var none_cell: Vector2i = TreasureChestScript.get_chest_cell_for_room(rect, main.dungeon_grid)
	check_eq(none_cell, Vector2i(-1, -1), "Unwalkable room must return Vector2i(-1, -1)")

	main._spawn_treasure_chests(42, {"rooms": main.room_controller.rooms}, main.dungeon_grid)
	check(main.get_treasure_chests().is_empty(), "No chest should spawn when room has no walkable cell")
	check(main.dungeon_renderer.managed_chest_cells.is_empty(), "No managed chest cell should be recorded")

	await _cleanup_main(main)
