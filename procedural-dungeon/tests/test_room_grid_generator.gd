extends "res://tests/test_case.gd"
## Room-grid generator: determinism, config handling and a 1000-seed property test.

const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RunManager := preload("res://scripts/run_management/run_manager.gd")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")
const RoomObstacles := preload("res://scripts/rooms/room_obstacles.gd")
const RoomDecor := preload("res://scripts/rooms/room_decor.gd")
const SpikeTraps := preload("res://scripts/rooms/spike_traps.gd")
const RoomController := preload("res://scripts/rooms/room_controller.gd")
const TreasureChest := preload("res://scripts/rooms/treasure_chest.gd")
const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")

## Larger floor used for determinism / property tests (and the pinned snapshot).
const CONFIG := {
	"layout": "room_grid",
	"grid_cols": 9,
	"grid_rows": 8,
	"room_width": 13,
	"room_height": 9,
	"min_rooms": 8,
	"max_rooms": 12,
}
const SMALL_CONFIG := {
	"layout": "room_grid",
	"grid_cols": 5,
	"grid_rows": 5,
	"room_width": 7,
	"room_height": 5,
	"min_rooms": 5,
	"max_rooms": 8,
}
const PROPERTY_SEEDS := 1000
const CORRIDOR_PROPERTY_SEEDS := 300


func _layout_hash(dungeon: Dictionary) -> int:
	return hash([dungeon["tiles"], dungeon["rooms"], dungeon["doors"], dungeon["start_cell"], dungeon["boss_cell"]])


func test_same_seed_produces_identical_floor() -> void:
	var a := RoomGridGenerator.generate_dungeon(12345, CONFIG)
	var b := RoomGridGenerator.generate_dungeon(12345, CONFIG)
	check(a["ok"] and b["ok"], "generation should succeed")
	check_eq(_layout_hash(a), _layout_hash(b), "same seed must give the same layout hash")
	check(a["tiles"] == b["tiles"], "same seed must give identical tiles")
	check(a["rooms"] == b["rooms"], "same seed must give identical rooms")
	check(a["doors"] == b["doors"], "same seed must give identical doors")


func test_different_seeds_produce_different_floors() -> void:
	var hashes := {}
	for seed_value in range(1, 21):
		hashes[_layout_hash(RoomGridGenerator.generate_dungeon(seed_value, CONFIG))] = true
	check(hashes.size() >= 18, "20 seeds should give at least 18 distinct layouts, got %d" % hashes.size())


func test_result_respects_config_and_keeps_bsp_contract_keys() -> void:
	var dungeon := RoomGridGenerator.generate_dungeon(7, CONFIG)
	check(dungeon["ok"], "generation should succeed")
	for key in ["ok", "error", "seed", "width", "height", "tiles", "rooms", "start_cell", "boss_cell", "generator_version"]:
		check(dungeon.has(key), "result should contain %s" % key)
	check_eq(dungeon["layout"], "room_grid", "layout key")
	check_eq(dungeon["width"], CONFIG["grid_cols"] * (CONFIG["room_width"] + 1) + 1, "width")
	check_eq(dungeon["height"], CONFIG["grid_rows"] * (CONFIG["room_height"] + 1) + 1, "height")
	for room in dungeon["rooms"]:
		check_eq(room["size"], Vector2i(CONFIG["room_width"], CONFIG["room_height"]), "every room has the configured size")
	check(Rect2i(dungeon["rooms"][0]["position"], dungeon["rooms"][0]["size"]).has_point(dungeon["start_cell"]),
		"room 0 is the start room")


func test_known_seed_layout_is_unchanged() -> void:
	# Pinned snapshot: if this fails, the layout of existing seeds changed and
	# GENERATOR_VERSION must be bumped (and this snapshot updated on purpose).
	var dungeon := RoomGridGenerator.generate_dungeon(12345, CONFIG)
	var slots: Array = []
	for room in dungeon["rooms"]:
		slots.append(room["slot"])
	check_eq(str(slots), KNOWN_SLOTS_12345, "room slots for seed 12345")
	check_eq(dungeon["boss_room"], KNOWN_BOSS_12345, "boss room for seed 12345")


const KNOWN_SLOTS_12345 := "[(4, 4), (5, 4), (6, 4), (5, 5), (7, 4), (7, 3), (8, 4), (7, 5), (7, 2)]"
const KNOWN_BOSS_12345 := 8


