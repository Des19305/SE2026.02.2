extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const L10nScript := preload("res://scripts/localization/l10n.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const TICK := Main.FIXED_TICK_SECONDS
const CONFIG := {
	"layout": "room_grid", "grid_cols": 3, "grid_rows": 3,
	"room_width": 13, "room_height": 9, "min_rooms": 4, "max_rooms": 4,
	"min_boss_distance": 1, "corridor_length": 2, "corridor_width": 3,
	"floors": 2,
}
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const MOVE_KEYS := [KEY_D, KEY_A, KEY_S, KEY_W]

var main: Main
var records_dir: String
var previous_locale: String


func before_each() -> void:
	previous_locale = L10nScript.get_locale()
	records_dir = "user://test_game_feel/%d" % Time.get_ticks_usec()
	main = MainScene.instantiate()
	main.auto_start_run = false
	main.records_dir = records_dir
	main.settings_path = ""
	main.set_process(false)
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.sound_manager.toggle_mute()
	_start(PlayerCharacters.WARRIOR)


func after_each() -> void:
	L10nScript.set_locale(previous_locale, false)
	Input.action_release("attack")
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.free()
	_remove_dir(records_dir)


func _start(character: String) -> void:
	if not main.run_manager.current_run.is_empty():
		check(main.run_manager.abandon_run()["ok"], "previous test run abandoned")
	check(main.start_run(42, PlayerCharacters.with_character(CONFIG, character))["ok"], "test run starts")
	main._cancel_camera_tween()
	main._camera_follow = true
	main.camera_director.snap_follow(main._camera_player_center(), main.get_follow_zoom())


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)


func _tap_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	main._unhandled_input(event)
	event.pressed = false
	main._unhandled_input(event)


func _tap_move(direction: Vector2i) -> void:
	_tap_key(MOVE_KEYS[DIRECTIONS.find(direction)])


func _tap_dash() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	main._unhandled_input(event)
	event.pressed = false
	main._unhandled_input(event)


func _clear_direction(distance: int = 1) -> Vector2i:
	for direction: Vector2i in DIRECTIONS:
		var clear := true
		for step in range(1, distance + 1):
			var at := main.player.cell + direction * step
			if not main.player.is_cell_passable(at) or main.room_controller.room_at(at) != main.room_controller.room_at(main.player.cell):
				clear = false
				break
		if clear:
			return direction
	check(false, "fixture provides a clear direction")
	return Vector2i.RIGHT


func _recorded(tick: int) -> Dictionary:
	return main.run_manager.current_run["inputs_by_tick"][tick]


func test_short_movement_press_is_recorded_once() -> void:
	var start := main.player.cell
	var direction := _clear_direction()
	_tap_move(direction)
	main.advance_fixed_tick()
	check_eq(main.player.cell, start + direction, "tap between ticks moves once")
	check_eq(_recorded(0)["move"], {"x": direction.x, "y": direction.y}, "tap is recorded")
	main.advance_fixed_ticks(16)
	check_eq(main.player.cell, start + direction, "released key does not keep moving")
	check_eq(_recorded(1)["move"], {"x": 0, "y": 0}, "pending direction is consumed")
	_tap_move(-direction)
	main.advance_fixed_tick()
	check_eq(main.player.cell, start, "next tap can change direction")

	main.advance_fixed_ticks(8)
	direction = _clear_direction(2)
	var key := InputEventKey.new()
	key.physical_keycode = MOVE_KEYS[DIRECTIONS.find(direction)]
	key.keycode = key.physical_keycode
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	main.advance_fixed_ticks(9)
	var release := key.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	check_eq(main.player.cell, start + direction * 2, "held physical key repeats at the normal step interval")
	main.advance_fixed_ticks(16)
	check_eq(main.player.cell, start + direction * 2, "releasing the held key stops movement")


func _queue_blocked_actions() -> void:
	main.player._attack_cooldown = 4.0 * TICK
	main.player._dash_cooldown_ticks_remaining = 4
	_tap_key(KEY_J)
	_tap_dash()
	main.advance_fixed_tick()
	_tap_move(_clear_direction())
	check(main._melee_buffer_ticks > 0 and main._dash_buffer_ticks > 0, "fixture has pending actions")
	check(main._movement_pressed_pending != Vector2i.ZERO, "fixture has pending movement")


