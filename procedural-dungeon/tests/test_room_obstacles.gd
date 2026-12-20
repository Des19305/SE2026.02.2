extends "res://tests/test_case.gd"
## Room obstacles (pillars, crates): deterministic, never cut off doors or
## floor, block movement and projectiles, crates break and drop loot.

const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RoomObstacles := preload("res://scripts/rooms/room_obstacles.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
const MainScene := preload("res://main.tscn")

const BSP_CONFIG := {
	"width": 40,
	"height": 40,
	"min_rooms": 4,
	"max_rooms": 6,
	"min_room_size": 4,
	"max_room_size": 9,
}


func _build(seed_value: int, config: Dictionary = RoomGridGenerator.DEFAULT_CONFIG) -> Dictionary:
	var dungeon: Dictionary
	if config.get("layout", "") == RoomGridGenerator.LAYOUT:
		dungeon = RoomGridGenerator.generate_dungeon(seed_value, config)
	else:
		dungeon = DungeonGenerator.generate_dungeon(seed_value, config)
	var types := RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(seed_value))
	return {"dungeon": dungeon, "types": types,
		"obstacles": RoomObstacles.build(dungeon, types, RoomObstacles.obstacle_rng(seed_value))}


func _open_grid(w: int, h: int) -> DungeonGrid:
	var tiles := []
	for y in h:
		var row := []
		for x in w:
			row.append(0 if x == 0 or y == 0 or x == w - 1 or y == h - 1 else 1)
		tiles.append(row)
	return GridScript.from_dungeon({"ok": true, "width": w, "height": h, "tiles": tiles,
		"start_cell": Vector2i(1, 1)})["grid"]


## Floor cells (not solid) reachable from [param from] with 4-way steps.
func _reachable(dungeon: Dictionary, solid: Dictionary, from: Vector2i) -> Dictionary:
	var tiles: Array = dungeon["tiles"]
	var seen := {from: true}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= dungeon["width"] or n.y >= dungeon["height"]:
				continue
			if seen.has(n) or solid.has(n) or tiles[n.y][n.x] != 1:
				continue
			seen[n] = true
			queue.append(n)
	return seen


func _floor_count(dungeon: Dictionary) -> int:
	var count := 0
	for row in dungeon["tiles"]:
		for t in row:
			if t == 1:
				count += 1
	return count


func test_same_seed_gives_same_obstacles() -> void:
	check_eq(_build(77)["obstacles"], _build(77)["obstacles"], "obstacles for the same seed")
	check(_build(77)["obstacles"] != _build(78)["obstacles"], "different seeds should differ")


func test_obstacles_do_not_change_dungeon_or_types() -> void:
	var dungeon := RoomGridGenerator.generate_dungeon(9, RoomGridGenerator.DEFAULT_CONFIG)
	var types := RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(9))
	var before := dungeon.duplicate(true)
	RoomObstacles.build(dungeon, types, RoomObstacles.obstacle_rng(9))
	check(dungeon == before, "obstacles must not modify the dungeon")


## Property over many seeds and both layouts: every floor cell that is not an
## obstacle stays reachable from the start (so every door, the boss, the stairs
## and every enemy spawn can be reached), rules hold, and combat rooms get cover.
func test_property_obstacles_never_block_paths() -> void:
	var bad := 0
	var legacy := RoomGridGenerator.DEFAULT_CONFIG.merged({"variable_room_shapes": false}, true)
	var runs: Array = []
	for seed_value in 300:
		runs.append([seed_value, legacy])
	for seed_value in 60:
		runs.append([seed_value, BSP_CONFIG])
	for run in runs:
		var data := _build(run[0], run[1])
		var dungeon: Dictionary = data["dungeon"]
		if not dungeon.get("ok", false):
			continue
		var solid := {}
		var cover := {}
		for entry in data["obstacles"]:
			var cell: Vector2i = entry["cell"]
			var room: Dictionary = dungeon["rooms"][entry["room"]]
			var rect := Rect2i(room["position"], room["size"])
			var ok: bool = dungeon["tiles"][cell.y][cell.x] == 1 and not solid.has(cell) \
				and cell != dungeon["start_cell"] and cell != dungeon.get("boss_cell", Vector2i(-1, -1)) \
				and cell != rect.position + rect.size / 2
			for door in dungeon.get("doors", []):
				if absi(door["cell"].x - cell.x) + absi(door["cell"].y - cell.y) <= 2:
					ok = false
			if not ok:
				bad += 1
				if bad <= 3:
					check(false, "seed %d: bad obstacle at %s" % [run[0], cell])
			solid[cell] = true
			if entry["kind"] == RoomObstacles.Kind.PILLAR:
				cover[entry["room"]] = true
		var reached := _reachable(dungeon, solid, dungeon["start_cell"])
		if reached.size() != _floor_count(dungeon) - solid.size():
			bad += 1
			if bad <= 3:
				check(false, "seed %d (%s): obstacles cut off %d floor cells" % [run[0],
					dungeon.get("layout", "bsp"), _floor_count(dungeon) - solid.size() - reached.size()])
		if run[1] == legacy:
			for i in data["types"].size():
				if data["types"][i] in [RoomTypes.Type.COMBAT, RoomTypes.Type.BOSS] and not cover.has(i):
					bad += 1
					if bad <= 3:
						check(false, "seed %d: room %d has no pillar" % [run[0], i])
	check_eq(bad, 0, "obstacle placement problems")