func test_property_many_seeds_produce_valid_floors() -> void:
	var failures_found := 0
	for seed_value in PROPERTY_SEEDS:
		var config: Dictionary = CONFIG if seed_value % 2 == 0 else SMALL_CONFIG
		var dungeon := RoomGridGenerator.generate_dungeon(seed_value, config)
		var problems := _property_problems(dungeon, config)
		if not problems.is_empty():
			failures_found += 1
			if failures_found <= 5:
				check(false, "seed %d: %s" % [seed_value, "; ".join(problems)])
	check_eq(failures_found, 0, "seeds violating room-grid invariants")


func test_property_default_run_floors_are_valid() -> void:
	var failures_found := 0
	var shapes := {}
	var rectangular := 0
	var total_rooms := 0
	for floor_number in range(1, RunManager.floor_count_of(Main.DEFAULT_RUN_CONFIG) + 1):
		var config := RunManager.floor_config(Main.DEFAULT_RUN_CONFIG, floor_number)
		for run_seed in range(1, PROPERTY_SEEDS + 1):
			var floor_seed := SeedUtils.floor_seed(run_seed, floor_number)
			var dungeon := RoomGridGenerator.generate_dungeon(floor_seed, config)
			var problems := _property_problems(dungeon, config)
			if dungeon["ok"]:
				var types := RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(floor_seed))
				if types.count(RoomTypes.Type.START) != 1 or types.count(RoomTypes.Type.BOSS) != 1:
					problems.append("room types must include exactly one START and one BOSS")
				if floor_number == 1:
					problems.append_array(_shaped_placement_problems(dungeon, types, floor_seed))
				for shape in dungeon["room_shapes"]:
					shapes[shape] = true
					rectangular += int(shape == "rectangle")
					total_rooms += 1
			if not problems.is_empty():
				failures_found += 1
				if failures_found <= 5:
					check(false, "run seed %d, floor %d, floor seed %d, config %s: %s" % [
						run_seed, floor_number, floor_seed, config, "; ".join(problems),
					])
	check_eq(failures_found, 0, "default run floors violating room-grid invariants")
	check_eq(shapes.size(), RoomGridGenerator.SHAPES.size(), "all six room shapes occur")
	check(rectangular * 2 < total_rooms, "rectangles remain a minority")


func _shaped_placement_problems(dungeon: Dictionary, types: Array, seed_value: int) -> Array:
	var problems: Array = []
	var grid: DungeonGrid = DungeonGrid.from_dungeon(dungeon)["grid"]
	var controller := RoomController.new()
	controller.setup(dungeon, grid, types)
	var obstacles := RoomObstacles.build(dungeon, types, RoomObstacles.obstacle_rng(seed_value))
	var traps := SpikeTraps.build(dungeon, types, obstacles, SpikeTraps.trap_rng(seed_value))
	var decor := RoomDecor.build(dungeon, types, RoomDecor.decor_rng(seed_value))
	var solid := {}
	for obstacle in obstacles:
		var cell: Vector2i = obstacle["cell"]
		var rect := controller.get_room_rect(obstacle["room"])
		var delta := (cell - rect.get_center()).abs()
		if not grid.is_floor(cell) or solid.has(cell) or delta.x <= 1 or delta.y <= 1:
			problems.append("invalid solid obstacle at %s" % cell)
		solid[cell] = true
		grid.set_cell_solid(cell, true)
	var trap_cells := {}
	for trap in traps:
		var cell: Vector2i = trap["cell"]
		if not grid.is_walkable(cell) or trap_cells.has(cell):
			problems.append("invalid trap at %s" % cell)
		trap_cells[cell] = true
	for item in decor:
		if not grid.is_floor(item["cell"]):
			problems.append("decor is inside a wall")
	var free_tiles: Array = dungeon["tiles"].duplicate(true)
	for cell in solid:
		free_tiles[cell.y][cell.x] = 0
	var free_count := 0
	for row in free_tiles:
		free_count += row.count(1)
	if DungeonGenerator._flood_fill(free_tiles, dungeon["start_cell"]).size() != free_count:
		problems.append("solid obstacles disconnect floor cells")
	for i in controller.rooms.size():
		var rect := controller.get_room_rect(i)
		var center := rect.get_center()
		var shape: String = dungeon["room_shapes"][i]
		var floor_cells: Array[Vector2i] = []
		var candidates: Array[Vector2i] = []
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var cell := Vector2i(x, y)
				if grid.is_floor(cell):
					floor_cells.append(cell)
				if grid.is_walkable(cell) and not trap_cells.has(cell):
					candidates.append(cell)
		if (floor_cells.size() == rect.get_area()) != (shape == "rectangle"):
			problems.append("shape label does not match carved tiles")
		for neighbor in controller.get_neighbors(i):
			if dungeon["room_shapes"][neighbor] == shape:
				problems.append("neighboring rooms repeat a shape")
		if not grid.is_walkable(center) or not grid.is_walkable(center + Vector2i(0, -2)):
			problems.append("room centre or reserved prop cell is blocked")
		if types[i] == RoomTypes.Type.TREASURE and not grid.is_walkable(TreasureChest.get_chest_cell_for_room(rect, grid)):
			problems.append("treasure chest is blocked")
		var entry_cells := [center]
		for door in controller.room_doors[i]:
			var entry: Vector2i = rect.get_center() - door
			var step := Vector2i(signi(entry.x), 0) if door.x < rect.position.x or door.x >= rect.end.x \
				else Vector2i(0, signi(entry.y))
			if not grid.is_walkable(door) or not grid.is_walkable(door + step):
				problems.append("door approach is blocked")
			entry_cells.append(door + step)
		if types[i] == RoomTypes.Type.COMBAT:
			for entry in entry_cells:
				var safe := 0
				for cell in candidates:
					if controller.has_spawn_clearance(cell, i, entry):
						safe += 1
				if safe < 2:
					problems.append("room %d lacks two safe wave spawn cells from %s" % [i, entry])
	for corridor in dungeon["corridors"]:
		var rect: Rect2i = corridor["rect"]
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				if not grid.is_walkable(Vector2i(x, y)):
					problems.append("corridor contains a blocked cell")
	return problems


