extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RoomController := preload("res://scripts/rooms/room_controller.gd")
const L10n := preload("res://scripts/localization/l10n.gd")
const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
const LockedGate := preload("res://scripts/rendering/locked_gate.gd")

var main: Main
var records_dir: String
var original_size: Vector2i


func _start(seed_value: int = 42) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	original_size = tree.root.size
	records_dir = "user://test_room_status/%d" % Time.get_ticks_usec()
	main = MainScene.instantiate()
	main.auto_start_run = false
	main.records_dir = records_dir
	main.settings_path = ""
	tree.root.add_child(main)
	main.set_process(false)
	await tree.process_frame
	main.sound_manager.set_muted(true)
	check(main.start_run(seed_value, Main.DEFAULT_RUN_CONFIG)["ok"], "start room status run")


func after_each() -> void:
	if is_instance_valid(main):
		var tree := main.get_tree()
		tree.paused = false
		tree.root.size = original_size
		main.queue_free()
		await tree.process_frame
		var dir := DirAccess.open(records_dir)
		if dir != null:
			for file in dir.get_files():
				dir.remove(file)
			DirAccess.remove_absolute(records_dir)


func _enter(room: int) -> void:
	var rect: Rect2i = main.room_controller.get_room_rect(room)
	main.player.cell = rect.get_center()
	main.player.position = main.dungeon_grid.cell_center(main.player.cell)
	main._on_player_moved(main.player.cell)


func _enter_combat() -> int:
	var room := main.room_types.find(RoomTypes.Type.COMBAT)
	check(room >= 0, "fixture has a combat room")
	_enter(room)
	return room


func _spawn_extra(room: int, archetype: Enemy.Archetype = Enemy.Archetype.CRAWLER) -> Enemy:
	var rect: Rect2i = main.room_controller.get_room_rect(room)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			if main.dungeon_grid.is_walkable(cell) and cell != main.player.cell \
					and main._get_attack_target_at_cell(cell) == null:
				var enemy: Enemy = main._spawn_enemy_for_archetype(cell, 20, archetype, room)["enemy"]
				enemy.process_mode = Node.PROCESS_MODE_INHERIT
				return enemy
	check(false, "fixture has room for an extra enemy")
	return null


func _check_gates(renderer: DungeonRenderer, controller: RoomController) -> void:
	var covered: Array[Vector2i] = []
	for gate: LockedGate in renderer._gates.values():
		check(gate.z_index > renderer._terrain.z_index, "gate is above the floor")
		check(gate.z_index < 0, "gate is below actors")
		var step := Vector2i.RIGHT if gate.horizontal else Vector2i.DOWN
		for i in gate.cells.size():
			var cell := gate.cells[i]
			check(not covered.has(cell), "locked cell has exactly one gate")
			covered.append(cell)
			if i > 0:
				check_eq(cell - gate.cells[i - 1], step, "opening is one contiguous run")
		check(not controller.is_cell_locked(gate.cells.front() - step), "gate starts at the opening edge")
		check(not controller.is_cell_locked(gate.cells.back() + step), "gate ends at the opening edge")
	var locked := controller.get_locked_cells()
	covered.sort()
	locked.sort()
	check_eq(covered, locked, "all locked cells covered by gates")