func _check_buffers_empty(message: String) -> void:
	check_eq(main._movement_pressed_pending, Vector2i.ZERO, message + " movement")
	check_eq(main._melee_buffer_ticks, 0, message + " melee")
	check_eq(main._dash_buffer_ticks, 0, message + " dash")
	check(not main._attack_pressed_pending and not main._dash_pressed_pending, message + " edges")


func test_pause_inventory_focus_room_floor_death_and_new_run_clear_pending_inputs() -> void:
	_queue_blocked_actions()
	check(main.open_pause_menu(), "open pause")
	_check_buffers_empty("pause clears")
	main.close_pause_menu()
	_queue_blocked_actions()
	check(main.inventory_ui.open_inventory(), "open inventory")
	_check_buffers_empty("inventory clears")
	main.inventory_ui.close_inventory()
	_queue_blocked_actions()
	main.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check_buffers_empty("focus loss clears")
	_queue_blocked_actions()
	var start := main.player.cell
	var room := main.room_types.find(RoomTypes.Type.BOSS)
	var center: Vector2i = main.room_controller.get_room_rect(room).get_center()
	main.player.cell = center
	main.player.position = main.dungeon_grid.cell_center(center)
	main.player.moved.emit(center)
	_check_buffers_empty("room entry clears")
	main._finish_boss_intro()
	main.player.cell = start
	main.player.position = main.dungeon_grid.cell_center(start)
	main.boss.take_damage(main.boss.get_current_hp(), main.player)
	_queue_blocked_actions()
	var next_floor := main.descend_stairs()
	check(next_floor["ok"], "floor transition: %s" % next_floor["error"])
	_check_buffers_empty("floor transition clears")
	_queue_blocked_actions()
	main.player.take_damage(main.player.get_current_hp())
	_check_buffers_empty("death clears")
	_start(PlayerCharacters.WARRIOR)
	_queue_blocked_actions()
	_start(PlayerCharacters.WARRIOR)
	_check_buffers_empty("new run clears")


func test_walk_duration_matches_actual_ticks_for_normal_slow_and_boosted_steps() -> void:
	for multiplier in [1.0, 0.5, 1.2, 1.5]:
		_start(PlayerCharacters.WARRIOR)
		var direction := _clear_direction(2)
		var player := main.player
		if multiplier < 1.0:
			player.set_movement_speed_multiplier("test", multiplier)
		elif multiplier > 1.0:
			player.apply_speed_boost(multiplier, 120)
		var start := player.cell
		main.set_tick_input(direction)
		main.advance_fixed_tick()
		var duration := player._visual_move_duration
		var ticks := 0
		while player.cell == start + direction and ticks < 60:
			player._update_visual_move(TICK)
			main.advance_fixed_tick()
			ticks += 1
		check_eq(player.cell, start + direction * 2, "second step at multiplier %s" % multiplier)
		check(is_equal_approx(duration, ticks * TICK), "interpolation matches %d actual ticks at %s" % [ticks, multiplier])
		check(player._visual_move_from.is_equal_approx(main.dungeon_grid.cell_center(start + direction)),
			"next step starts from the completed previous cell")
		var anim_before := player._anim_time
		main.advance_fixed_tick()
		check_eq(player._anim_time, anim_before, "fixed ticks do not advance animation time")
		player.advance_visual_frame(TICK, TICK)
		check(is_equal_approx(player._anim_time, anim_before + TICK), "animation advances once per frame")