func test_shapes_are_deterministic_and_preserve_legacy_graphs() -> void:
	var legacy := RoomGridGenerator.DEFAULT_CONFIG.duplicate()
	legacy.erase("variable_room_shapes")
	legacy.erase("shop_rooms")
	var hashes := {}
	for seed_value in range(1, 21):
		var first := RoomGridGenerator.generate_dungeon(seed_value, RoomGridGenerator.DEFAULT_CONFIG)
		var repeated := RoomGridGenerator.generate_dungeon(seed_value, RoomGridGenerator.DEFAULT_CONFIG)
		var old := RoomGridGenerator.generate_dungeon(seed_value, legacy)
		check_eq(first, repeated, "same seed reproduces shapes and sizes")
		check_eq(first["room_neighbors"], old["room_neighbors"], "room graph stays identical")
		check_eq(first["boss_room"], old["boss_room"], "boss slot stays identical")
		check_eq(first["attempts"], old["attempts"], "attempt selection stays identical")
		for i in first["rooms"].size():
			check_eq(first["rooms"][i]["slot"], old["rooms"][i]["slot"], "room order stays identical")
		hashes[hash(first["room_shapes"])] = true
	check(hashes.size() >= 18, "different seeds produce varied shapes")
	# Hashes captured from the original generator with seed 42 and the old config.
	var old := RoomGridGenerator.generate_dungeon(42, legacy)
	check_eq(hash(old["tiles"]), 1853395125, "legacy tiles")
	check_eq(hash(old["rooms"]), 3187512715, "legacy room bounds")
	check_eq(hash(old["doors"]), 3292020605, "legacy doors")
	check(not old.has("room_shapes"), "legacy data retains its original schema")
	legacy["variable_room_shapes"] = false
	check_eq(RoomGridGenerator.generate_dungeon(42, legacy), old, "false and missing key are equivalent")


func test_invalid_variable_shape_config_is_rejected() -> void:
	var bad := RoomGridGenerator.DEFAULT_CONFIG.duplicate()
	bad["variable_room_shapes"] = 1
	check(RoomGridGenerator.check_config(bad) != "", "shape option must be a boolean")
	bad["variable_room_shapes"] = true
	bad["room_width"] = 11
	check(RoomGridGenerator.check_config(bad) != "", "boss width must remain 13")


