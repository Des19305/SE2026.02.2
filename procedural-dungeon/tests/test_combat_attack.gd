extends RefCounted

const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const ItemDatabaseScript := preload("res://scripts/inventory/item_database.gd")
const ItemDataScript := preload("res://scripts/inventory/item_data.gd")
const InventoryManagerScript := preload("res://scripts/inventory/inventory_manager.gd")
const EquipmentManagerScript := preload("res://scripts/inventory/equipment_manager.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")


class DummyTarget:
	extends Node2D

	signal health_changed(current_hp: int, max_hp: int)
	signal died(source: Node)

	var cell: Vector2i = Vector2i.ZERO
	var _hp: int = 30
	var _max_hp: int = 30
	var _defeated: bool = false

	func _init(initial_hp: int = 30, initial_cell: Vector2i = Vector2i.ZERO) -> void:
		_hp = initial_hp
		_max_hp = initial_hp
		cell = initial_cell

	func get_current_hp() -> int:
		return _hp

	func is_alive() -> bool:
		return not _defeated and _hp > 0

	func take_damage(amount: int, source: Node = null) -> Dictionary:
		if amount <= 0:
			return {"ok": false, "hp": _hp, "defeated": _defeated, "error": "invalid damage"}
		if _defeated or _hp <= 0:
			return {"ok": false, "hp": 0, "defeated": true, "error": "already defeated"}

		_hp = maxi(_hp - amount, 0)
		health_changed.emit(_hp, _max_hp)
		if _hp == 0:
			_defeated = true
			died.emit(source)

		return {"ok": true, "hp": _hp, "defeated": _defeated}


class PositionlessTarget:
	extends Node2D

	var _hp: int = 30

	func _init(initial_hp: int = 30) -> void:
		_hp = initial_hp

	func get_current_hp() -> int:
		return _hp

	func is_alive() -> bool:
		return _hp > 0

	func take_damage(amount: int, _source: Node = null) -> Dictionary:
		_hp = maxi(_hp - amount, 0)
		return {"ok": true, "hp": _hp, "defeated": _hp == 0}


func _create_grid() -> DungeonGrid:
	var dungeon := {
		"ok": true,
		"error": "",
		"seed": 1,
		"width": 5,
		"height": 5,
		"tiles": [
			[0, 0, 0, 0, 0],
			[0, 1, 1, 1, 0],
			[0, 1, 1, 1, 0],
			[0, 1, 1, 1, 0],
			[0, 0, 0, 0, 0],
		],
		"rooms": [],
		"start_cell": Vector2i(1, 1),
		"boss_cell": Vector2i(3, 3),
	}
	return GridScript.from_dungeon(dungeon)["grid"]


func test_attack_input_action_configured_with_space() -> String:
	if not InputMap.has_action("attack"):
		return "project.godot must define the 'attack' input action"

	var events: Array[InputEvent] = InputMap.action_get_events("attack")
	var has_left_click := false
	var has_j_key := false
	var has_space_key := false

	for event in events:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			has_left_click = true
		elif event is InputEventKey:
			var key_event := event as InputEventKey
			if key_event.physical_keycode == KEY_J or key_event.keycode == KEY_J:
				has_j_key = true
			if key_event.physical_keycode == KEY_SPACE or key_event.keycode == KEY_SPACE:
				has_space_key = true

	if not has_left_click:
		return "'attack' action must be bound to Left Mouse Button"
	if not has_j_key:
		return "'attack' action must include KEY_J fallback"
	if not has_space_key:
		return "'attack' action must include KEY_SPACE"
	return ""


