extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")

var main: Main
var player: Player
var body: Sprite2D
var weapon: Sprite2D


func after_each() -> void:
	if is_instance_valid(main):
		main.free()


func test_select_player_skin_uses_highest_armor_tier() -> void:
	var armor_ids := ["", "leather_vest", "vital_armor", "chain_mail"]
	var helmet_ids := ["", "leather_cap", "vital_helm", "iron_helm"]
	var expected := [
		["elf_m", "dwarf_m", "dwarf_m", "knight_m"],
		["dwarf_m", "dwarf_m", "dwarf_m", "knight_m"],
		["dwarf_m", "dwarf_m", "dwarf_m", "knight_m"],
		["knight_m", "knight_m", "knight_m", "knight_m"],
	]
	for armor in range(armor_ids.size()):
		for helmet in range(helmet_ids.size()):
			check_eq(
				EquipmentManager.select_player_skin(armor_ids[armor], helmet_ids[helmet]),
				expected[armor][helmet],
				"skin for armor '%s' and helmet '%s'" % [armor_ids[armor], helmet_ids[helmet]]
			)


func test_each_skin_has_all_animation_frames() -> void:
	var rows := {"elf_m": 36, "dwarf_m": 292, "knight_m": 100}
	for skin in rows:
		var frames: Dictionary = Atlas.PLAYER_SKIN_FRAMES[skin]
		var y: int = rows[skin]
		var idle: Array[Rect2] = []
		var run: Array[Rect2] = []
		for index in range(4):
			idle.append(Rect2(128 + index * 16, y, 16, 28))
			run.append(Rect2(192 + index * 16, y, 16, 28))
		check_eq(frames["idle"], idle, "%s idle frames" % skin)
		check_eq(frames["run"], run, "%s run frames" % skin)
		check_eq(frames["hit"], [Rect2(256, y, 16, 28)], "%s hit frame" % skin)


func test_equipping_and_unequipping_chain_mail_updates_current_animation_frame() -> void:
	_start_run()
	player._process(0.2)
	check_eq(player.get_animation_frame_index(), 1, "idle advances before equipping")
	_equip("chain_mail", "armor")
	check_eq(player.get_equipment_visual()["skin_id"], "knight_m", "chain mail selects knight")
	check_eq(body.region_rect, Rect2(144, 100, 16, 28), "knight uses the current idle frame")

	check(main.equipment_manager.unequip_item("armor")["ok"], "unequip chain mail")
	check_eq(player.get_equipment_visual()["skin_id"], "elf_m", "empty armor restores elf")
	check_eq(body.region_rect, Rect2(144, 36, 16, 28), "elf uses the current idle frame")


func test_weapon_sprite_tracks_slot_priority_and_facing() -> void:
	_start_run()
	check(not weapon.visible, "no weapon is visible at start")
	_register_weapon("axe")
	_register_weapon("dagger")
	_register_weapon("bow", 2)
	_equip("axe", "weapon_2")
	check(weapon.visible, "weapon in slot two is visible when slot one is empty")
	check_eq(player.get_equipment_visual()["weapon_id"], "axe", "slot two supplies the weapon")
	check_eq(weapon.region_rect, Rect2(323, 10, 10, 21), "other weapons use the sword sprite")
	_equip("dagger", "weapon_1")
	check_eq(player.get_equipment_visual()["weapon_id"], "dagger", "slot one takes priority")

	_equip("bow", "weapon_1")
	check(weapon.is_visible_in_tree(), "equipping bow shows its sprite")
	check_eq(weapon.region_rect, Rect2(289, 195, 14, 26), "bow uses the bow sprite")
	player.set_facing_direction(Vector2i.RIGHT)
	player._process(0.0)
	var right_offset := weapon.position.x
	check(not weapon.flip_h and not body.flip_h and right_offset > 0.0, "weapon faces right")
	player.set_facing_direction(Vector2i.LEFT)
	player._process(0.0)
	check(weapon.flip_h and body.flip_h, "weapon flips with the player")
	check_eq(weapon.position.x, -right_offset, "weapon mirrors to the left hand position")

	check(main.equipment_manager.unequip_item("weapon_2")["ok"], "unequip two-handed bow")
	check(not weapon.visible, "unequipping the last weapon hides its sprite")


func test_new_run_resets_skin_and_weapon_immediately() -> void:
	_start_run()
	_register_weapon("axe")
	_equip("chain_mail", "armor")
	_equip("axe", "weapon_2")
	check_eq(player.get_equipment_visual(), {"skin_id": "knight_m", "weapon_id": "axe"}, "equipped")
	check(weapon.visible, "weapon is visible before restarting")

	check(main.start_run_with_seed(99)["ok"], "start another run")
	check_eq(player.get_equipment_visual(), {"skin_id": "elf_m", "weapon_id": ""}, "run reset")
	check_eq(body.region_rect, Rect2(128, 36, 16, 28), "new run starts on the first elf frame")
	check(not weapon.visible, "new run hides the weapon")
	await main.get_tree().process_frame


func _start_run() -> void:
	main = MainScene.instantiate() as Main
	main.records_dir = "user://test_player_equipment_visual/%d" % Time.get_ticks_usec()
	main.auto_start_run = false
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(main)
	check(main.start_run_with_seed(42)["ok"], "start run")
	player = main.player
	body = player.get_node("VisualSprite") as Sprite2D
	weapon = body.get_node("WeaponSprite") as Sprite2D


func _register_weapon(item_id: String, slots_required: int = 1) -> void:
	var item := ItemData.new()
	item.id = item_id
	item.name = item_id.capitalize()
	item.category = "Equipment"
	item.item_type = "equipment"
	item.allowed_slot_types = ["weapon"]
	item.slots_required = slots_required
	item.max_stack = 1
	check(main.item_database.register_definition(item)["ok"], "register %s" % item_id)


func _equip(item_id: String, slot: String) -> void:
	check(main.inventory_manager.add_item(item_id), "pick up %s" % item_id)
	check(main.equipment_manager.equip_item(item_id, slot)["ok"], "equip %s" % item_id)
