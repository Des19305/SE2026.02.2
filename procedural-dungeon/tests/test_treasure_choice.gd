extends "res://tests/test_case.gd"
## Treasure Room "choose 1 of 3" offers (task B7).

const MainScene := preload("res://main.tscn")
const TreasureChoiceScript := preload("res://scripts/loot/treasure_choice.gd")
const TreasureLootScript := preload("res://scripts/inventory/treasure_loot.gd")


func _spawn_main(run_seed: int) -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var main := MainScene.instantiate() as Main
	main.records_dir = "user://test_treasure_choice/%d" % Time.get_ticks_usec()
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
		await (Engine.get_main_loop() as SceneTree).process_frame


func _open_first_chest(main: Main, offer_ids: Array) -> TreasureChest:
	var chests: Array[TreasureChest] = main.get_treasure_chests()
	if chests.is_empty():
		return null
	var chest: TreasureChest = chests[0]
	if not offer_ids.is_empty():
		var entries: Array[Dictionary] = []
		for offer_id in offer_ids:
			entries.append(TreasureChoiceScript.make_entry(offer_id))
		chest.loot_items = entries
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c: Vector2i = chest.cell + Vector2i(dx, dy)
			if (dx != 0 or dy != 0) and main.dungeon_grid.is_walkable(c):
				main.player.cell = c
				main.try_interact_with_chest()
				return chest
	return chest


func test_pool_has_eight_legacy_and_five_combat_offers() -> void:
	var ids: Array[String] = TreasureChoiceScript.OFFER_IDS
	check_eq(ids.slice(0, TreasureChoiceScript.LEGACY_OFFER_COUNT), [
		"vital_charm", "vital_helm", "vital_armor", "potion_pack", "sharp_arrows",
		"swift_hands", "coin_pouch", "second_wind",
	], "Legacy pool keeps its original offers in order")
	check_eq(ids.slice(TreasureChoiceScript.LEGACY_OFFER_COUNT), [
		"piercing_arrows", "triple_shot", "ricochet_arrows", "poison_arrows", "victors_respite",
	], "Current pool adds all five combat offers")
	check_eq(ids.size(), TreasureChoiceScript.OFFERS.size(), "OFFER_IDS and OFFERS should match")
	var db := ItemDatabase.new()
	TreasureLootScript.register_default_items(db)
	for offer_id in ids:
		var offer: Dictionary = TreasureChoiceScript.get_offer(offer_id)
		check(not str(offer.get("name", "")).is_empty(), "%s needs a name" % offer_id)
		check(not str(offer.get("description", "")).is_empty(), "%s needs a description" % offer_id)
		if offer["kind"] == "item":
			check(db.get_item_definition(str(offer["item_id"]))["ok"], "%s item must exist" % offer_id)


func test_roll_gives_three_distinct_offers_and_is_seeded() -> void:
	var seen := {}
	for s in range(200):
		var a := TreasureLootScript.chest_rng(s, 3, Vector2i(5, 7))
		var b := TreasureLootScript.chest_rng(s, 3, Vector2i(5, 7))
		var offers_a: Array[Dictionary] = TreasureChoiceScript.roll_offers(a)
		var offers_b: Array[Dictionary] = TreasureChoiceScript.roll_offers(b)
		check_eq(offers_a, offers_b, "Same seed must roll the same offers")
		check_eq(offers_a.size(), 3, "A chest offers exactly 3 choices")
		var ids := {}
		for entry in offers_a:
			ids[entry["offer_id"]] = true
			seen[entry["offer_id"]] = true
		check_eq(ids.size(), 3, "The 3 offers must be different")
	check_eq(seen.size(), TreasureChoiceScript.OFFER_IDS.size(), "Every offer should appear across seeds")


func test_spawned_chest_holds_three_offers() -> void:
	var main := await _spawn_main(42)
	var chests: Array[TreasureChest] = main.get_treasure_chests()
	check(not chests.is_empty(), "Seed 42 should have a Treasure Room chest")
	if not chests.is_empty():
		check(chests[0].is_choice_chest(), "Spawned chest should be a choice chest")
		check_eq(chests[0].get_loot_items().size(), 3, "Spawned chest should offer 3 choices")
	await _cleanup_main(main)