func test_successful_player_attack_applies_damage_and_emits_signals() -> String:
	var combat := CombatManagerScript.new()
	var player: Player = PlayerScript.new()
	player.setup(_create_grid())
	player.set_invulnerability_duration(0.0)
	var target := DummyTarget.new(25, Vector2i(2, 1))

	var resolved_events: Array = []
	var target_hp_events: Array = []
	var attack_triggered_dirs: Array = []
	combat.attack_resolved.connect(
		func(attacker: Node, hit_target: Node, damage: int) -> void:
			resolved_events.append([attacker, hit_target, damage])
	)
	target.health_changed.connect(
		func(current_hp: int, max_hp: int) -> void:
			target_hp_events.append([current_hp, max_hp])
	)
	player.attack_triggered.connect(
		func(dir: Vector2i) -> void:
			attack_triggered_dirs.append(dir)
	)

	player.setup_combat(combat, func(faced_cell: Vector2i) -> Node:
		return target if faced_cell == target.cell else null
	)
	player.set_facing_direction(Vector2i.RIGHT)

	var result: Dictionary = player.try_attack()
	var message := ""
	if not result.get("ok", false) or result.get("error", "") != "":
		message = "valid adjacent attack should succeed"
	elif result.get("damage", -1) != Player.BASE_ATTACK_DAMAGE:
		message = "attack damage should match Player.BASE_ATTACK_DAMAGE"
	elif result.get("target_hp", -1) != 15 or target.get_current_hp() != 15:
		message = "target HP should decrease from 25 to 15"
	elif target_hp_events != [[15, 25]]:
		message = "target health_changed should emit [15, 25]"
	elif resolved_events != [[player, target, Player.BASE_ATTACK_DAMAGE]]:
		message = "CombatManager.attack_resolved should emit attacker, target, and damage"
	elif attack_triggered_dirs != [Vector2i.RIGHT]:
		message = "player.attack_triggered should emit facing direction"

	target.free()
	player.free()
	combat.free()
	return message


func test_fatal_attack_clamps_hp_and_emits_died_once() -> String:
	var combat := CombatManagerScript.new()
	var player: Player = PlayerScript.new()
	player.setup(_create_grid())
	player.set_invulnerability_duration(0.0)
	var target := DummyTarget.new(8, Vector2i(2, 1))

	var died_sources: Array = []
	target.died.connect(func(source: Node) -> void: died_sources.append(source))

	var first: Dictionary = player.try_attack(target, combat)
	player._attack_cooldown = 0.0
	var second: Dictionary = player.try_attack(target, combat)

	var message := ""
	if not first.get("ok", false) or first.get("target_hp", -1) != 0:
		message = "fatal attack should succeed and clamp target HP to 0"
	elif target.is_alive():
		message = "target should no longer be alive at 0 HP"
	elif died_sources != [player]:
		message = "died signal should emit once with attacker as source"
	elif second.get("ok", true):
		message = "attacking an already defeated target must fail"
	elif died_sources.size() != 1:
		message = "died signal must not emit more than once"

	target.free()
	player.free()
	combat.free()
	return message


