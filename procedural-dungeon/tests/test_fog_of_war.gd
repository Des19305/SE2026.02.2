extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const PlayerScript := preload("res://scenes/player/player.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const CombatDummyScript := preload("res://scripts/combat/combat_dummy.gd")
const RoomControllerScript := preload("res://scripts/rooms/room_controller.gd")
const RoomTypesScript := preload("res://scripts/rooms/room_types.gd")

const SEED_42_CONFIG := {
	"width": 50,
	"height": 50,
	"min_rooms": 8,
	"max_rooms": 12,
	"min_room_size": 5,
	"max_room_size": 10,
}


func _open_grid(w: int = 10, h: int = 10) -> DungeonGrid:
	var tiles: Array = []
	for y in range(h):
		var row: Array = []
		for x in range(w):
			row.append(0 if (x == 0 or y == 0 or x == w - 1 or y == h - 1) else 1)
		tiles.append(row)
	var dungeon := {
		"ok": true,
		"error": "",
		"seed": 1,
		"width": w,
		"height": h,
		"tiles": tiles,
		"rooms": [],
		"start_cell": Vector2i(1, 1),
		"boss_cell": Vector2i(w - 2, h - 2),
	}
	return GridScript.from_dungeon(dungeon)["grid"]


func _spawn_main_with_config(run_seed: int, config: Dictionary, records_dir: String) -> Main:
	var main: Main = MainScene.instantiate() as Main
	main.auto_start_run = false
	main.records_dir = records_dir
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(main)
	await tree.process_frame
	main.start_run(run_seed, config)
	await tree.process_frame
	return main


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)


func _find_unvisited_room_threshold(main: Main) -> Dictionary:
	var grid: DungeonGrid = main.dungeon_grid
	var rc = main.room_controller
	if grid == null or rc == null:
		return {}

	var max_range_sq: float = PlayerScript.PROJECTILE_RANGE * PlayerScript.PROJECTILE_RANGE
	for room_idx in rc.rooms.size():
		if rc.get_state(room_idx) != RoomControllerScript.State.UNVISITED:
			continue
		var enemies: Array = main._enemies_by_room.get(room_idx, [])
		if enemies.is_empty():
			continue
		var rect: Rect2i = rc.get_room_rect(room_idx)
		# Scan perimeter cells inside the room and adjacent cells outside the room
		# so we find a direct 1-step entry across the doorway/threshold.
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var inside_cell := Vector2i(x, y)
				if not grid.is_walkable(inside_cell):
					continue
				for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					var outside_cell: Vector2i = inside_cell + dir
					if not grid.in_bounds(outside_cell) or not grid.is_walkable(outside_cell):
						continue
					if rc.room_at(outside_cell) == room_idx:
						continue
					if main._get_attack_target_at_cell(inside_cell) != null:
						continue
					if main._get_attack_target_at_cell(outside_cell) != null:
						continue
					for enemy in enemies:
						if not is_instance_valid(enemy) or not enemy.is_alive():
							continue
						var enemy_cell: Vector2i = enemy.get_cell()
						if Vector2(enemy_cell - outside_cell).length_squared() > max_range_sq:
							continue
						if Vector2(enemy_cell - inside_cell).length_squared() > max_range_sq:
							continue
						if main.player._has_line_of_sight(outside_cell, enemy_cell) \
								and main.player._has_line_of_sight(inside_cell, enemy_cell):
							return {
								"room_index": room_idx,
								"outside_cell": outside_cell,
								"inside_cell": inside_cell,
								"enemy": enemy,
							}
	return {}