func test_gates_follow_room_locks_and_reduced_motion() -> void:
	await _start()
	var room := _enter_combat()
	var renderer := main.dungeon_renderer
	check(not renderer._gates.is_empty(), "room lock creates gate nodes immediately")
	_check_gates(renderer, main.room_controller)
	for gate: LockedGate in renderer._gates.values():
		gate._process(0.21)
		check_eq(gate._closed_amount, 1.0, "gate drops within 0.2 seconds")
	var gates := renderer._gates.values()
	main.room_controller.unlock_all_rooms()
	check(renderer._gates.is_empty(), "unlocked openings leave the locked gate index")
	for gate: LockedGate in gates:
		gate._process(0.31)
		check(gate.is_queued_for_deletion(), "gate rises and is removed")
	await (Engine.get_main_loop() as SceneTree).process_frame
	for gate in gates:
		check(not is_instance_valid(gate), "no gate remains after rising")
	check_eq(main.room_controller.get_state(room), RoomController.State.CLEARED, "room is clear")
	check(main.start_run_with_seed(4)["ok"], "start another floor")
	renderer.set_reduced_motion(true)
	_enter_combat()
	_check_gates(renderer, main.room_controller)
	for gate: LockedGate in renderer._gates.values():
		check_eq(gate._closed_amount, 1.0, "reduced motion gate starts closed")
	main.room_controller.unlock_all_rooms()
	check(renderer._gates.is_empty(), "reduced motion unlock removes all gates")


func test_legacy_bsp_gate_runs() -> void:
	var dungeon := DungeonGenerator.generate_dungeon(42, {"width": 50, "height": 50,
		"min_rooms": 8, "max_rooms": 12, "min_room_size": 5, "max_room_size": 10})
	var grid: DungeonGrid = DungeonGrid.from_dungeon(dungeon)["grid"]
	var controller := RoomController.new()
	var types := RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(42))
	controller.setup(dungeon, grid, types)
	var renderer := DungeonRenderer.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(renderer)
	renderer.setup(grid, controller)
	var room := types.find(RoomTypes.Type.COMBAT)
	controller.register_enemy(1, room)
	controller.on_player_moved(controller.get_room_rect(room).get_center())
	check(not renderer._gates.is_empty(), "BSP room locks create gates")
	_check_gates(renderer, controller)
	controller.on_enemy_died(1)
	check(renderer._gates.is_empty(), "BSP clear unlocks gates")
	renderer.queue_free()
	await (Engine.get_main_loop() as SceneTree).process_frame


func test_gate_openings_of_different_widths() -> void:
	var tiles: Array = []
	for y in 10:
		var row: Array = []
		for x in 10:
			row.append(1 if x > 0 and y > 0 and x < 9 and y < 9 else 0)
		tiles.append(row)
	var doors: Array = []
	for cell in [Vector2i(3, 2), Vector2i(4, 2), Vector2i(2, 3), Vector2i(2, 4),
			Vector2i(2, 5), Vector2i(2, 6), Vector2i(5, 8)]:
		doors.append({"cell": cell, "rooms": [0]})
	var dungeon := {"ok": true, "width": 10, "height": 10, "tiles": tiles, "start_cell": Vector2i(1, 1),
		"rooms": [{"position": Vector2i(3, 3), "size": Vector2i(5, 5)}], "doors": doors}
	var grid: DungeonGrid = DungeonGrid.from_dungeon(dungeon)["grid"]
	var controller := RoomController.new()
	controller.setup(dungeon, grid, [RoomTypes.Type.COMBAT])
	var renderer := DungeonRenderer.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(renderer)
	renderer.setup(grid, controller)
	controller.register_enemy(1, 0)
	controller.on_player_moved(Vector2i(5, 5))
	_check_gates(renderer, controller)
	var widths: Array[int] = []
	for gate: LockedGate in renderer._gates.values():
		widths.append(gate.cells.size())
	widths.sort()
	check_eq(widths, [1, 2, 4], "one gate per opening with arbitrary widths")
	var gate: LockedGate = renderer._gates[Vector2i(3, 2)]
	gate._process(0.21)
	for cell in gate.cells:
		grid.set_cell_locked(cell, false)
	controller.doors_changed.emit()
	gate._process(0.1)
	for cell in gate.cells:
		grid.set_cell_locked(cell, true)
	controller.doors_changed.emit()
	check_eq(renderer._gates[Vector2i(3, 2)], gate, "relocking an opening reverses its existing gate")
	renderer.queue_free()
	await (Engine.get_main_loop() as SceneTree).process_frame