func test_invalid_targets_and_out_of_range_do_not_deal_damage() -> String:
	var combat := CombatManagerScript.new()
	var player: Player = PlayerScript.new()
	player.setup(_create_grid())
	player.set_invulnerability_duration(0.0)
	var far_target := DummyTarget.new(30, Vector2i(3, 1))
	var valid_target := DummyTarget.new(30, Vector2i(2, 1))
	var non_damageable := Node2D.new()
	var positionless_target := PositionlessTarget.new(30)
	var positionless_attacker := Node2D.new()

	var resolved_count := 0
	combat.attack_resolved.connect(func(_a: Node, _t: Node, _d: int) -> void: resolved_count += 1)

	var target_pos_result: Dictionary = combat.resolve_attack(player, positionless_target, 10)
	var attacker_pos_result: Dictionary = combat.resolve_attack(positionless_attacker, valid_target, 10)

	var message := ""
	if combat.resolve_attack(null, far_target, 10)["ok"]:
		message = "null attacker must fail"
	elif combat.resolve_attack(player, null, 10)["ok"]:
		message = "null target must fail"
	elif combat.resolve_attack(player, player, 10)["ok"]:
		message = "self-attack must fail"
	elif combat.resolve_attack(player, non_damageable, 10)["ok"]:
		message = "non-damageable target must fail"
	elif combat.resolve_attack(player, far_target, 0)["ok"] or combat.resolve_attack(player, far_target, -5)["ok"]:
		message = "non-positive base_damage must fail"
	elif target_pos_result.get("ok", true) or target_pos_result.get("error", "") != "target_position_missing":
		message = "positionless target must fail with target_position_missing"
	elif positionless_target.get_current_hp() != 30:
		message = "positionless target must not take damage"
	elif attacker_pos_result.get("ok", true) or attacker_pos_result.get("error", "") != "attacker_position_missing":
		message = "positionless attacker must fail with attacker_position_missing"
	elif valid_target.get_current_hp() != 30:
		message = "target must not take damage from positionless attacker"
	else:
		var range_result: Dictionary = player.try_attack(far_target, combat)
		if range_result.get("ok", true) or range_result.get("error", "") != "target_out_of_range":
			message = "out-of-range target must fail with target_out_of_range"
		elif far_target.get_current_hp() != 30:
			message = "out-of-range target must not take damage"
		elif player.get_attack_cooldown() != 0.0:
			message = "failed out-of-range attack must not consume cooldown"
		elif resolved_count != 0:
			message = "failed attacks must not emit attack_resolved"

	non_damageable.free()
	positionless_attacker.free()
	positionless_target.free()
	valid_target.free()
	far_target.free()
	player.free()
	combat.free()
	return message


func test_empty_swing_does_not_trigger_cooldown_and_valid_hit_enforces_cooldown() -> String:
	var combat := CombatManagerScript.new()
	var player: Player = PlayerScript.new()
	player.setup(_create_grid())
	player.set_invulnerability_duration(0.0)
	var target := DummyTarget.new(40, Vector2i(2, 1))

	player.setup_combat(combat, func(_faced_cell: Vector2i) -> Node:
		return null
	)

	var empty_result: Dictionary = player.try_attack()
	var message := ""
	if empty_result.get("ok", true) or empty_result.get("error", "") != "no_target":
		message = "empty swing should return no_target failure"
	elif player.get_attack_cooldown() != 0.0 or not player.can_attack():
		message = "empty swing must not trigger attack cooldown"
	else:
		var hit_1: Dictionary = player.try_attack(target, combat)
		var hit_2: Dictionary = player.try_attack(target, combat)
		if not hit_1.get("ok", false):
			message = "first valid attack should succeed"
		elif hit_2.get("ok", true) or hit_2.get("error", "") != "attack_on_cooldown":
			message = "immediate repeated attack must be blocked by cooldown"
		elif target.get_current_hp() != 30:
			message = "blocked repeat attack must not deal extra damage"
		else:
			player._process(Player.ATTACK_INTERVAL + 0.01)
			var hit_3: Dictionary = player.try_attack(target, combat)
			if not hit_3.get("ok", false) or target.get_current_hp() != 20:
				message = "attack should succeed again after ATTACK_INTERVAL elapses"

	target.free()
	player.free()
	combat.free()
	return message