func _property_problems(dungeon: Dictionary, config: Dictionary) -> Array:
	var problems: Array = []
	if not dungeon["ok"]:
		return ["generation failed: %s" % dungeon.get("error_message", "")]
	var check_result := RoomGridGenerator.validate_dungeon(dungeon, config)
	if not check_result["valid"]:
		problems.append_array(check_result["errors"])
	var rooms: Array = dungeon["rooms"]
	if rooms.size() < config["min_rooms"] or rooms.size() > config["max_rooms"]:
		problems.append("room count %d outside limits" % rooms.size())
	# No overlap: every slot used once, and rects never intersect.
	for i in rooms.size():
		for j in range(i + 1, rooms.size()):
			if Rect2i(rooms[i]["position"], rooms[i]["size"]).intersects(Rect2i(rooms[j]["position"], rooms[j]["size"])):
				problems.append("rooms %d and %d overlap" % [i, j])
	# Connected room graph from the start room.
	var distance: Array = dungeon["room_distance"]
	for i in rooms.size():
		if distance[i] < 0:
			problems.append("room %d unreachable" % i)
	# Exactly one start and one boss room; boss is a dead end.
	var start_rooms := 0
	var boss_rooms := 0
	for i in rooms.size():
		var rect := Rect2i(rooms[i]["position"], rooms[i]["size"])
		if rect.has_point(dungeon["start_cell"]):
			start_rooms += 1
		if rect.has_point(dungeon["boss_cell"]):
			boss_rooms += 1
	if start_rooms != 1 or boss_rooms != 1:
		problems.append("start rooms %d, boss rooms %d" % [start_rooms, boss_rooms])
	if dungeon["room_neighbors"][dungeon["boss_room"]].size() != 1:
		problems.append("boss room is not a dead end")
	# Doors: one per adjacent pair, each between grid neighbours.
	var edges := 0
	for list in dungeon["room_neighbors"]:
		edges += list.size()
	var doors_per_edge := 2 * RoomGridGenerator.corridor_width(config) \
		if RoomGridGenerator.corridor_length(config) > 0 else 1
	if dungeon["doors"].size() * 2 != edges * doors_per_edge:
		problems.append("door count %d does not match adjacency" % dungeon["doors"].size())
	if RoomGridGenerator.corridor_length(config) > 0:
		problems.append_array(_corridor_problems(dungeon, config))
	return problems


## Corridors: one per adjacent pair, exactly the configured size, closed by
## walls on both long sides, and no floor outside rooms / corridors / doors.
func _corridor_problems(dungeon: Dictionary, config: Dictionary) -> Array:
	var problems: Array = []
	var tiles: Array = dungeon["tiles"]
	var edges := 0
	for list in dungeon["room_neighbors"]:
		edges += list.size()
	if dungeon["corridors"].size() * 2 != edges:
		problems.append("corridor count %d does not match adjacency" % dungeon["corridors"].size())
	var known := {}
	for room in dungeon["rooms"]:
		var rect := Rect2i(room["position"], room["size"])
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				known[Vector2i(x, y)] = true
	for door in dungeon["doors"]:
		known[door["cell"]] = true
	var length := RoomGridGenerator.corridor_length(config)
	var lane := RoomGridGenerator.corridor_width(config)
	for corridor in dungeon["corridors"]:
		var rect: Rect2i = corridor["rect"]
		var horizontal: bool = corridor["horizontal"]
		var expected := Vector2i(length, lane) if horizontal else Vector2i(lane, length)
		if rect.size != expected:
			problems.append("corridor %s has size %s, expected %s" % [rect.position, rect.size, expected])
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				known[Vector2i(x, y)] = true
		var side := Vector2i(0, 1) if horizontal else Vector2i(1, 0)
		var along := rect.size.x if horizontal else rect.size.y
		for k in along:
			var first := rect.position + (Vector2i(k, 0) if horizontal else Vector2i(0, k))
			var last := first + side * (lane - 1)
			for wall in [first - side, last + side]:
				if tiles[wall.y][wall.x] != RoomGridGenerator.WALL:
					problems.append("corridor %s is open at %s" % [rect.position, wall])
	for y in tiles.size():
		for x in tiles[y].size():
			if tiles[y][x] == RoomGridGenerator.FLOOR and not known.has(Vector2i(x, y)):
				problems.append("stray floor tile at %s" % Vector2i(x, y))
				return problems
	return problems


