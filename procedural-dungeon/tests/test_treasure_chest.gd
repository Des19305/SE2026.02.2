extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const TreasureChestScript := preload("res://scripts/rooms/treasure_chest.gd")
const TreasureLootScript := preload("res://scripts/inventory/treasure_loot.gd")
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


func _find_far_walkable_cell(grid: DungeonGrid, target: Vector2i) -> Vector2i:
	for y in grid.height:
		for x in grid.width:
			var candidate := Vector2i(x, y)
			if not grid.is_walkable(candidate):
				continue
			if maxi(absi(candidate.x - target.x), absi(candidate.y - target.y)) >= 3:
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
	check_eq(
		chest.get_sprite_frame_name(),
		"chest_full_open_anim_f0.png",
		"Initial 0x72 frame should be closed chest"
	)
	check_eq(
		chest.get_sheet_cell(),
		Vector2i(0, 17),
		"Initial 32rogues sheet cell should be closed chest"
	)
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


func test_chest_rejects_far_player_and_opens_when_adjacent_via_key_f() -> void:
	var records_dir := "user://test_treasure_chest/%d" % Time.get_ticks_usec()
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
	var hud_box: Node = main.hud.get_node("MarginContainer/VBoxContainer")
	var visible_lines := 0
	for child in hud_box.get_children():
		if child is Control and (child as Control).visible:
			visible_lines += 1
	check_eq(visible_lines, 3, "Default HUD should show only 3 compact lines")

	_push_key(main, KEY_F)
	await _process_frame()
	check(not chest.is_opened(), "Pressing F far from chest should not open it")

	var adj_cell := _find_adjacent_walkable_cell(main.dungeon_grid, chest.cell)
	check(adj_cell != Vector2i(-1, -1), "Should find adjacent walkable cell")
	main.player.cell = adj_cell
	main.player.moved.emit(adj_cell)
	check(chest.can_interact(main.player.cell), "Adjacent player (Chebyshev <= 1) can interact")
	check_eq(
		main.hud.get_interaction_prompt(),
		"[F] Open Chest",
		"HUD prompt should show [F] Open Chest when adjacent to closed chest"
	)
	var prompt_label: Label = main.hud.get_node("MarginContainer/VBoxContainer/PromptLabel")
	check(prompt_label.visible, "PromptLabel should be visible when adjacent to closed chest")

	_push_key(main, KEY_F)
	await _process_frame()

	check(chest.is_opened(), "Pressing F adjacent to chest should open it")
	check_eq(chest.get_sprite_state(), "open", "Opened chest sprite state should be open")
	check_eq(
		chest.get_sprite_frame_name(),
		"chest_full_open_anim_f2.png",
		"Opened 0x72 frame should be open chest"
	)
	check_eq(
		chest.get_sheet_cell(),
		Vector2i(1, 17),
		"Opened 32rogues sheet cell should be open chest"
	)
	check_eq(main.hud.get_interaction_prompt(), "", "HUD prompt should clear after opening")
	check(
		main.hud.get_loot_status().begins_with("Looted:"),
		"HUD should show looted item feedback"
	)

	var potion_count: int = main.inventory_manager.get_item_count("healing_potion")
	check(potion_count >= 1, "Inventory should receive healing_potion")

	var found_equip_id := ""
	for equip_id in TreasureLootScript.EQUIPMENT_LOOT_IDS:
		if main.inventory_manager.get_item_count(equip_id) >= 1:
			found_equip_id = equip_id
			break
	check(not found_equip_id.is_empty(), "Inventory should receive +Max HP equipment")

	if not found_equip_id.is_empty():
		var def_res: Dictionary = main.item_database.get_item_definition(found_equip_id)
		var slot_type: String = def_res["definition"].allowed_slot_types[0]
		var target_slot := "accessory_1" if slot_type == "accessory" else slot_type
		var equip_res: Dictionary = main.equipment_manager.equip_item(found_equip_id, target_slot)
		check(equip_res.get("ok", false), "Looted +Max HP equipment should equip cleanly")
		check(
			main.player.get_max_hp() > 100,
			"Equipping looted +Max HP gear should increase player max HP"
		)

	main.player.take_damage(20)
	var hp_before_potion: int = main.player.get_current_hp()
	var use_res: Dictionary = main.inventory_manager.use_item("healing_potion", main.player)
	check(use_res.get("ok", false), "Looted healing_potion should be usable")
	check(
		main.player.get_current_hp() > hp_before_potion,
		"Using healing_potion should restore player HP"
	)

	var count_before_dup: int = main.inventory_manager.get_item_count("healing_potion")
	_push_key(main, KEY_F)
	await _process_frame()
	var dup_res: Dictionary = chest.try_open(main.player.cell, main.inventory_manager)
	check(not dup_res.get("ok", false), "Opening an already opened chest should fail")
	check_eq(dup_res.get("error", ""), "already_opened", "Should report already_opened")
	check_eq(
		main.inventory_manager.get_item_count("healing_potion"),
		count_before_dup,
		"Duplicate open attempt should not grant extra items"
	)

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
			chests_a[0].get_planned_loot(),
			chests_b[0].get_planned_loot(),
			"Same seed should roll identical chest loot"
		)

	if chests_a.size() >= 1:
		var adj := _find_adjacent_walkable_cell(main_a.dungeon_grid, chests_a[0].cell)
		main_a.player.cell = adj
		var open_res: Dictionary = main_a.try_interact_with_chest()
		check(open_res.get("ok", false), "Should open chest before replay")
		check(chests_a[0].is_opened(), "Chest should be opened before replay")
		check(not main_a.inventory_manager.get_items().is_empty(), "Inventory should have loot before replay")

		var end_res: Dictionary = main_a.run_manager.end_run(true, "victory")
		check(end_res.get("ok", false), "Ending run before replay should succeed")
		var replay_res: Dictionary = main_a.replay_last_run()
		check(replay_res.get("ok", false), "Replay should succeed")
		await _process_frame()

		var chests_after: Array[TreasureChest] = main_a.get_treasure_chests()
		check(chests_after.size() >= 1, "Replay should respawn chest")
		if chests_after.size() >= 1:
			check(not chests_after[0].is_opened(), "Chest should be closed again after replay")
			check_eq(chests_after[0].get_sprite_state(), "closed", "Sprite state should reset to closed")
		check(main_a.inventory_manager.get_items().is_empty(), "Inventory should reset on replay")
		check_eq(main_a.hud.get_loot_status(), "", "HUD loot status should clear on replay")

	await _cleanup_main(main_a)
	await _cleanup_main(main_b)
