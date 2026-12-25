extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const DashVisualsScript := preload("res://scripts/visuals/dash_visuals.gd")
const CombatVfxScript := preload("res://scripts/visuals/combat_vfx.gd")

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


func test_sword_sweeps_each_combo_direction_then_returns_to_mouse_aim() -> void:
	_start_run(PlayerCharacters.WARRIOR)
	var attack_angles := [deg_to_rad(-45.0), deg_to_rad(90.0), deg_to_rad(157.5)]
	for combo_step in attack_angles.size():
		var attack_angle: float = attack_angles[combo_step]
		player.set_mouse_aim_world_position(
			player.position + Vector2.from_angle(attack_angle) * 120.0
		)
		var attack_direction := Vector2(player.get_aim_direction()).normalized()
		player._attack_cooldown = 0.0
		var attack := player.swing_melee()
		check(bool(attack.get("ok", false)), "combo swing %d starts" % combo_step)
		check_eq(int(attack.get("combo_step", -1)), combo_step, "combo step %d" % combo_step)

		player._update_visual_sprite()
		var initial_blade_angle := _sword_blade_angle()
		check(
			absf(wrapf(
				initial_blade_angle - (attack_direction.angle() + Player.SLASH_SWEEP_ANGLE_START),
				-PI,
				PI
			)) < 0.001,
			"combo swing %d starts at the leading edge (-1.15) of the slash arc" % combo_step
		)
		check(
			absf(wrapf(
				CombatVfxScript.slash_tip_angle(attack_direction, 0.0) - attack_direction.angle(),
				-PI,
				PI
			)) < 0.001,
			"combo slash trail starts at the damage direction"
		)
		check_eq(player._get_swing_lunge_offset(), Vector2.ZERO,
			"combo swing %d starts its visual lunge on impact" % combo_step)

		var sweep_progress := 0.65
		player._swing_visual_timer = Player.SWING_VISUAL_DURATION * (
			1.0 - Player.MELEE_SWING_SWEEP_FRACTION * sweep_progress
		)
		player._update_visual_sprite()
		var expected_mid_sweep := attack_direction.angle() + lerpf(
			Player.SLASH_SWEEP_ANGLE_START,
			Player.SLASH_SWEEP_ANGLE_END,
			sweep_progress
		)
		check(
			absf(wrapf(_sword_blade_angle() - expected_mid_sweep, -PI, PI)) < 0.001,
			"combo swing %d crosses its real 8-way attack direction" % combo_step
		)
		var lunge_progress := 0.65 * Player.MELEE_SWING_SWEEP_FRACTION
		check(
			is_equal_approx(
				player._get_swing_lunge_offset().length(),
				Player.SLASH_LUNGE_DISTANCE * sin(lunge_progress * PI)
			),
			"combo swing %d lunges by a short distance toward the hit" % combo_step
		)

		var mouse_angle := wrapf(attack_angle + 0.55, -PI, PI)
		player.set_mouse_aim_world_position(player.position + Vector2.from_angle(mouse_angle) * 120.0)
		player._swing_visual_timer = Player.SWING_VISUAL_DURATION * 0.01
		player._update_visual_sprite()
		check(
			absf(wrapf(_sword_blade_angle() - mouse_angle, -PI, PI)) < 0.03,
			"combo swing %d returns to the latest mouse aim" % combo_step
		)


func test_dash_sword_sweep_uses_dash_direction_instead_of_mouse_aim() -> void:
	_start_run(PlayerCharacters.WARRIOR)
	var dash_direction := Vector2i.ZERO
	for candidate: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		if player.is_cell_passable(player.cell + candidate):
			dash_direction = candidate
			break
	check(dash_direction != Vector2i.ZERO, "fixture has a clear dash direction")

	var mouse_angle := wrapf(Vector2(-dash_direction).angle(), -PI, PI)
	player.set_mouse_aim_world_position(player.position + Vector2.from_angle(mouse_angle) * 120.0)
	check(player._try_dash(dash_direction, 1.0 / 60.0), "warrior dash starts")
	var dash_visuals := player.get_dash_visuals()
	check_eq(dash_visuals.get_dash_direction(), dash_direction, "dash visuals retain the gameplay dash direction")
	dash_visuals.advance(DashVisualsScript.DASH_DURATION * Player.DASH_SLASH_SWEEP_FRACTION)
	player._update_visual_sprite()
	var expected_sweep_end := Vector2(dash_direction).angle() + Player.SLASH_SWEEP_ANGLE_END
	check(
		absf(wrapf(_sword_blade_angle() - expected_sweep_end, -PI, PI)) < 0.001,
		"lunge sword crosses the dash slash direction, not the mouse direction"
	)

	dash_visuals.finish()
	player._update_visual_sprite()
	check(
		absf(wrapf(_sword_blade_angle() - mouse_angle, -PI, PI)) < 0.001,
		"lunge sword returns to mouse aim when the dash finishes"
	)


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


func _start_run(character: String = PlayerCharacters.RANGER) -> void:
	main = MainScene.instantiate() as Main
	main.records_dir = "user://test_player_equipment_visual/%d" % Time.get_ticks_usec()
	main.auto_start_run = false
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(main)
	check(main.start_run_with_seed(42, character)["ok"], "start run")
	player = main.player
	body = player.get_node("VisualSprite") as Sprite2D
	weapon = body.get_node("WeaponSprite") as Sprite2D


func _sword_blade_angle() -> float:
	return wrapf(body.global_rotation + weapon.rotation - PI * 0.5, -PI, PI)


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