func test_solid_cells_block_walking_and_survive_door_unlock() -> void:
	var grid := _open_grid(8, 6)
	grid.set_cell_solid(Vector2i(3, 2), true)
	check(not grid.is_walkable(Vector2i(3, 2)), "solid cell is not walkable")
	check(grid.is_floor(Vector2i(3, 2)), "solid cell is still floor for rendering")
	grid.clear_locks()
	check(grid.is_cell_solid(Vector2i(3, 2)), "opening doors keeps obstacles")
	grid.set_cell_solid(Vector2i(0, 0), true)
	check(not grid.is_cell_solid(Vector2i(0, 0)), "walls cannot become obstacles")
	grid.set_cell_solid(Vector2i(3, 2), false)
	check(grid.is_walkable(Vector2i(3, 2)), "removed obstacle is walkable again")

	var player: Player = PlayerScript.new()
	player.setup(grid)  # (1, 1)
	grid.set_cell_solid(Vector2i(2, 1), true)
	check(not player.try_move(Vector2i.RIGHT)["ok"], "player cannot walk into an obstacle")
	player.free()


func test_obstacle_stops_player_projectile() -> void:
	var grid := _open_grid(12, 5)
	grid.set_cell_solid(Vector2i(4, 1), true)
	var player: Player = PlayerScript.new()
	player.setup(grid)
	player.set_facing_direction(Vector2i.RIGHT)
	player.set_equipment_combat_stats({"pierce_count": 1, "bounce_count": 1})
	var hits: Array = []
	var projectile: Projectile = player.fire_projectile()["projectile"]
	projectile.hit_obstacle.connect(func(c: Vector2i) -> void: hits.append(c))
	projectile.advance(0.5)
	check(not projectile.is_active(), "projectile despawns on the obstacle")
	check_eq(hits, [Vector2i(4, 1)], "projectile hits the obstacle cell")
	check_eq(projectile.bounce_count, 1, "solid floor obstacles do not reflect the shot")
	projectile.free()
	player.free()


func test_obstacle_blocks_spitter_line_of_sight() -> void:
	var grid := _open_grid(10, 5)
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(5, 2), 30)
	check(enemy._has_line_of_sight(Vector2i(3, 2)), "clear line before the obstacle")
	grid.set_cell_solid(Vector2i(4, 2), true)
	check(not enemy._has_line_of_sight(Vector2i(3, 2)), "obstacle blocks enemy shots")
	enemy.free()


func test_enemy_walks_around_obstacles() -> void:
	var grid := _open_grid(14, 11)
	for y in range(3, 8):
		grid.set_cell_solid(Vector2i(6, y), true)
	var player: Player = PlayerScript.new()
	player.setup(grid)
	player.set_invulnerability_duration(0.0)
	player.cell = Vector2i(3, 5)
	var combat := CombatManagerScript.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(8, 5), 30)
	enemy.setup_ai(player, combat)
	var best := 99
	for _i in 30:
		enemy.step_ai(0.5)
		check(not grid.is_cell_solid(enemy.get_cell()), "enemy never stands in an obstacle")
		best = mini(best, absi(enemy.get_cell().x - 3) + absi(enemy.get_cell().y - 5))
	check_eq(best, 1, "enemy reaches the player around the wall of obstacles")
	enemy.free()
	player.free()
	combat.free()


func test_main_run_places_obstacles_and_crates_break() -> void:
	var records := "user://test_obstacles_runs"
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = records
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame
	check(not main.room_obstacles.is_empty(), "seed 42 has obstacles")
	for entry in main.room_obstacles:
		check(main.dungeon_grid.is_cell_solid(entry["cell"]), "obstacle cell %s is solid" % entry["cell"])
		check(main._get_attack_target_at_cell(entry["cell"]) == null, "no enemy spawned in an obstacle")
		for item in main.room_decor:
			check(item["cell"] != entry["cell"], "no decor under an obstacle")

	var crate: Dictionary = {}
	var pillar: Dictionary = {}
	for entry in main.room_obstacles:
		if entry["kind"] == RoomObstacles.Kind.CRATE and not entry["loot"].is_empty() and crate.is_empty():
			crate = entry
		if entry["kind"] == RoomObstacles.Kind.PILLAR and pillar.is_empty():
			pillar = entry
	check(not pillar.is_empty(), "seed 42 has a pillar")
	if not pillar.is_empty():
		check(not main.damage_obstacle(pillar["cell"]), "pillars cannot be broken")
		check(main.dungeon_grid.is_cell_solid(pillar["cell"]), "pillar stays solid")
	check(not crate.is_empty(), "seed 42 has a crate with loot")
	if not crate.is_empty():
		var cell: Vector2i = crate["cell"]
		check(main.damage_obstacle(cell), "first hit lands on the crate")
		check(main.dungeon_grid.is_cell_solid(cell), "crate survives one hit")
		check(main.damage_obstacle(cell), "second hit lands on the crate")
		check(not main.dungeon_grid.is_cell_solid(cell), "broken crate frees its cell")
		check(main.room_reward_manager.get_drops().has(cell), "broken crate drops its loot")
		check(not main.damage_obstacle(cell), "a broken crate takes no more hits")
	main.queue_free()
	await tree.process_frame
