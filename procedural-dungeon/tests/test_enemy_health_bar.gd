extends "res://tests/test_case.gd"
## Enemy health bar: replaces the HP number, shows only after the enemy lost HP
## and stays hidden under fog of war together with the enemy.

const RoomTypesScript := preload("res://scripts/rooms/room_types.gd")
const RoomControllerScript := preload("res://scripts/rooms/room_controller.gd")
const MainScene := preload("res://main.tscn")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const BossScript := preload("res://scenes/enemies/boss.gd")
const HealthBarScript := preload("res://scripts/visuals/enemy_health_bar.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const RoomGridGeneratorScript := preload("res://scripts/generation/room_grid_generator.gd")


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


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)


# --- Bar maths ---------------------------------------------------------------

func test_fill_width_is_proportional_and_never_hides_a_living_enemy() -> void:
	check_eq(HealthBarScript.fill_width(1.0, 22.0), 22.0, "full health fills the bar")
	check_eq(HealthBarScript.fill_width(0.5, 22.0), 11.0, "half health fills half the bar")
	check_eq(HealthBarScript.fill_width(0.0, 22.0), 0.0, "no health leaves the bar empty")
	check_eq(HealthBarScript.fill_width(0.001, 22.0), 1.0, "a living enemy keeps a one-pixel sliver")
	check_eq(HealthBarScript.fill_width(5.0, 22.0), 22.0, "overfull health is clamped")


func test_fill_color_goes_from_red_to_green() -> void:
	check_eq(HealthBarScript.fill_color(1.0), HealthBarScript.FULL_COLOR, "full health is green")
	check_eq(HealthBarScript.fill_color(0.0), HealthBarScript.LOW_COLOR, "no health is red")
	check_eq(HealthBarScript.fill_color(-1.0), HealthBarScript.LOW_COLOR, "ratio is clamped below")


# --- When the bar shows ------------------------------------------------------

func test_bar_appears_only_after_the_enemy_lost_hp() -> void:
	var enemy := EnemyScript.new()
	enemy.setup(_create_grid(), Vector2i(2, 2), 30)
	check(not enemy.is_health_bar_visible(), "a full-health enemy shows no bar")

	enemy.take_damage(1, null)
	check(enemy.is_health_bar_visible(), "a hurt enemy shows its bar")

	enemy.take_damage(100, null)
	check(not enemy.is_health_bar_visible(), "a defeated enemy shows no bar")
	enemy.free()


func test_uninitialized_enemy_shows_no_bar() -> void:
	var enemy := EnemyScript.new()
	check(not enemy.is_health_bar_visible(), "an enemy without setup shows no bar")
	enemy.free()


func test_boss_never_shows_an_overhead_bar() -> void:
	var boss := BossScript.new()
	boss.setup(_create_grid(), Vector2i(2, 2))
	check(not boss.is_health_bar_visible(), "a full-health boss shows no bar")
	boss.take_damage(10, null)
	check(not boss.is_health_bar_visible(), "a hurt boss still shows no overhead bar; the HUD banner shows its HP")
	boss.free()


func test_bar_is_drawn_by_the_enemy_itself_so_hiding_the_enemy_hides_it() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var enemy := EnemyScript.new()
	enemy.setup(_create_grid(), Vector2i(2, 2), 30)
	tree.root.add_child(enemy)
	await tree.process_frame

	var children_before := enemy.get_child_count()
	enemy.take_damage(5, null)
	check_eq(enemy.get_child_count(), children_before, "the bar must not be a separate node")
	enemy.hide()
	check(not enemy.is_visible_in_tree(), "hiding the enemy hides the bar with it")

	enemy.queue_free()
	await tree.process_frame


# --- Fog of war --------------------------------------------------------------

func test_bar_stays_hidden_under_fog_until_the_room_is_entered() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_health_bar_fog/%d" % Time.get_ticks_usec()
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = records_dir
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame
	main.run_manager.end_run(true, "switch_config")
	main.start_run(321, RoomGridGeneratorScript.DEFAULT_CONFIG)
	await tree.process_frame

	# Combat rooms now spawn their waves on entry, so place a regular enemy in an
	# unvisited combat room directly; registration hides it under fog.
	var room_index := -1
	var enemy: Enemy = null
	var rc = main.room_controller
	for index in rc.rooms.size():
		if rc.room_types[index] != RoomTypesScript.Type.COMBAT \
				or rc.get_state(index) != RoomControllerScript.State.UNVISITED:
			continue
		var room_rect: Rect2i = rc.get_room_rect(index)
		var spawn: Dictionary = main.spawn_enemy(room_rect.position + Vector2i(1, 1))
		if spawn.get("ok", false):
			room_index = index
			enemy = spawn["enemy"]
			break
	check(enemy != null, "room-grid fixture should have a dormant enemy under fog")
	if enemy == null:
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	enemy.take_damage(1, main.player)
	check(enemy.is_health_bar_visible(), "the hurt enemy has a bar to show")
	check(not enemy.is_visible_in_tree(), "its bar stays hidden under fog")

	var rect: Rect2i = main.room_controller.get_room_rect(room_index)
	var center: Vector2i = rect.position + rect.size / 2
	main.player.cell = center
	main.player.position = main.dungeon_grid.cell_center(center)
	main.player.moved.emit(center)
	check(enemy.is_visible_in_tree(), "entering the room reveals the enemy and its bar")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)