func test_player_take_damage_and_defeat_blocks_actions_until_reset() -> String:
	var combat := CombatManagerScript.new()
	var player: Player = PlayerScript.new()
	player.setup(_create_grid())
	player.set_invulnerability_duration(0.0)
	var target := DummyTarget.new(30, Vector2i(2, 1))
	var attacker_node := Node2D.new()

	var hp_events: Array = []
	var died_events: Array = []
	player.health_changed.connect(func(cur: int, mx: int) -> void: hp_events.append([cur, mx]))
	player.died.connect(func(src: Node) -> void: died_events.append(src))

	var dmg_1: Dictionary = player.take_damage(40, attacker_node)
	var dmg_2: Dictionary = player.take_damage(80, attacker_node)
	var dmg_3: Dictionary = player.take_damage(10, attacker_node)

	var message := ""
	if not dmg_1.get("ok", false) or dmg_1.get("hp", -1) != 60 or dmg_1.get("defeated", true):
		message = "non-fatal player damage should reduce HP to 60"
	elif not dmg_2.get("ok", false) or dmg_2.get("hp", -1) != 0 or not dmg_2.get("defeated", false):
		message = "fatal player damage should clamp HP to 0 and mark defeated"
	elif dmg_3.get("ok", true):
		message = "damaging an already defeated player must fail"
	elif hp_events != [[60, 100], [0, 100]]:
		message = "player health_changed should emit [60, 100] and [0, 100]"
	elif died_events != [attacker_node]:
		message = "player died signal should emit once with attacker_node"
	elif player.try_move(Vector2i.RIGHT).get("ok", true):
		message = "defeated player must not move"
	elif player.try_attack(target, combat).get("ok", true):
		message = "defeated player must not attack"
	elif player.heal(10).get("ok", true):
		message = "defeated player must not heal"
	else:
		player.reset_hp()
		if not player.is_alive() or player.get_current_hp() != 100:
			message = "reset_hp should restore player alive state and HP"
		elif not player.try_attack(target, combat).get("ok", false):
			message = "player should be able to attack again after reset_hp"

	attacker_node.free()
	target.free()
	player.free()
	combat.free()
	return message


func test_attack_respects_combat_state_and_equipment_lock_compatibility() -> String:
	var combat := CombatManagerScript.new()
	var run_manager := RunManagerScript.new()
	var item_db := ItemDatabaseScript.new()
	var sword := ItemDataScript.new()
	sword.id = "iron_sword"
	sword.name = "Iron Sword"
	sword.category = "Equipment"
	sword.item_type = "equipment"
	sword.allowed_slot_types = ["weapon"]
	sword.slots_required = 1
	sword.stackable = false
	sword.max_stack = 1
	item_db.register_definition(sword)

	var inventory := InventoryManagerScript.new(item_db, run_manager)
	inventory.add_item("iron_sword", 1)
	var player: Player = PlayerScript.new()
	player.setup(_create_grid())
	player.set_invulnerability_duration(0.0)
	var equipment := EquipmentManagerScript.new(item_db, inventory, run_manager, player)
	var target := DummyTarget.new(30, Vector2i(2, 1))

	var attack_outside: Dictionary = player.try_attack(target, combat)
	var message := ""
	if not attack_outside.get("ok", false):
		message = "attack should succeed without mutating combat state"
	elif player.is_in_combat():
		message = "try_attack must not implicitly enter combat state"
	else:
		player._attack_cooldown = 0.0
		player.start_combat()
		var equip_while_combat: Dictionary = equipment.equip_item("iron_sword", "weapon_1")
		var attack_inside: Dictionary = player.try_attack(target, combat)
		if equip_while_combat.get("error", "") != "in_combat":
			message = "EquipmentManager must still block equip while in_combat"
		elif not attack_inside.get("ok", false):
			message = "attack should succeed while in_combat"

	target.free()
	player.free()
	run_manager.free()
	combat.free()
	return message


func test_attack_flash_activates_on_swing_and_decays() -> String:
	var combat := CombatManagerScript.new()
	var player: Player = PlayerScript.new()
	player.setup(_create_grid())
	player.set_invulnerability_duration(0.0)
	player.setup_combat(combat, func(_c: Vector2i) -> Node: return null)
	player.set_facing_direction(Vector2i.RIGHT)

	var swing: Dictionary = player.try_attack()
	var message := ""
	if swing.get("error", "") != "no_target":
		message = "empty swing should return no_target"
	elif player._attack_flash_timer <= 0.0 or player._attack_flash_dir != Vector2i.RIGHT:
		message = "empty swing should activate attack flash in facing direction"
	else:
		player._process(Player.ATTACK_FLASH_DURATION + 0.05)
		if player._attack_flash_timer != 0.0:
			message = "attack flash timer should decay to 0 after duration"

	player.free()
	combat.free()
	return message