func test_player_lock_on_respects_target_visibility_checker_and_defaults_true() -> void:
	var grid := _open_grid(10, 10)
	var player: Player = PlayerScript.new()
	player.setup(grid)
	player.set_auto_target_enabled(true)
	player.set_facing_direction(Vector2i.LEFT)

	var dummy := CombatDummyScript.new()
	dummy.setup(Vector2i(4, 1), grid, 20)
	player.set_target_provider(func() -> Array: return [dummy])

	# Backward compatibility: without visibility checker, target locks normally.
	check_eq(player.get_locked_target(), dummy, "Default visibility checker must keep standalone lock-on working")
	check(player.has_lock_on_reticle(), "Default visibility checker must keep lock-on reticle active")

	# Fogged/unexplored checker hides lock-on and reticle.
	var visibility_state := {"visible": false}
	player.set_target_visibility_checker(func(_target: Node) -> bool: return bool(visibility_state["visible"]))
	check(player.get_locked_target() == null, "Fog-hidden target must clear _locked_target")
	check(not player.has_lock_on_reticle(), "Fog-hidden target must deactivate lock-on reticle")
	check_eq(player.get_lock_on_reticle_cell(), Vector2i(-1, -1), "Fog-hidden reticle cell must be (-1, -1)")

	# Revealing target enables lock-on and reticle.
	visibility_state["visible"] = true
	player.update_aim()
	check_eq(player.get_locked_target(), dummy, "Revealed target must lock on")
	check(player.has_lock_on_reticle(), "Revealed target must activate lock-on reticle")
	check_eq(player.get_lock_on_reticle_cell(), Vector2i(4, 1), "Revealed reticle cell must match target")

	# Re-hiding target must clear an active _locked_target in update_aim().
	visibility_state["visible"] = false
	player.update_aim()
	check(player.get_locked_target() == null, "update_aim() must clear active _locked_target when hidden by fog")
	check(not player.has_lock_on_reticle(), "Lock-on reticle must deactivate when target becomes hidden by fog")

	dummy.free()
	player.free()