func test_locked_step_hint_is_rate_limited_and_does_not_record_actions() -> void:
	await _start()
	var room := _enter_combat()
	var door: Vector2i = main.room_controller.room_doors[room][0]
	var from := Vector2i.ZERO
	for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		if main.room_controller.room_at(door - direction) == room and main.dungeon_grid.is_walkable(door - direction):
			from = door - direction
			break
	check(from != Vector2i.ZERO, "door has approach cell")
	main.player.cell = from
	main.player.position = main.dungeon_grid.cell_center(from)
	var tick := main.current_tick
	var inputs: Array = main.run_manager.current_run["inputs_by_tick"].duplicate(true)
	var actions: Array = main.run_manager.current_run["actions"].duplicate(true)
	var sounds: int = main.sound_manager.history.count("door_close")
	check(not main.player.try_move(door - from)["ok"], "locked step refused")
	check_eq(main.player.cell, from, "refusal leaves player in place")
	check_eq(main.hud.get_loot_status(), L10n.t("hud.locked_door"), "locked step shows localized hint")
	check_eq(main.sound_manager.history.count("door_close"), sounds + 1, "locked step plays rattle sound")
	main.hud._process(0.25)
	var timer: float = main.hud._locked_door_hint_timer
	check(not main.player.try_move(door - from)["ok"], "repeat step still refused")
	check_eq(main.hud._locked_door_hint_timer, timer, "repeat step does not reset hint timer")
	check_eq(main.sound_manager.history.count("door_close"), sounds + 1, "repeat step does not repeat sound")
	main.hud.clear_locked_door_hint()
	var perpendicular := Vector2i((door - from).y, (door - from).x)
	check(not main.player.try_move(door - from + perpendicular, true)["ok"], "diagonal side lock refuses step")
	check_eq(main.hud.get_loot_status(), L10n.t("hud.locked_door"), "diagonal lock also shows hint")
	check_eq(main.player.cell, from, "diagonal refusal leaves player in place")
	check_eq(main.current_tick, tick, "notice does not advance timeline")
	check_eq(main.run_manager.current_run["inputs_by_tick"], inputs, "notice adds no tick input")
	check_eq(main.run_manager.current_run["actions"], actions, "notice adds no replay action")
	main.room_controller.unlock_all_rooms()
	check_eq(main.hud.get_loot_status(), "", "room clear removes the hint")


func test_counter_tracks_enemies_and_waves() -> void:
	await _start()
	var room := _enter_combat()
	var counter := main.room_enemy_counter
	check(counter.visible, "counter shown in locked combat room")
	var first_wave: Array = main._enemies_by_room[room].duplicate()
	check_eq(counter.entries.size(), first_wave.size(), "wave one total")
	check_eq(counter.wave, 1, "wave one label")
	var first: Enemy = first_wave[0]
	var id := first.get_instance_id()
	check_eq(counter.entries[id]["region"], Enemy.get_archetype_frames(first.get_archetype())[0], "portrait uses enemy idle frame")
	first.take_damage(999, main.player)
	check(counter.entries[id]["dead"], "killed enemy gets its own dead mark")
	check_eq(counter.killed, 1, "kill counter increments once")
	var extra := _spawn_extra(room)
	var extra_id := extra.get_instance_id()
	check_eq(counter.entries.size(), first_wave.size() + 1, "an added enemy appends a portrait")
	extra.queue_free()
	await (Engine.get_main_loop() as SceneTree).process_frame
	await (Engine.get_main_loop() as SceneTree).process_frame
	check(counter.entries[extra_id]["dead"], "an externally removed enemy is marked")
	check_eq(counter.killed, 2, "removed enemy counted once")
	var exploder := _spawn_extra(room, Enemy.Archetype.EXPLODER)
	var exploder_id := exploder.get_instance_id()
	exploder._explode(null)
	check(counter.entries[exploder_id]["dead"], "self-detonating enemy is marked")
	check_eq(counter.killed, 3, "detonation counted once")
	for enemy in first_wave.slice(1):
		enemy.take_damage(999, main.player)
	check_eq(counter.wave, 2, "second wave replaces the first wave")
	check_eq(counter.killed, 0, "second wave starts at zero kills")
	var second_wave: Array = main._enemies_by_room[room].duplicate()
	check_eq(counter.entries.size(), second_wave.size(), "second wave total")
	for enemy in second_wave:
		enemy.take_damage(999, main.player)
	check(counter.visible and counter._clear_remaining > 0.0, "clear message is shown briefly")
	check_eq(counter._heading(), L10n.t("hud.room_cleared"), "clear message localized")
	counter._process(1.21)
	check(not counter.visible, "clear message expires")
	_enter(main.room_types.find(RoomTypes.Type.BOSS))
	check(not counter.visible, "boss room has no counter")


