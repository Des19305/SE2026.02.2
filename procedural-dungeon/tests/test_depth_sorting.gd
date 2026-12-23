extends "res://tests/test_case.gd"
## Depth sorting & occlusion fade for pillars and crates (Issue #130).

const MainScene := preload("res://main.tscn")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const RendererScript := preload("res://scenes/dungeon/dungeon_renderer.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const BossScript := preload("res://scenes/enemies/boss.gd")
const TreasureChestScript := preload("res://scripts/rooms/treasure_chest.gd")
const RoomObstacles := preload("res://scripts/rooms/room_obstacles.gd")
const RoomRewardManagerScript := preload("res://scripts/loot/room_reward_manager.gd")
const RoomReward := preload("res://scripts/loot/room_reward.gd")


func _open_grid(w: int = 15, h: int = 15) -> DungeonGrid:
	var tiles := []
	for y in h:
		var row := []
		for x in w:
			row.append(0 if x == 0 or y == 0 or x == w - 1 or y == h - 1 else 1)
		tiles.append(row)
	return GridScript.from_dungeon({
		"ok": true,
		"width": w,
		"height": h,
		"tiles": tiles,
		"start_cell": Vector2i(2, 2),
	})["grid"]


func _make_renderer_with_obstacles(grid: DungeonGrid, entries: Array) -> DungeonRenderer:
	for entry in entries:
		grid.set_cell_solid(entry["cell"], true)
	var renderer := RendererScript.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(renderer)
	renderer.setup(grid, null, entries)
	return renderer


func _cleanup_node(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(path)


func test_renderer_splits_obstacles_into_y_sorted_nodes() -> void:
	var grid := _open_grid()
	var pillar_cell := Vector2i(5, 6)
	var crate_cell := Vector2i(8, 4)
	var renderer := _make_renderer_with_obstacles(grid, [
		{"cell": pillar_cell, "kind": RoomObstacles.Kind.PILLAR, "room": 0, "hits": 0, "loot": {}},
		{"cell": crate_cell, "kind": RoomObstacles.Kind.CRATE, "room": 0, "hits": RoomObstacles.CRATE_HITS, "loot": {}},
	])
	await (Engine.get_main_loop() as SceneTree).process_frame

	check(renderer.y_sort_enabled, "DungeonRenderer enables y_sort_enabled")
	check(renderer._obstacles_layer != null and renderer._obstacles_layer.y_sort_enabled,
		"Obstacles layer enables y_sort_enabled")
	check(renderer._terrain.show_behind_parent, "Terrain remains behind parent")
	check_eq(renderer._fog.z_index, 10, "RoomFog remains above entities and obstacles")

	var nodes := renderer.get_obstacle_nodes()
	check_eq(nodes.size(), 2, "Renderer creates one dedicated node per unbroken obstacle")
	var pillar_node := renderer.get_obstacle_node_at(pillar_cell)
	var crate_node := renderer.get_obstacle_node_at(crate_cell)
	check(pillar_node != null and crate_node != null, "Obstacle nodes are indexed by cell")
	if pillar_node != null and crate_node != null:
		check_eq(pillar_node.position.y, float((pillar_cell.y + 1) * RendererScript.TILE),
			"Pillar Y uses cell bottom/foot Y")
		check_eq(crate_node.position.y, float((crate_cell.y + 1) * RendererScript.TILE),
			"Crate Y uses cell bottom/foot Y")
		check(nodes[0] == crate_node and nodes[1] == pillar_node,
			"get_obstacle_nodes sorts top-to-bottom by foot Y")

	await _cleanup_node(renderer)


func test_obstacles_sort_relative_to_entities_by_foot_y() -> void:
	var grid := _open_grid()
	var pillar_cell := Vector2i(5, 6)
	var crate_cell := Vector2i(9, 6)
	var renderer := _make_renderer_with_obstacles(grid, [
		{"cell": pillar_cell, "kind": RoomObstacles.Kind.PILLAR, "room": 0, "hits": 0, "loot": {}},
		{"cell": crate_cell, "kind": RoomObstacles.Kind.CRATE, "room": 0, "hits": RoomObstacles.CRATE_HITS, "loot": {}},
	])

	var player := PlayerScript.new()
	renderer.add_child(player)
	player.setup(grid)

	var enemy := EnemyScript.new()
	renderer.add_child(enemy)
	enemy.setup(grid, Vector2i(5, 4), 30)

	var boss := BossScript.new()
	renderer.add_child(boss)
	boss.setup(grid, Vector2i(9, 4), 100)

	var chest := TreasureChestScript.new()
	renderer.add_child(chest)
	chest.setup(0, Vector2i(5, 7), 42, renderer.tileset)

	var rewards := RoomRewardManagerScript.new()
	renderer.add_child(rewards)
	rewards.setup(42, null, grid, player)
	rewards.drop_loot(Vector2i(5, 4), {"kind": RoomReward.Kind.COIN, "amount": 1})
	rewards.drop_loot(Vector2i(9, 7), {"kind": RoomReward.Kind.HEART, "amount": 1})
	await (Engine.get_main_loop() as SceneTree).process_frame

	var pillar := renderer.get_obstacle_node_at(pillar_cell)
	var crate := renderer.get_obstacle_node_at(crate_cell)
	check(rewards.y_sort_enabled, "RoomRewardManager enables y_sort_enabled for drops")

	# Entities behind pillar (row 4 or 5) have smaller Y than pillar foot (row 6 bottom).
	player.cell = Vector2i(5, 5)
	player.position = grid.cell_center(player.cell)
	check(player.position.y < pillar.position.y, "Player behind pillar sorts before pillar")
	check(enemy.position.y < pillar.position.y, "Enemy behind pillar sorts before pillar")
	check(boss.position.y < crate.position.y, "Boss behind crate sorts before crate")

	# Entities in front of pillar/crate (row 7) have greater Y than obstacle foot.
	player.cell = Vector2i(5, 7)
	player.position = grid.cell_center(player.cell)
	check(player.position.y > pillar.position.y, "Player in front of pillar sorts after pillar")
	check(chest.position.y > pillar.position.y, "Chest in front of pillar sorts after pillar")

	var drop_nodes := rewards.get_drop_nodes()
	check_eq(drop_nodes.size(), 2, "Two DropVisual child nodes created")
	if drop_nodes.size() == 2:
		check(drop_nodes[0].position.y < pillar.position.y, "Drop behind pillar sorts before pillar")
		check(drop_nodes[1].position.y > crate.position.y, "Drop in front of crate sorts after crate")

	await _cleanup_node(renderer)


func test_pillar_fades_when_any_entity_type_is_occluded_and_restores_when_clear() -> void:
	var grid := _open_grid()
	var pillar_cell := Vector2i(5, 6)
	var renderer := _make_renderer_with_obstacles(grid, [
		{"cell": pillar_cell, "kind": RoomObstacles.Kind.PILLAR, "room": 0, "hits": 0, "loot": {}},
	])
	var pillar := renderer.get_obstacle_node_at(pillar_cell)
	await (Engine.get_main_loop() as SceneTree).process_frame
	check_eq(pillar.modulate.a, 1.0, "Unoccluded pillar starts at full opacity")

	# 1. Player behind (1 row and 2 rows north) -> 0.5, in front or beside -> 1.0.
	var player := PlayerScript.new()
	renderer.add_child(player)
	player.setup(grid)
	for behind_cell in [Vector2i(5, 5), Vector2i(5, 4)]:
		player.cell = behind_cell
		player.position = grid.cell_center(behind_cell)
		renderer.update_obstacle_occlusion()
		check_eq(pillar.modulate.a, 0.5, "Player at %s behind pillar triggers 0.5 alpha" % behind_cell)

	player.cell = Vector2i(5, 7)
	player.position = grid.cell_center(player.cell)
	renderer.update_obstacle_occlusion()
	check_eq(pillar.modulate.a, 1.0, "Player standing in front restores alpha to 1.0")

	player.cell = Vector2i(6, 5)
	player.position = grid.cell_center(player.cell)
	renderer.update_obstacle_occlusion()
	check_eq(pillar.modulate.a, 1.0, "Player standing beside pillar keeps alpha at 1.0")
	player.visible = false

	# 2. Enemy behind -> 0.5; hidden or dead -> 1.0.
	var enemy := EnemyScript.new()
	renderer.add_child(enemy)
	enemy.setup(grid, Vector2i(5, 5), 30)
	renderer.update_obstacle_occlusion()
	check_eq(pillar.modulate.a, 0.5, "Living visible enemy behind pillar triggers 0.5 alpha")
	enemy.hide()
	renderer.update_obstacle_occlusion()
	check_eq(pillar.modulate.a, 1.0, "Hidden enemy does not occlude pillar")
	enemy.show()
	enemy.take_damage(999, player)
	renderer.update_obstacle_occlusion()
	check_eq(pillar.modulate.a, 1.0, "Dead enemy does not occlude pillar")

	# 3. Boss behind -> 0.5; in front -> 1.0.
	var boss := BossScript.new()
	renderer.add_child(boss)
	boss.setup(grid, Vector2i(5, 4), 200)
	renderer.update_obstacle_occlusion()
	check_eq(pillar.modulate.a, 0.5, "Boss behind pillar triggers 0.5 alpha")
	boss.cell = Vector2i(5, 7)
	boss.position = grid.cell_center(boss.cell)
	renderer.update_obstacle_occlusion()
	check_eq(pillar.modulate.a, 1.0, "Boss in front restores alpha to 1.0")

	# 4. Chest behind -> 0.5; in front -> 1.0.
	var chest := TreasureChestScript.new()
	renderer.add_child(chest)
	chest.setup(0, Vector2i(5, 5), 42, renderer.tileset)
	renderer.update_obstacle_occlusion()
	check_eq(pillar.modulate.a, 0.5, "Chest behind pillar triggers 0.5 alpha")
	chest.setup(0, Vector2i(5, 7), 42, renderer.tileset)
	renderer.update_obstacle_occlusion()
	check_eq(pillar.modulate.a, 1.0, "Chest in front restores alpha to 1.0")

	# 5. Drop behind -> 0.5; hidden fog potion -> 1.0; collected -> 1.0.
	var rewards := RoomRewardManagerScript.new()
	renderer.add_child(rewards)
	var fog_state := {"visible": false}
	rewards.is_cell_visible = func(_c: Vector2i) -> bool: return fog_state["visible"]
	rewards.setup(42, null, grid, player)
	rewards.drop_loot(Vector2i(5, 5), {"kind": RoomReward.Kind.POTION, "amount": 1})
	renderer.update_obstacle_occlusion()
	check_eq(pillar.modulate.a, 1.0, "Fog-hidden potion behind pillar does not fade pillar")
	fog_state["visible"] = true
	renderer.update_obstacle_occlusion()
	check_eq(pillar.modulate.a, 0.5, "Visible drop behind pillar triggers 0.5 alpha")
	rewards._drops.erase(Vector2i(5, 5))
	renderer.update_obstacle_occlusion()
	check_eq(pillar.modulate.a, 1.0, "Removing drop restores alpha to 1.0")

	await _cleanup_node(renderer)


func test_crate_occlusion_and_break_restore_opacity() -> void:
	var grid := _open_grid()
	var crate_cell := Vector2i(6, 6)
	var entry := {
		"cell": crate_cell,
		"kind": RoomObstacles.Kind.CRATE,
		"room": 0,
		"hits": RoomObstacles.CRATE_HITS,
		"loot": {},
	}
	var renderer := _make_renderer_with_obstacles(grid, [entry])
	var crate := renderer.get_obstacle_node_at(crate_cell)

	var player := PlayerScript.new()
	renderer.add_child(player)
	player.setup(grid)

	# Standing 1 tile north of a 1-tile crate is visually above it, not occluded.
	player.cell = Vector2i(6, 5)
	player.position = grid.cell_center(player.cell)
	renderer.update_obstacle_occlusion()
	check_eq(crate.modulate.a, 1.0, "Entity clearly above 1-tile crate does not fade crate")

	# Positioned behind crate's visual bounds with y < foot_y triggers fade.
	player.position = Vector2(
		(float(crate_cell.x) + 0.5) * RendererScript.TILE,
		(float(crate_cell.y) + 0.4) * RendererScript.TILE
	)
	renderer.update_obstacle_occlusion()
	check_eq(crate.modulate.a, 0.5, "Entity occluded behind crate triggers 0.5 alpha")

	# Moving in front restores opacity.
	player.position = Vector2(
		(float(crate_cell.x) + 0.5) * RendererScript.TILE,
		(float(crate_cell.y) + 1.5) * RendererScript.TILE
	)
	renderer.update_obstacle_occlusion()
	check_eq(crate.modulate.a, 1.0, "Entity moving in front of crate restores alpha to 1.0")

	# Breaking crate hides the node and resets alpha.
	player.position = Vector2(
		(float(crate_cell.x) + 0.5) * RendererScript.TILE,
		(float(crate_cell.y) + 0.4) * RendererScript.TILE
	)
	renderer.update_obstacle_occlusion()
	check_eq(crate.modulate.a, 0.5, "Occluded again before break")
	entry["broken"] = true
	renderer.refresh_obstacles()
	check(not crate.visible, "Broken crate node becomes invisible")
	check_eq(crate.modulate.a, 1.0, "Broken crate resets alpha to 1.0")

	await _cleanup_node(renderer)


func test_main_integration_y_sort_and_pillar_occlusion() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_depth_sorting/%d" % Time.get_ticks_usec()
	Main.queue_start_seed(42)
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = records_dir
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	var renderer := main.dungeon_renderer
	check(renderer.y_sort_enabled, "Main's DungeonRenderer has y_sort_enabled")
	check_eq(renderer.get_obstacle_nodes().size(), main.room_obstacles.size(),
		"Every obstacle in Main has a dedicated Y-sorted node")

	var start_room: int = main.room_controller.get_current_room()
	var pillar_cell := Vector2i(-1, -1)
	var crate_cell := Vector2i(-1, -1)
	for entry in main.room_obstacles:
		if entry["kind"] == RoomObstacles.Kind.PILLAR and pillar_cell.x < 0:
			pillar_cell = entry["cell"]
		if entry["kind"] == RoomObstacles.Kind.CRATE and not entry["loot"].is_empty() and crate_cell.x < 0 \
				and main.room_controller.room_at(entry["cell"]) != start_room:
			crate_cell = entry["cell"]
	check(pillar_cell.x >= 0 and crate_cell.x >= 0, "Seed 42 has both pillar and loot crate")

	if pillar_cell.x >= 0:
		var pillar_node := renderer.get_obstacle_node_at(pillar_cell)
		main.player.cell = pillar_cell + Vector2i.UP
		main.player.position = main.dungeon_grid.cell_center(main.player.cell)
		await tree.process_frame
		check(main.player.position.y < pillar_node.position.y,
			"Player behind pillar has smaller Y than pillar foot")
		check_eq(pillar_node.modulate.a, 0.5,
			"Main _process fades pillar to 0.5 when player stands behind it")

		main.player.cell = pillar_cell + Vector2i.DOWN
		main.player.position = main.dungeon_grid.cell_center(main.player.cell)
		await tree.process_frame
		check(main.player.position.y > pillar_node.position.y,
			"Player in front of pillar has greater Y than pillar foot")
		check_eq(pillar_node.modulate.a, 1.0,
			"Main _process restores pillar alpha to 1.0 when player steps in front")

	if crate_cell.x >= 0:
		var crate_node := renderer.get_obstacle_node_at(crate_cell)
		check(crate_node.visible, "Intact crate node is visible")
		main.damage_obstacle(crate_cell)
		main.damage_obstacle(crate_cell)
		await tree.process_frame
		check(not crate_node.visible, "Breaking crate in Main hides its obstacle node")
		check(main.room_reward_manager.get_drop_nodes().is_empty(),
			"Loot from an unvisited room stays hidden under mist")
		main.room_controller.on_player_moved(crate_cell)
		check(not main.room_reward_manager.get_drop_nodes().is_empty(),
			"Loot dropped from broken crate gets a Y-sorted DropVisual node")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)