func test_issue_105_seed_42_lock_on_ignores_unexplored_room_enemies() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_issue_105_seed42/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, SEED_42_CONFIG, records_dir)

	var setup_info := _find_unvisited_room_threshold(main)
	if setup_info.is_empty():
		# Fallback: if no spawned enemy happened to have direct doorway LOS on Seed 42,
		# place one inside an UNVISITED room with direct LOS to a doorway threshold.
		for room_idx in main.room_controller.rooms.size():
			if main.room_controller.get_state(room_idx) != RoomControllerScript.State.UNVISITED:
				continue
			if main.room_types[room_idx] == RoomTypesScript.Type.TREASURE:
				continue
			var rect: Rect2i = main.room_controller.get_room_rect(room_idx)
			for y in range(rect.position.y, rect.end.y):
				for x in range(rect.position.x, rect.end.x):
					var inside_cell := Vector2i(x, y)
					if not main.dungeon_grid.is_walkable(inside_cell):
						continue
					for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
						var outside_cell: Vector2i = inside_cell + dir
						var deep_cell: Vector2i = inside_cell - dir * 2
						if not main.dungeon_grid.in_bounds(outside_cell) or not main.dungeon_grid.is_walkable(outside_cell):
							continue
						if main.room_controller.room_at(outside_cell) == room_idx:
							continue
						if rect.has_point(deep_cell) and main.dungeon_grid.is_walkable(deep_cell) \
								and main._get_attack_target_at_cell(deep_cell) == null \
								and main._get_attack_target_at_cell(inside_cell) == null \
								and main._get_attack_target_at_cell(outside_cell) == null:
							var spawned: Dictionary = main._spawn_enemy_for_archetype(
								deep_cell, 30, Enemy.Archetype.CRAWLER, room_idx
							)
							if spawned.get("ok", false) and spawned.get("enemy") != null:
								setup_info = {
									"room_index": room_idx,
									"outside_cell": outside_cell,
									"inside_cell": inside_cell,
									"enemy": spawned["enemy"],
								}
								break
					if not setup_info.is_empty():
						break
				if not setup_info.is_empty():
					break
			if not setup_info.is_empty():
				break

	check(not setup_info.is_empty(), "Seed 42 (50x50, 8..12 rooms) must provide an unvisited room with doorway LOS to an enemy")
	if not setup_info.is_empty():
		var room_idx: int = setup_info["room_index"]
		var outside_cell: Vector2i = setup_info["outside_cell"]
		var inside_cell: Vector2i = setup_info["inside_cell"]
		var enemy: Enemy = setup_info["enemy"]
		var enemy_cell: Vector2i = enemy.get_cell()

		# Position player right outside the unexplored room while Fog of War still covers it.
		main.player.set_auto_target_enabled(true)
		main.player.cell = outside_cell
		main.player.position = main.dungeon_grid.cell_center(outside_cell)
		main._on_player_moved(outside_cell)
		main.player.update_aim()

		check_eq(
			main.room_controller.get_state(room_idx),
			RoomControllerScript.State.UNVISITED,
			"Target room must remain UNVISITED while player stands outside"
		)
		check(
			not main.dungeon_renderer.is_cell_visible_in_fog(enemy_cell),
			"Enemy cell inside unexplored room must be hidden by Fog of War"
		)
		check(
			main.player._has_line_of_sight(outside_cell, enemy_cell),
			"Precondition: doorway has clear geometric LOS so only Fog of War blocks lock-on"
		)
		check(
			main.player.get_locked_target() == null,
			"Issue #105: Player must NOT lock onto enemy inside unexplored fog-covered room"
		)
		check(
			not main.player.has_lock_on_reticle(),
			"Issue #105: Lock-on reticle must stay hidden when enemy is in unexplored room"
		)
		check_eq(
			main.player.get_lock_on_reticle_cell(),
			Vector2i(-1, -1),
			"Issue #105: Lock-on reticle cell must be (-1, -1) while unexplored"
		)

		# Step across the threshold into the room, revealing it from Fog of War.
		var step_dir: Vector2i = inside_cell - outside_cell
		var move_res: Dictionary = main.player.try_move(step_dir, true)
		check(move_res.get("ok", false), "Player should step from outside threshold into the unexplored room")
		check(
			main.room_controller.get_state(room_idx) != RoomControllerScript.State.UNVISITED,
			"Entering the room must mark it explored"
		)
		check(
			main.dungeon_renderer.is_cell_visible_in_fog(enemy_cell),
			"Enemy cell must be visible in Fog of War after entering the room"
		)
		var locked_after_entry: Node = main.player.get_locked_target()
		check(
			locked_after_entry != null,
			"Player should lock onto enemy once the room is explored and LOS is clear"
		)
		check(
			main.player.has_lock_on_reticle(),
			"Lock-on reticle should activate once the room is explored"
		)
		if locked_after_entry != null:
			# In this fixture the enlarged Boss exposes its upper-left edge to the doorway.
			var expected_cell: Vector2i = locked_after_entry.get_cell()
			if locked_after_entry is Boss:
				expected_cell += Vector2i(-1, -2)
			check_eq(
				main.player.get_lock_on_reticle_cell(),
				expected_cell,
				"Lock-on reticle cell should match the nearest visible target cell"
			)

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_room_grid_fog_hides_lock_on_until_room_entered() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_room_grid_lock_fog/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, Main.DEFAULT_RUN_CONFIG, records_dir)

	var setup_info := _find_unvisited_room_threshold(main)
	check(not setup_info.is_empty(), "Room-grid Seed 42 should provide an unvisited room with doorway LOS to an enemy")
	if not setup_info.is_empty():
		var outside_cell: Vector2i = setup_info["outside_cell"]
		var inside_cell: Vector2i = setup_info["inside_cell"]
		var enemy: Enemy = setup_info["enemy"]

		main.player.set_auto_target_enabled(true)
		main.player.cell = outside_cell
		main.player.position = main.dungeon_grid.cell_center(outside_cell)
		main._on_player_moved(outside_cell)
		main.player.update_aim()

		check(not enemy.is_visible_in_tree(), "Dormant enemy in unvisited room-grid room must stay hidden")
		check(main.player.get_locked_target() == null, "Room-grid Fog of War must prevent lock-on before room entry")
		check(not main.player.has_lock_on_reticle(), "Room-grid lock-on reticle must stay hidden before room entry")

		var move_res: Dictionary = main.player.try_move(inside_cell - outside_cell, true)
		check(move_res.get("ok", false), "Player should enter the room-grid room")
		check(enemy.is_visible_in_tree(), "Entering room-grid room must reveal enemy")
		check(main.player.get_locked_target() != null, "Entering room-grid room must allow lock-on")
		check(main.player.has_lock_on_reticle(), "Entering room-grid room must activate lock-on reticle")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