func test_invalid_config_returns_invalid_config() -> void:
	var bad := CONFIG.duplicate()
	bad.erase("room_width")
	var result := RoomGridGenerator.generate_dungeon(1, bad)
	check(not result["ok"], "missing key must fail")
	check_eq(result["error"], RoomGridGenerator.ERR_INVALID_CONFIG, "error code")

	var swapped := CONFIG.duplicate()
	swapped["min_rooms"] = 10
	swapped["max_rooms"] = 9
	check_eq(RoomGridGenerator.generate_dungeon(1, swapped)["error"], RoomGridGenerator.ERR_INVALID_CONFIG,
		"min_rooms > max_rooms")

	var too_many := SMALL_CONFIG.duplicate()
	too_many["max_rooms"] = 26
	check_eq(RoomGridGenerator.generate_dungeon(1, too_many)["error"], RoomGridGenerator.ERR_INVALID_CONFIG,
		"more rooms than slots")


func test_impossible_config_returns_explicit_failure() -> void:
	# A 3x3 grid cannot hold 9 rooms as a tree (the centre would need 4+ links).
	var impossible := {
		"layout": "room_grid", "grid_cols": 3, "grid_rows": 3, "room_width": 5, "room_height": 5,
		"min_rooms": 9, "max_rooms": 9, "max_attempts": 3,
	}
	var result := RoomGridGenerator.generate_dungeon(1, impossible)
	check(not result["ok"], "impossible config must fail")
	check_eq(result["error"], RoomGridGenerator.ERR_GENERATION_FAILED, "error code")
	check(result["tiles"].is_empty(), "failed result has no layout")


func test_validator_rejects_door_between_distant_rooms() -> void:
	var dungeon := RoomGridGenerator.generate_dungeon(3, CONFIG)
	var broken := dungeon.duplicate(true)
	var far: int = broken["rooms"].size() - 1
	broken["doors"].append({"cell": broken["start_cell"], "rooms": [0, far]})
	var slot_a: Vector2i = broken["rooms"][0]["slot"]
	var slot_b: Vector2i = broken["rooms"][far]["slot"]
	if absi(slot_a.x - slot_b.x) + absi(slot_a.y - slot_b.y) == 1:
		return
	check(not RoomGridGenerator.validate_dungeon(broken, CONFIG)["valid"], "validator must reject the door")


func test_default_config_gives_seven_to_nine_rooms() -> void:
	var counts := {}
	for seed_value in 200:
		var dungeon := RoomGridGenerator.generate_dungeon(seed_value, RoomGridGenerator.DEFAULT_CONFIG)
		check(dungeon["ok"], "default config seed %d should generate" % seed_value)
		if dungeon["ok"]:
			counts[dungeon["rooms"].size()] = true
			check(RoomGridGenerator.validate_dungeon(dungeon, RoomGridGenerator.DEFAULT_CONFIG)["valid"],
				"default config seed %d should be valid" % seed_value)
	for count in counts:
		check(count >= 7 and count <= 9, "room count %d outside 7-9" % count)


func test_default_config_keeps_boss_at_least_three_rooms_away() -> void:
	for seed_value in 200:
		var dungeon := RoomGridGenerator.generate_dungeon(seed_value, RoomGridGenerator.DEFAULT_CONFIG)
		if not dungeon["ok"]:
			continue
		var boss_distance: int = dungeon["room_distance"][dungeon["boss_room"]]
		check(boss_distance >= 3, "seed %d boss only %d rooms from start" % [seed_value, boss_distance])


func test_validator_rejects_boss_closer_than_min_boss_distance() -> void:
	var dungeon := RoomGridGenerator.generate_dungeon(42, RoomGridGenerator.DEFAULT_CONFIG)
	var strict := RoomGridGenerator.DEFAULT_CONFIG.duplicate()
	strict["min_boss_distance"] = dungeon["room_distance"][dungeon["boss_room"]] + 1
	check(not RoomGridGenerator.validate_dungeon(dungeon, strict)["valid"], "validator must enforce min_boss_distance")


func test_config_without_min_boss_distance_keeps_old_layout() -> void:
	var legacy := RoomGridGenerator.DEFAULT_CONFIG.duplicate()
	legacy.erase("min_boss_distance")
	var with_zero := legacy.duplicate()
	with_zero["min_boss_distance"] = 0
	var a := RoomGridGenerator.generate_dungeon(77, legacy)
	var b := RoomGridGenerator.generate_dungeon(77, with_zero)
	check_eq(a["tiles"], b["tiles"], "missing min_boss_distance behaves like 0")