func test_counter_layout_is_safe_and_caps_portraits() -> void:
	await _start(7)
	var room := _enter_combat()
	var counter := main.room_enemy_counter
	for i in 10:
		_spawn_extra(room)
	var tree := Engine.get_main_loop() as SceneTree
	for viewport_size in [Vector2i(1280, 720), Vector2i(960, 540), Vector2i(640, 360)]:
		tree.root.size = viewport_size
		await tree.process_frame
		await tree.process_frame
		counter._process(0.0)
		check(counter.visible, "counter remains visible at %s" % viewport_size)
		check(counter.shown_portraits <= counter.MAX_PORTRAITS, "portrait count capped")
		check(counter.shown_portraits < counter.entries.size(), "overflow uses a count")
		var rect := counter.get_global_rect()
		check(not rect.intersects(main.hud.get_player_hud_rect()), "counter avoids HUD at %s" % viewport_size)
		check(not rect.intersects(main.minimap.get_global_rect()), "counter avoids minimap at %s" % viewport_size)
		check_eq(counter.mouse_filter, Control.MOUSE_FILTER_IGNORE, "counter ignores mouse")
	check(main.start_run_with_seed(42)["ok"], "new run succeeds")
	check(not counter.visible, "counter reset on new run")
	_enter_combat()
	check(main.run_manager.start_next_floor()["ok"], "advance floor for reset test")
	check(not counter.visible, "floor change hides counter")


func _path_to_combat() -> Array[Vector2i]:
	var start := main.player.cell
	var seen := {start: start}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		var room: int = main.room_controller.room_at(cell)
		if room >= 0 and main.room_types[room] == RoomTypes.Type.COMBAT:
			var path: Array[Vector2i] = []
			while cell != start:
				path.push_front(cell)
				cell = seen[cell]
			return path
		for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = cell + direction
			if not seen.has(next) and main.dungeon_grid.is_walkable(next):
				seen[next] = cell
				queue.append(next)
	return []


func test_counter_reconstructs_during_replay_and_hides_on_run_end() -> void:
	await _start(4)
	var path := _path_to_combat()
	check(not path.is_empty(), "path reaches a combat room")
	for next in path:
		for tick in 60:
			if main.player.cell == next:
				break
			main.set_tick_input(next - main.player.cell)
			main.advance_fixed_tick()
	var counter := main.room_enemy_counter
	check(counter.visible, "live fight shows counter")
	var portraits := counter.entries.values().duplicate(true)
	var tick_count := main.current_tick
	check(main.run_manager.end_run(false, "room status replay test")["ok"], "save live run")
	check(not counter.visible, "run end hides counter")
	check(main.replay_last_run()["ok"], "start replay from disk")
	check(not counter.visible, "replay starts with no fight")
	main.advance_fixed_ticks(tick_count)
	check(counter.visible, "replay shows counter on combat entry")
	check_eq(counter.entries.values(), portraits, "replay rebuilds identical wave portraits and dead marks")