## Sample the shader's distance fields at a tile center with neutral cloud noise.
func _mist_strength(renderer: DungeonRenderer, cell: Vector2i) -> float:
	var fields := renderer._fog_shade.get_image().get_pixelv(cell)
	var weight: float = renderer._fog_material.get_shader_parameter("reveal_weight")
	return lerpf(smoothstep(14.0, 86.0, fields.r * 128.0),
		smoothstep(14.0, 86.0, fields.g * 128.0), weight) * fields.b


func test_mist_reveals_only_visited_content_and_respects_reduce_shake() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_mist/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, Main.DEFAULT_RUN_CONFIG, records_dir)
	main.set_process(false)
	var renderer := main.dungeon_renderer
	renderer.set_process(false)
	var rc = main.room_controller
	var start_rect: Rect2i = rc.get_room_rect(0).grow(1)
	renderer.set_view(start_rect, false)
	renderer._process(0.3)
	check_eq(_mist_strength(renderer, start_rect.get_center()), 0.0, "start room has a clear interior")
	check(not main.boss.is_visible_in_tree(), "unvisited boss and its bar stay hidden")
	check(not main.hud.get_boss_bar_state()["visible"], "unvisited boss health bar stays hidden")
	for chest in main.treasure_chests:
		check(not chest.is_visible_in_tree(), "unvisited chest stays hidden")
		var rewards = main.room_reward_manager
		var kind: int = rewards.RoomReward.Kind.EQUIPMENT
		check(not rewards.is_drop_visible(chest.cell, kind), "unvisited equipment stays hidden")
		renderer.set_view(Rect2i(Vector2i.ZERO, Vector2i(main.dungeon_grid.width, main.dungeon_grid.height)), true)
		check(not chest.is_visible_in_tree(), "overview must not reveal unvisited chest")
		var initial_mist := _mist_strength(renderer, chest.cell)
		check(initial_mist > 0.0, "unvisited treasure room has mist")
		rc.on_player_moved(chest.cell)
		check(chest.is_visible_in_tree(), "entry reveals the chest")
		check(rewards.is_drop_visible(chest.cell, kind), "entry reveals equipment")
		renderer._process(0.15)
		var halfway := _mist_strength(renderer, chest.cell)
		check(halfway > 0.0 and halfway < initial_mist, "new room mist fades smoothly")
		check_eq(_mist_strength(renderer, start_rect.get_center()), 0.0, "start room stays clear during the fade")
		renderer._process(0.15)
		check_eq(_mist_strength(renderer, chest.cell), 0.0, "clearing completes in 0.3 seconds")
		rc.on_player_moved(start_rect.get_center())
		check(chest.is_visible_in_tree(), "visited chest stays visible after leaving")
		check(rewards.is_drop_visible(chest.cell, kind), "visited equipment stays visible after leaving")
		break
	check(not main.treasure_chests.is_empty(), "seed 42 includes a treasure room")
	var prior_time: float = renderer._fog_time
	renderer._process(0.1)
	check(renderer._fog_time > prior_time, "mist drifts in normal motion mode")
	main.settings_ui.set_reduced_motion_enabled(true, false)
	prior_time = renderer._fog_time
	renderer._process(0.1)
	check_eq(renderer._fog_time, prior_time, "Reduce Shake stops mist drift")
	main.settings_ui.set_reduced_motion_enabled(false, false)
	renderer._process(0.1)
	check(renderer._fog_time > prior_time, "mist resumes without a time jump")
	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_explored_rooms_and_corridors_stay_clear_until_floor_reset() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_mist_memory/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, Main.DEFAULT_RUN_CONFIG, records_dir)
	main.set_process(false)
	var renderer := main.dungeon_renderer
	renderer.set_process(false)
	var rc = main.room_controller
	var start: int = rc.get_current_room()
	var start_rect: Rect2i = rc.get_room_rect(start).grow(1)
	var passage: Rect2i
	var next_room := -1
	for corridor in rc.corridors:
		if start in corridor["rooms"]:
			passage = corridor["rect"]
			next_room = corridor["rooms"][0] if corridor["rooms"][1] == start else corridor["rooms"][1]
			break
	check(next_room >= 0, "start has a connected passage")
	if next_room >= 0:
		var next_rect: Rect2i = rc.get_room_rect(next_room).grow(1)
		var passage_cell := passage.get_center()
		var other_room := -1
		for i in rc.rooms.size():
			if i != start and i != next_room:
				other_room = i
				break
		var other_cell: Vector2i = rc.get_room_rect(other_room).get_center()
		check(_mist_strength(renderer, passage_cell) > 0.0, "unexplored passage has mist")
		rc.on_player_moved(passage_cell)
		check_eq(_mist_strength(renderer, passage_cell), 0.0, "passage clears on entry")
		rc.on_player_moved(start_rect.get_center())
		check_eq(_mist_strength(renderer, passage_cell), 0.0, "passage stays clear even when turning back")
		rc.on_player_moved(next_rect.get_center())
		renderer.set_view(next_rect, false)
		for delta in [0.0, 0.15, 0.15]:
			renderer._process(delta)
			check_eq(_mist_strength(renderer, passage_cell), 0.0, "passage stays clear throughout room entry")
			for y in range(start_rect.position.y, start_rect.end.y):
				for x in range(start_rect.position.x, start_rect.end.x):
					check_eq(_mist_strength(renderer, Vector2i(x, y)), 0.0, "visited room and walls stay clear")
			check(_mist_strength(renderer, other_cell) > 0.0, "unvisited room stays misty")
		check_eq(_mist_strength(renderer, next_rect.get_center()), 0.0, "second room is fully clear")
		check(not renderer.is_cell_visible_in_fog(start_rect.get_center()), "reticle still respects the room view")
		renderer.set_view(Rect2i(Vector2i.ZERO, Vector2i(main.dungeon_grid.width, main.dungeon_grid.height)), true)
		check_eq(_mist_strength(renderer, start_rect.get_center()), 0.0, "overview keeps the start clear")
		check_eq(_mist_strength(renderer, passage_cell), 0.0, "overview keeps the passage clear")
		check(_mist_strength(renderer, other_cell) > 0.0, "overview keeps unvisited rooms misty")
		for corridor in rc.corridors:
			if not next_room in corridor["rooms"] or start in corridor["rooms"]:
				continue
			var joined: Array = corridor["rooms"]
			var destination: int = joined[0] if joined[1] == next_room else joined[1]
			var linked_passage: Vector2i = corridor["rect"].get_center()
			check(_mist_strength(renderer, linked_passage) > 0.0, "unexplored connecting passage stays misty")
			rc.on_player_moved(rc.get_room_rect(destination).get_center())
			check_eq(_mist_strength(renderer, linked_passage), 0.0, "passage clears when both endpoints are visited")
			check_eq(_mist_strength(renderer, next_rect.get_center()), 0.0, "second room stays clear after leaving")
			break
		check(main.run_manager.start_next_floor()["ok"], "next floor starts")
		check(renderer._fog_visited_corridors.is_empty(), "new floor forgets explored passages")
		rc = main.room_controller
		for i in rc.rooms.size():
			var center: Vector2i = rc.get_room_rect(i).get_center()
			if rc.has_visited_room(i):
				check_eq(_mist_strength(renderer, center), 0.0, "new floor start is clear")
			else:
				check(_mist_strength(renderer, center) > 0.0, "new floor resets the other rooms")
		check(main.run_manager.end_run(false, "test fog reset")["ok"], "save the run")
		check(main.replay_last_run()["ok"], "replay starts")
		check(_mist_strength(renderer, next_rect.get_center()) > 0.0, "replay resets visited rooms")
		check(_mist_strength(renderer, passage_cell) > 0.0, "replay resets visited passages")
		main.room_controller.on_player_moved(next_rect.get_center())
		check(main.run_manager.start_new_run(42, Main.DEFAULT_RUN_CONFIG, true)["ok"], "new run starts")
		check(_mist_strength(renderer, next_rect.get_center()) > 0.0, "new run resets visited rooms")
		check(_mist_strength(renderer, passage_cell) > 0.0, "new run resets visited passages")
	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func _setup_visited_target_outside_camera(main: Main) -> Node:
	var lane := _find_unvisited_room_threshold(main)
	check(not lane.is_empty(), "seed 42 has a target in range across a doorway")
	if lane.is_empty():
		return null
	var outside: Vector2i = lane["outside_cell"]
	var target: Node = lane["enemy"]
	main.room_controller.unlock_all_rooms()
	main.player.cell = outside
	main.player.position = main.dungeon_grid.cell_center(outside)
	main.player.set_facing_direction(-PlayerScript.snap_vector_to_8dir(Vector2(target.get_cell() - outside)))
	main.player.set_target_provider(func() -> Array: return [target])
	check(main.player.get_locked_target() == null, "boss unlock alone does not make an unvisited target eligible")
	main.room_controller.on_player_moved(lane["inside_cell"])
	main._on_player_moved(outside)
	# Finish the encounter pan before testing the independent Tab transition.
	if main.camera_director.intro_active:
		main._finish_boss_intro()
	# A room camera can still be showing the previous view during a tween.
	var previous_view := Rect2i(outside, Vector2i.ONE)
	main._focus_rect(previous_view, 0.0)
	main.dungeon_renderer.set_view(previous_view, false)
	main._refresh_player_lock_on()
	check(not main.dungeon_renderer.is_cell_visible_in_fog(target.get_cell()), "room camera hides the target")
	return target