func test_invalid_min_boss_distance_is_rejected() -> void:
	var bad := RoomGridGenerator.DEFAULT_CONFIG.duplicate()
	bad["min_boss_distance"] = bad["min_rooms"]
	check(RoomGridGenerator.check_config(bad) != "", "min_boss_distance >= min_rooms is rejected")


func test_property_corridor_floors_are_valid() -> void:
	var failures_found := 0
	for seed_value in CORRIDOR_PROPERTY_SEEDS:
		var config: Dictionary = RoomGridGenerator.DEFAULT_CONFIG.duplicate()
		if seed_value % 3 == 1:
			config = CONFIG.duplicate()
			config["corridor_length"] = 2
			config["corridor_width"] = 1
		elif seed_value % 3 == 2:
			config = SMALL_CONFIG.duplicate()
			config["corridor_length"] = 6
			config["corridor_width"] = 3
		var problems := _property_problems(RoomGridGenerator.generate_dungeon(seed_value, config), config)
		if not problems.is_empty():
			failures_found += 1
			if failures_found <= 5:
				check(false, "seed %d: %s" % [seed_value, "; ".join(problems)])
	check_eq(failures_found, 0, "seeds violating corridor invariants")


func test_corridors_keep_the_room_graph_of_the_seed() -> void:
	# Corridors draw no random numbers: same rooms, boss and links as before.
	var shared: Dictionary = RoomGridGenerator.DEFAULT_CONFIG.duplicate()
	shared.erase("corridor_length")
	shared.erase("corridor_width")
	for seed_value in [1, 42, 321, 1000]:
		var a := RoomGridGenerator.generate_dungeon(seed_value, shared)
		var b := RoomGridGenerator.generate_dungeon(seed_value, RoomGridGenerator.DEFAULT_CONFIG)
		var slots_a: Array = a["rooms"].map(func(room: Dictionary) -> Vector2i: return room["slot"])
		var slots_b: Array = b["rooms"].map(func(room: Dictionary) -> Vector2i: return room["slot"])
		check_eq(slots_b, slots_a, "seed %d room slots" % seed_value)
		check_eq(b["room_neighbors"], a["room_neighbors"], "seed %d room links" % seed_value)
		check_eq(b["boss_room"], a["boss_room"], "seed %d boss room" % seed_value)
		check(a["corridors"].is_empty(), "shared-wall floors have no corridors")


func test_corridor_floor_has_separate_rooms_and_door_owners() -> void:
	var legacy := RoomGridGenerator.DEFAULT_CONFIG.merged({"variable_room_shapes": false}, true)
	var dungeon := RoomGridGenerator.generate_dungeon(42, legacy)
	check(dungeon["ok"], "default floor generates")
	var pitch: int = RoomGridGenerator.DEFAULT_CONFIG["room_width"] + RoomGridGenerator.DEFAULT_CONFIG["corridor_length"] + 2
	check_eq(dungeon["width"], 4 * pitch + RoomGridGenerator.DEFAULT_CONFIG["room_width"] + 2, "width with corridors")
	for door in dungeon["doors"]:
		check(door["rooms"].has(door["room"]), "door %s owner is one of its rooms" % door["cell"])
		var rect := Rect2i(dungeon["rooms"][door["room"]]["position"], dungeon["rooms"][door["room"]]["size"])
		check(rect.grow(1).has_point(door["cell"]) and not rect.has_point(door["cell"]),
			"door %s sits in the wall of room %d" % [door["cell"], door["room"]])


func test_invalid_corridor_config_is_rejected() -> void:
	var even := RoomGridGenerator.DEFAULT_CONFIG.duplicate()
	even["corridor_width"] = 2
	check(RoomGridGenerator.check_config(even) != "", "even corridor width is rejected")
	var wide := RoomGridGenerator.DEFAULT_CONFIG.duplicate()
	wide["corridor_width"] = RoomGridGenerator.DEFAULT_CONFIG["room_height"]
	check(RoomGridGenerator.check_config(wide) != "", "corridor as wide as the room is rejected")
	var negative := RoomGridGenerator.DEFAULT_CONFIG.duplicate()
	negative["corridor_length"] = -1
	check(RoomGridGenerator.check_config(negative) != "", "negative corridor length is rejected")