func test_boon_damage_and_attack_speed_last_until_new_run() -> void:
	var main := await _spawn_main(42)
	var base_damage: int = main.player.get_attack_damage()
	var base_interval: float = main.player.get_attack_interval()

	var chest := _open_first_chest(main, ["sharp_arrows", "swift_hands", "coin_pouch"])
	check(main.chest_loot_ui.is_chest_open(), "Chest UI should open")
	var state: Dictionary = main.chest_loot_ui.get_ui_state()
	check(state["choice_mode"], "UI should be in choose-1-of-3 mode")
	var title := main.chest_loot_ui.get_node(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/ChestTitleLabel") as Label
	check_eq(title.text, "Choose 1 of 3", "Title should say Choose 1 of 3")
	var take_all_btn := main.chest_loot_ui.get_node(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/Actions/TakeAllButton") as Button
	check(not take_all_btn.visible, "Take All is hidden on a choice chest")
	check(not main.chest_loot_ui.take_all().get("ok", true), "Take All must not take all 3 offers")

	var res: Dictionary = main.chest_loot_ui.choose_offer_at(0)
	check(res.get("ok", false), "Choosing Sharpened Arrows should succeed")
	check_eq(main.player.get_attack_damage(), base_damage + 5, "Damage +5 after the boon")
	check_eq(main.player.get_attack_interval(), base_interval, "Attack speed unchanged (not picked)")
	check_eq(main.room_reward_manager.coins, 0, "Coins unchanged (not picked)")
	check(chest.is_empty(), "Other offers vanish")
	check_eq(chest.get_chosen_offer_id(), "sharp_arrows", "Chest remembers the choice")
	check(main.hud.get_loot_status().contains("Sharpened Arrows"), "HUD names the boon")
	main.chest_loot_ui.close_chest()

	check(main.player.add_run_boon("attack_interval", 0.75)["ok"], "Attack interval boon applies")
	check(is_equal_approx(main.player.get_attack_interval(), base_interval * 0.75), "Attacks 25% faster")

	main.run_manager.end_run(false, "defeat")
	check(main.start_run(42, main.DEFAULT_RUN_CONFIG).get("ok", false), "New run should start")
	await (Engine.get_main_loop() as SceneTree).process_frame
	check_eq(main.player.get_attack_damage(), base_damage, "New run clears the damage boon")
	check_eq(main.player.get_attack_interval(), base_interval, "New run clears the speed boon")
	await _cleanup_main(main)


func test_coin_pouch_and_second_wind() -> void:
	var main := await _spawn_main(42)
	var chest := _open_first_chest(main, ["second_wind", "coin_pouch", "vital_charm"])

	var full: Dictionary = main.chest_loot_ui.choose_offer_at(0)
	check(not full.get("ok", true), "Second Wind is refused at full HP")
	check_eq(full.get("error", ""), "hp_full", "Refusal reason is hp_full")
	check_eq(chest.get_loot_items().size(), 3, "A refused pick keeps all offers")
	check_eq(main.chest_loot_ui.get_ui_state()["status"], "HP is already full.", "UI explains the refusal")

	var coins: Dictionary = main.chest_loot_ui.choose_offer_at(1)
	check(coins.get("ok", false), "Coin Pouch should succeed")
	check_eq(main.room_reward_manager.coins, 25, "Coin Pouch gives 25 coins")
	main.chest_loot_ui.close_chest()

	# Second Wind on another chest heals to full.
	chest.setup(chest.room_index, chest.cell, 1)
	chest.loot_items = [TreasureChoiceScript.make_entry("second_wind")]
	main.player.take_damage(40)
	var ctx := {"player": main.player, "inventory_manager": main.inventory_manager}
	check(chest.choose_offer(0, ctx).get("ok", false), "Second Wind works when hurt")
	check_eq(main.player.get_current_hp(), main.player.get_max_hp(), "Second Wind heals to full")
	await _cleanup_main(main)


func test_item_offer_refused_when_bag_full() -> void:
	var main := await _spawn_main(42)
	for _i in range(12):
		main.inventory_manager.add_item("vital_charm", 1)
	var chest := _open_first_chest(main, ["vital_armor", "potion_pack", "coin_pouch"])

	var armor: Dictionary = main.chest_loot_ui.choose_offer_at(0)
	check(not armor.get("ok", true), "Item offer fails with a full bag")
	check_eq(main.chest_loot_ui.get_ui_state()["status"], "Inventory Full!", "UI says Inventory Full!")
	check_eq(chest.get_loot_items().size(), 3, "Offers stay after a failed pick")
	check_eq(main.inventory_manager.get_item_count("vital_armor"), 0, "Nothing added")

	var coins: Dictionary = main.chest_loot_ui.choose_offer_at(2)
	check(coins.get("ok", false), "A boon can still be picked with a full bag")
	main.chest_loot_ui.close_chest()

	main.try_interact_with_chest()
	check(
		str(main.chest_loot_ui.get_ui_state()["status"]).contains("already took Coin Pouch"),
		"Reopening shows what was taken"
	)
	main.chest_loot_ui.close_chest()
	await _cleanup_main(main)
