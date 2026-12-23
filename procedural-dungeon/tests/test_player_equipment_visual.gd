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
	check(weapon.is_visible_in_tree(), "ranger always holds the bow visually at start")
	check_eq(player.get_equipment_visual()["weapon_id"], "bow", "ranger defaults to bow weapon")
	check_eq(weapon.region_rect, Atlas.WEAPON_BOW, "ranger bow uses Atlas.WEAPON_BOW")

	_register_weapon("axe")
	_register_weapon("dagger")
	_register_weapon("bow", 2)
	_equip("axe", "weapon_2")
	check_eq(player.get_equipment_visual()["weapon_id"], "bow", "ranger keeps bow when equipping axe")
	check_eq(weapon.region_rect, Atlas.WEAPON_BOW, "bow sprite remains Atlas.WEAPON_BOW")
	_equip("dagger", "weapon_1")
	check_eq(player.get_equipment_visual()["weapon_id"], "bow", "ranger keeps bow when equipping dagger")

	player.set_facing_direction(Vector2i.RIGHT)
	player._process(0.0)
	var right_offset := weapon.position.x
	check(not weapon.flip_h and not weapon.flip_v and not body.flip_h and right_offset > 0.0,
		"bow faces right without vertical flip")
	check(is_equal_approx(wrapf(weapon.rotation, -PI, PI), 0.0), "bow rotation is 0 when aiming right")

	player.set_facing_direction(Vector2i.LEFT)
	player._process(0.0)
	check(not weapon.flip_h and weapon.flip_v and body.flip_h,
		"bow flips vertically when aiming left so it is never upside down")
	check(is_equal_approx(weapon.position.x, -right_offset), "bow orbits to the left hand position")
	check(is_equal_approx(absf(wrapf(weapon.rotation, -PI, PI)), PI), "bow rotation is +/-PI when aiming left")

	# Continuous 360-degree aim (not snapped to 8 directions).
	var angle_right_up := deg_to_rad(-37.0)
	player.set_mouse_aim_world_position(player.position + Vector2.from_angle(angle_right_up) * 120.0)
	player._process(0.0)
	check(is_equal_approx(wrapf(weapon.rotation - angle_right_up, -PI, PI), 0.0),
		"bow rotation follows continuous angle -37 deg without 8-dir snapping")
	check(not weapon.flip_v, "bow is not flipped vertically when cos(angle) > 0")

	var angle_left_down := deg_to_rad(143.0)
	player.set_mouse_aim_world_position(player.position + Vector2.from_angle(angle_left_down) * 120.0)
	player._process(0.0)
	check(is_equal_approx(wrapf(weapon.rotation - angle_left_down, -PI, PI), 0.0),
		"bow rotation follows continuous angle +143 deg without 8-dir snapping")
	check(weapon.flip_v, "bow flips vertically when aiming left (cos(angle) < 0)")

	# Bow recoil plays visually on shot without changing gameplay state, then recovers.
	var rest_pos := weapon.position
	var shot := player.fire_projectile()
	check(bool(shot.get("ok", false)), "ranger shot fires")
	if shot.get("projectile", null) != null and is_instance_valid(shot["projectile"]):
		shot["projectile"].free()
	player._process(0.0)
	var expected_recoil_dir := -Vector2.from_angle(angle_left_down)
	check((weapon.position - rest_pos).dot(expected_recoil_dir) > 0.5,
		"bow kicks back opposite aim direction on shot")
	player._process(Player.BOW_RECOIL_DURATION + 0.02)
	check(weapon.position.is_equal_approx(rest_pos), "bow returns smoothly to rest after recoil")

	# Dashing while aiming left keeps continuous bow rotation and flip_v smooth without snapping.
	player.step_tick(1.0 / 60.0, Vector2i.RIGHT, false, true, Vector2i.ZERO, Vector2.from_angle(angle_left_down))
	for _i in range(4):
		player._process(0.02)
		var world_bow_rot := wrapf(body.rotation + weapon.rotation, -PI, PI)
		check(is_equal_approx(wrapf(world_bow_rot - angle_left_down, -PI, PI), 0.0),
			"bow world rotation stays aimed during dash without snapping")
		check(weapon.flip_v, "bow stays vertically flipped while aiming left during dash")

	check(main.equipment_manager.unequip_item("weapon_1")["ok"], "unequip dagger")
	check(weapon.visible and weapon.region_rect == Atlas.WEAPON_BOW,
		"unequipping slot item keeps ranger holding Atlas.WEAPON_BOW")


func test_new_run_resets_skin_and_weapon_immediately() -> void:
	_start_run()
	_register_weapon("axe")
	_equip("chain_mail", "armor")
	_equip("axe", "weapon_2")
	check_eq(player.get_equipment_visual(), {"skin_id": "knight_m", "weapon_id": "bow"}, "equipped armor with ranger bow")
	check(weapon.visible, "weapon is visible before restarting")

	check(main.start_run_with_seed(99)["ok"], "start another run")
	check_eq(player.get_equipment_visual(), {"skin_id": "elf_m", "weapon_id": "bow"}, "run reset")
	check_eq(body.region_rect, Rect2(128, 36, 16, 28), "new run starts on the first elf frame")
	check(weapon.visible and weapon.region_rect == Atlas.WEAPON_BOW, "new run keeps ranger holding bow")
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