func test_tab_overview_does_not_change_replayed_lock_on_or_shot() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_lock_on_replay/%d" % Time.get_ticks_usec()
	var main: Main = MainScene.instantiate()
	main.records_dir = records_dir
	main.set_process(false)
	tree.root.add_child(main)
	main.player.set_auto_target_enabled(true)

	var shots: Array[Vector2i] = []
	main.player.projectile_fired.connect(func(_shot: Node, direction: Vector2i) -> void: shots.append(direction))
	var target := _setup_visited_target_outside_camera(main)
	if target != null:
		var tab := InputEventKey.new()
		tab.keycode = KEY_TAB
		tab.pressed = true
		main._unhandled_input(tab)
		main._camera_tween.custom_step(0.01)
		check(main.dungeon_renderer.is_cell_visible_in_fog(target.get_cell()), "Tab reveals the target in the overview")
		main.set_tick_input(Vector2i.ZERO, true)
		main.advance_fixed_tick()
		check_eq(main.player.get_locked_target(), target, "live tick locks the visited target")
		check(main.player.has_lock_on_reticle(), "Tab shows the reticle")
		check(main.run_manager.end_run(false, "test replay")["ok"], "save the live inputs")
		var inputs: Array = main.run_manager.last_run["inputs_by_tick"].duplicate(true)
		check(main.replay_last_run()["ok"], "replay the same inputs without Tab")
		var replay_target := _setup_visited_target_outside_camera(main)
		main.advance_fixed_tick()
		check_eq(main.player.get_locked_target(), replay_target, "the same visited target locks without Tab")
		check(not main.player.has_lock_on_reticle(), "the room camera hides the reticle")
		check_eq(main.run_manager.current_run["inputs_by_tick"], inputs, "gameplay inputs are identical")
		check_eq(shots.size(), 2, "one shot fired in live play and one in replay")
		if shots.size() == 2:
			check_eq(shots[1], shots[0], "camera and Tab do not change the shot direction")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)