func test_walk_progresses_continuously_at_30_60_and_144_fps() -> void:
	var all_directions := DIRECTIONS + [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
	for fps in [30.0, 60.0, 144.0]:
		_start(PlayerCharacters.WARRIOR)
		var rect: Rect2i = main.room_controller.get_room_rect(main.room_controller.room_at(main.player.cell))
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				main.dungeon_grid.set_cell_solid(Vector2i(x, y), false)
		var frame_delta: float = 1.0 / fps
		for direction: Vector2i in all_directions:
			main.player.setup(main.dungeon_grid)
			main._tick_accumulator = 0.0
			var origin := main.player.position
			main.set_tick_input(direction)
			var previous := 0.0
			for frame in range(int(fps * 0.32)):
				main._process(frame_delta)
				var progress := (main.player._visual_world_position - origin).dot(Vector2(direction).normalized())
				var distance := Vector2(direction).length() * DungeonGrid.CELL_SIZE
				var expected := maxf((frame + 1) * frame_delta - TICK, 0.0) / (8 * TICK) * distance
				check(absf(progress - expected) < 0.02, "constant step speed at %s FPS, direction %s, frame %d" % [fps, direction, frame])
				check(progress >= previous, "visual path never reverses")
				previous = progress


func test_camera_follows_updated_sprite_and_crosshair_tracks_scrolled_canvas() -> void:
	var direction := _clear_direction()
	var director := main.camera_director
	main.player.set_live_mouse_aim_enabled(false)
	var before := main.dungeon_camera.position
	main.set_tick_input(direction)
	var delta := TICK * 1.5
	main._process(delta)
	var target := main.get_follow_camera_target()
	var expected := before.lerp(target, 1.0 - exp(-16.0 * delta))
	check(main.dungeon_camera.position.is_equal_approx(expected), "camera follows this frame's new sprite position")
	var camera := main.dungeon_camera
	main.player.set_live_mouse_aim_enabled(true)
	main.player.set_explicit_aim_vector(Vector2.RIGHT)
	director.room_size = Vector2i(19, 14)
	director.shake.add_impact(Vector2.RIGHT, 0.8)
	main._process(TICK * 0.25)
	check(camera.zoom.x != 0.0 and camera.offset != Vector2.ZERO, "camera is zooming and shaking")
	check(main.player.get_crosshair_node().global_position.is_equal_approx(main.player.get_global_mouse_position()),
		"crosshair uses the current canvas even without new mouse input")


func test_successful_attack_plays_once_and_combo_finisher_has_own_sound() -> void:
	_start(PlayerCharacters.RANGER)
	var player := main.player
	var sound = main.sound_manager
	sound.history.clear()
	check(player.fire_projectile()["ok"], "single shot succeeds")
	check_eq(sound.history.count("shoot"), 1, "single shot plays once")
	check(not player.fire_projectile()["ok"], "cooldown rejects repeated shot")
	check_eq(sound.history.count("shoot"), 1, "failed shot is silent")
	player.add_run_boon("projectile_count", 2)
	player._attack_cooldown = 0.0
	var multi: Dictionary = player.fire_projectile()
	check_eq(multi["projectiles"].size(), 3, "three projectiles spawned")
	check_eq(sound.history.count("shoot"), 2, "three projectiles share one launch sound")
	_start(PlayerCharacters.WARRIOR)
	sound.history.clear()
	for _i in range(3):
		player._attack_cooldown = 0.0
		check(player.swing_melee()["ok"], "combo swing succeeds")
	check_eq(sound.history, ["slash", "slash", "slash_finisher"], "third swing has a distinct sound")
	for voice in sound._players:
		check(not voice.playing, "muted attacks never start audio voices")
	sound.toggle_mute()
	player._attack_cooldown = 0.0
	check(player.swing_melee()["ok"], "attack after unmute succeeds")
	check_eq(sound._players.filter(func(voice: AudioStreamPlayer) -> bool: return voice.playing).size(),
		1, "unmuted attack starts exactly one voice")


func test_room_notices_on_successful_waves_clear_and_locale_change() -> void:
	var label: Label = main.hud.get_node("RoomStatusLabel")
	check(not label.visible, "peaceful start has no notice")
	check_eq(label.mouse_filter, Control.MOUSE_FILTER_IGNORE, "notice cannot intercept mouse")
	var room := main.room_types.find(RoomTypes.Type.COMBAT)
	check(room >= 0, "fixture has a combat room")
	if room < 0:
		return
	var rect: Rect2i = main.room_controller.get_room_rect(room)
	var center := rect.get_center()
	var blocked: Array[Vector2i] = []
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var at := Vector2i(x, y)
			if at != center and main.dungeon_grid.is_walkable(at):
				main.dungeon_grid.set_cell_solid(at, true)
				blocked.append(at)
	main.player.cell = center
	main.player.position = main.dungeon_grid.cell_center(center)
	main.player.moved.emit(center)
	check(not label.visible, "failed spawn is silent")
	for at in blocked:
		main.dungeon_grid.set_cell_solid(at, false)
	main._retry_pending_room_waves()
	L10nScript.set_locale("vi", false)
	check_eq(label.text, "Đợt 1/%d" % Main.ROOM_WAVE_COUNT, "successful retry shows first wave")
	main.hud._process(0.7)
	main._start_room_wave(room)
	main.hud._process(0.11)
	check(not label.visible, "wave expires after 0.8s and re-entry does not restart it")
	var first_wave: Array = main._enemies_by_room.get(room, []).duplicate()
	check(not first_wave.is_empty(), "first wave exists")
	for at in blocked:
		main.dungeon_grid.set_cell_solid(at, true)
	for enemy in first_wave:
		main._on_combat_target_died(main.player, enemy.cell, enemy)
	check(not label.visible, "failed second wave does not announce or clear")
	for at in blocked:
		main.dungeon_grid.set_cell_solid(at, false)
	main._retry_pending_room_waves()
	check_eq(label.text, "Đợt %d/%d" % [Main.ROOM_WAVE_COUNT, Main.ROOM_WAVE_COUNT], "next wave announced")
	L10nScript.set_locale("en", false)
	check_eq(label.text, "Wave %d/%d" % [Main.ROOM_WAVE_COUNT, Main.ROOM_WAVE_COUNT], "active notice translates")
	var second_wave: Array = main._enemies_by_room.get(room, []).duplicate()
	check(not second_wave.is_empty(), "second wave exists")
	for enemy in second_wave:
		main._on_combat_target_died(main.player, enemy.cell, enemy)
	check_eq(label.text, "Room cleared", "final wave announces clear")
	L10nScript.set_locale("vi", false)
	check_eq(label.text, "Đã dọn sạch", "clear notice translates")
	main.hud._process(0.89)
	check(label.visible, "clear notice remains before 0.9s")
	main.hud._process(0.02)
	check(not label.visible, "clear notice expires")
	var boss_room := main.room_types.find(RoomTypes.Type.BOSS)
	main.player.cell = main.room_controller.get_room_rect(boss_room).get_center()
	main.player.position = main.dungeon_grid.cell_center(main.player.cell)
	main.player.moved.emit(main.player.cell)
	check(not label.visible, "boss entry does not announce waves")


func test_action_buffer_expires_and_survives_hitstop_with_dash_priority() -> void:
	var player := main.player
	var direction := _clear_direction(3)
	player.set_facing_direction(direction)
	player._attack_cooldown = 7.5 * TICK
	player._dash_cooldown_ticks_remaining = 7
	_tap_key(KEY_J)
	_tap_dash()
	main.advance_fixed_ticks(5)
	main.hitstop_controller.trigger_ticks(3)
	main.advance_fixed_ticks(3)
	check_eq(main._dash_buffer_ticks, 3, "hitstop preserves pending dash lifetime")
	check_eq(main._melee_buffer_ticks, 3, "hitstop preserves pending swing lifetime")
	main.advance_fixed_tick()
	check(not _recorded(8)["dash"] and not _recorded(8)["attack"], "still cooling down")
	main.advance_fixed_tick()
	check(_recorded(9)["dash"] and not _recorded(9)["attack"], "dash fires first eligible tick")
	check(is_equal_approx(player._visual_move_duration, Player.MOVE_INTERVAL), "dash slide duration is unchanged")
	main.advance_fixed_tick()
	check(_recorded(10)["attack"] and not _recorded(10)["dash"], "melee fires first eligible tick")
	main.advance_fixed_ticks(60)
	check(not _recorded(11)["attack"], "consumed swing does not repeat")
	player._attack_cooldown = 8.5 * TICK
	player._dash_cooldown_ticks_remaining = 9
	_tap_key(KEY_J)
	_tap_dash()
	var start_tick := main.current_tick
	main.advance_fixed_ticks(12)
	for tick in range(start_tick, start_tick + 12):
		check(not _recorded(tick)["attack"] and not _recorded(tick)["dash"], "expired actions never execute")
	_check_buffers_empty("expired")
	player._attack_cooldown = 2.5 * TICK
	main.hitstop_controller.trigger_ticks(2)
	var held_tick := main.current_tick
	Input.action_press("attack")
	main.advance_fixed_tick()
	Input.action_release("attack")
	main.advance_fixed_ticks(4)
	check(_recorded(held_tick + 4)["attack"], "held attack released during hitstop survives until ready")


func test_buffered_warrior_run_replays_identically_from_disk() -> void:
	var direction := _clear_direction(3)
	var dash_ticks: Array[int] = []
	var swing_ticks: Array[int] = []
	main.player.dash_started.connect(func(_d: Vector2i) -> void: dash_ticks.append(main.current_tick))
	main.player.melee_swung.connect(func(_d: Vector2i, _cells: Array[Vector2i], _damage: int, _combo: int) -> void:
		swing_ticks.append(main.current_tick))
	_tap_move(direction)
	_tap_dash()
	_tap_key(KEY_J)
	main.advance_fixed_ticks(24)
	check_eq(dash_ticks, [0], "ready dash has priority")
	check_eq(swing_ticks, [1], "pending swing executes once after dash")
	_tap_key(KEY_J)
	main.advance_fixed_ticks(18)
	check_eq(swing_ticks.size(), 2, "early second swing survives cooldown")
	_tap_move(-direction)
	_tap_dash()
	main.advance_fixed_ticks(15)
	check_eq(dash_ticks, [0, Player.DASH_COOLDOWN_TICKS], "early second dash executes as soon as ready")
	var original := [main.player.cell, main.player.get_current_hp(), main.room_reward_manager.coins,
		main.enemies_defeated, dash_ticks.duplicate(), swing_ticks.duplicate()]
	check(main.run_manager.end_run(false, "buffer replay")["ok"], "save buffered run")
	var record: Dictionary = main.run_manager.last_run.duplicate(true)
	check_eq(record["gameplay_version"], 11, "gameplay version preserved")
	main.run_manager.last_run = {}
	check(main.run_manager.load_last_run()["ok"], "reload completed record from disk")
	check_eq(main.run_manager.last_run, record, "saved buffered commands survive disk round trip")
	dash_ticks.clear()
	swing_ticks.clear()
	check(main.replay_last_run()["ok"], "load the saved record")
	_tap_key(KEY_J)
	_tap_dash()
	_tap_move(direction)
	main.set_tick_input(direction, true, true)
	_check_buffers_empty("replay ignores physical input")
	main.player.set_live_mouse_aim_enabled(true)
	main.player.set_mouse_aim_world_position(main.player.position + Vector2(-300.0, 500.0))
	main._cancel_camera_tween()
	main._camera_follow = true
	var frame_sizes := [1, 3, 2, 4]
	var frame := 0
	while main.current_tick < int(record["tick_count"]):
		var count := mini(frame_sizes[frame % frame_sizes.size()], int(record["tick_count"]) - main.current_tick)
		main._process(count * TICK)
		frame += 1
	check_eq([main.player.cell, main.player.get_current_hp(), main.room_reward_manager.coins,
		main.enemies_defeated, dash_ticks, swing_ticks], original, "recorded commands replay with the same results")
	var expected_cursor := main.player.position + main.player.get_last_tick_aim_vector().normalized() * (DungeonGrid.CELL_SIZE * 2.5)
	check(main.player.get_crosshair_node().global_position.is_equal_approx(expected_cursor), "replay cursor follows recorded aim")
	check_eq(main.run_manager.current_run["inputs_by_tick"], record["inputs_by_tick"], "recorded timeline stays identical")


func test_ranger_attack_does_not_use_melee_buffer() -> void:
	_start(PlayerCharacters.RANGER)
	main.player._attack_cooldown = 3.0 * TICK
	_tap_key(KEY_J)
	main.advance_fixed_ticks(6)
	check(_recorded(0)["attack"], "ranger tap is recorded immediately")
	check_eq(main.sound_manager.history.count("shoot"), 0, "early ranger attack is not queued")