func test_hud_displays_swing_and_hit_attack_status() -> String:
	var hud_scene: PackedScene = preload("res://scenes/hud/hud.tscn")
	var hud := hud_scene.instantiate()
	var combat := CombatManagerScript.new()
	var run_manager := RunManagerScript.new()
	var item_db := ItemDatabaseScript.new()
	var inventory := InventoryManagerScript.new(item_db, run_manager)
	var player: Player = PlayerScript.new()
	player.setup(_create_grid())
	player.set_invulnerability_duration(0.0)
	var equipment := EquipmentManagerScript.new(item_db, inventory, run_manager, player)

	var target := DummyTarget.new(30, Vector2i(2, 1))
	player.setup_combat(combat, func(_c: Vector2i) -> Node: return null)
	hud.setup(player, equipment, inventory, run_manager, combat)

	var attack_label: Label = hud.get_node("MarginContainer/VBoxContainer/AttackLabel")
	var message := ""
	if attack_label.visible:
		message = "AttackLabel should start hidden"
	else:
		player.try_attack()
		if not attack_label.visible or attack_label.text != "Attack: Swing":
			message = "AttackLabel should show 'Attack: Swing' on empty swing"
		else:
			player.try_attack(target, combat)
			if not attack_label.visible or attack_label.text != "Attack: Hit (-10 HP)":
				message = "AttackLabel should show 'Attack: Hit (-10 HP)' on hit"
			else:
				hud._process(hud.ATTACK_STATUS_DURATION + 0.05)
				if attack_label.visible or attack_label.text != "":
					message = "AttackLabel should clear and hide after duration"

	target.free()
	hud.free()
	player.free()
	run_manager.free()
	combat.free()
	return message


func test_ui_non_interactive_containers_ignore_mouse_clicks() -> String:
	var hud := preload("res://scenes/hud/hud.tscn").instantiate()
	var hotbar := preload("res://scenes/ui/hotbar_ui.tscn").instantiate()
	var message := ""

	if hud.get_node("MarginContainer/VBoxContainer").mouse_filter != Control.MOUSE_FILTER_IGNORE:
		message = "HUD VBoxContainer must use MOUSE_FILTER_IGNORE"
	elif hotbar.get_node("MarginContainer").mouse_filter != Control.MOUSE_FILTER_IGNORE:
		message = "Hotbar MarginContainer must use MOUSE_FILTER_IGNORE"
	elif hotbar.get_node("MarginContainer/VBoxContainer").mouse_filter != Control.MOUSE_FILTER_IGNORE:
		message = "Hotbar VBoxContainer must use MOUSE_FILTER_IGNORE"
	elif hotbar.get_node("MarginContainer/VBoxContainer/Slots").mouse_filter != Control.MOUSE_FILTER_IGNORE:
		message = "Hotbar Slots container must use MOUSE_FILTER_IGNORE"
	elif hotbar.get_node("MarginContainer/VBoxContainer/Slots/Slot1Button").mouse_filter != Control.MOUSE_FILTER_STOP:
		message = "Hotbar Slot1Button must still stop mouse clicks"

	hud.free()
	hotbar.free()
	return message


func test_combat_dummy_can_be_damaged_and_defeated() -> String:
	var dummy_script := preload("res://scripts/combat/combat_dummy.gd")
	var combat := CombatManagerScript.new()
	var player: Player = PlayerScript.new()
	var grid := _create_grid()
	player.setup(grid)
	var dummy: Node2D = dummy_script.new()
	dummy.setup(Vector2i(2, 1), grid, 20)

	var hit1: Dictionary = player.try_attack(dummy, combat)
	var hp_after_hit1: int = dummy.get_current_hp()
	player._attack_cooldown = 0.0
	var hit2: Dictionary = player.try_attack(dummy, combat)

	var message := ""
	if not hit1.get("ok", false) or hp_after_hit1 != 10:
		message = "first hit should reduce CombatDummy HP from 20 to 10 (got %s, hp=%d)" % [str(hit1), hp_after_hit1]
	elif not hit2.get("ok", false) or dummy.get_current_hp() != 0 or dummy.is_alive():
		message = "second hit should defeat CombatDummy at 0 HP"

	dummy.free()
	player.free()
	combat.free()
	return message


func test_hold_to_fire_continuous_cadence_and_replay_determinism() -> String:
	var main_scene: PackedScene = preload("res://main.tscn")
	var tree := Engine.get_main_loop() as SceneTree
	var temp_dir := "user://test_hold_fire_runs_%d" % Time.get_ticks_usec()
	var main: Main = main_scene.instantiate() as Main
	main.records_dir = temp_dir
	tree.root.add_child(main)
	main.set_process(false)
	await tree.process_frame
	await tree.process_frame

	var boss_cell: Vector2i = main.boss.get_cell()
	var player_cell := Vector2i(-1, -1)
	for offset: Vector2i in [Vector2i(-3, 0), Vector2i(3, 0), Vector2i(0, -3), Vector2i(0, 3), Vector2i(-2, -1), Vector2i(2, 1)]:
		var candidate: Vector2i = boss_cell + offset
		if main.dungeon_grid.in_bounds(candidate) and main.dungeon_grid.is_walkable(candidate):
			player_cell = candidate
			break

	var message := ""
	if player_cell == Vector2i(-1, -1):
		message = "Could not find walkable cell near boss for hold-to-fire test"
	else:
		main.player.cell = player_cell
		main.player.position = main.dungeon_grid.cell_center(player_cell)
		main.player.facing_direction = Vector2i(signi(boss_cell.x - player_cell.x), signi(boss_cell.y - player_cell.y))

		var live_shot_ticks: Array[int] = []
		var live_conn := func(_proj: Node, _dir: Vector2i) -> void:
			live_shot_ticks.append(main.tick_counter)
		main.player.projectile_fired.connect(live_conn)

		Input.action_press("attack")
		main.advance_fixed_ticks(60)
		Input.action_release("attack")
		main.player.projectile_fired.disconnect(live_conn)

		var live_boss_hp: int = main.boss.get_current_hp()
		var live_player_pos: Vector2 = main.player.position
		var end_res: Dictionary = main.run_manager.end_run(false, "hold fire test")
		if not end_res.get("ok", false):
			message = "Failed to end live hold-to-fire run: %s" % str(end_res)
		elif live_shot_ticks.size() < 2:
			message = "Holding attack across 60 ticks should fire multiple shots, got %s" % str(live_shot_ticks)
		else:
			var replay_res: Dictionary = main.replay_last_run()
			if not replay_res.get("ok", false):
				message = "Failed to start replay: %s" % str(replay_res)
			else:
				main.player.cell = player_cell
				main.player.position = main.dungeon_grid.cell_center(player_cell)
				main.player.facing_direction = Vector2i(signi(boss_cell.x - player_cell.x), signi(boss_cell.y - player_cell.y))

				var replay_shot_ticks: Array[int] = []
				var replay_conn := func(_proj: Node, _dir: Vector2i) -> void:
					replay_shot_ticks.append(main.tick_counter)
				main.player.projectile_fired.connect(replay_conn)
				main.advance_fixed_ticks(60)
				main.player.projectile_fired.disconnect(replay_conn)

				var replay_boss_hp: int = main.boss.get_current_hp()
				var replay_player_pos: Vector2 = main.player.position
				if replay_shot_ticks != live_shot_ticks:
					message = "Replay shot ticks %s did not match live %s" % [str(replay_shot_ticks), str(live_shot_ticks)]
				elif replay_boss_hp != live_boss_hp:
					message = "Replay boss HP %d did not match live %d" % [replay_boss_hp, live_boss_hp]
				elif not replay_player_pos.is_equal_approx(live_player_pos):
					message = "Replay player position %s did not match live %s" % [str(replay_player_pos), str(live_player_pos)]

	Input.action_release("attack")
	if is_instance_valid(main):
		tree.root.remove_child(main)
		main.free()
	var dir := DirAccess.open(temp_dir)
	if dir != null:
		for f in dir.get_files():
			dir.remove(f)
		DirAccess.remove_absolute(temp_dir)
	return message
