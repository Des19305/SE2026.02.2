extends "res://tests/test_case.gd"
## Room decorations: deterministic, inside rooms, clear of doors and the centre.

const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RoomDecor := preload("res://scripts/rooms/room_decor.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")


func _decor_for(seed_value: int) -> Dictionary:
	var dungeon := RoomGridGenerator.generate_dungeon(seed_value, RoomGridGenerator.DEFAULT_CONFIG)
	var types := RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(seed_value))
	return {"dungeon": dungeon, "types": types,
		"decor": RoomDecor.build(dungeon, types, RoomDecor.decor_rng(seed_value))}


func test_same_seed_gives_same_decor() -> void:
	check_eq(_decor_for(77)["decor"], _decor_for(77)["decor"], "decor for the same seed")


func test_decor_does_not_change_dungeon_or_types() -> void:
	var dungeon := RoomGridGenerator.generate_dungeon(9, RoomGridGenerator.DEFAULT_CONFIG)
	var types := RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(9))
	var before := dungeon.duplicate(true)
	RoomDecor.build(dungeon, types, RoomDecor.decor_rng(9))
	check(dungeon == before, "decor must not modify the dungeon")
	check_eq(RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(9)), types, "room types unchanged")


func test_property_decor_placement() -> void:
	var bad := 0
	for seed_value in 300:
		var data := _decor_for(seed_value)
		var dungeon: Dictionary = data["dungeon"]
		var seen := {}
		var rooms_with_decor := {}
		for item in data["decor"]:
			var cell: Vector2i = item["cell"]
			var rect := Rect2i(dungeon["rooms"][item["room"]]["position"], dungeon["rooms"][item["room"]]["size"])
			var center := rect.position + rect.size / 2
			var ok: bool = rect.has_point(cell) and not seen.has(cell) and cell != center \
				and cell != dungeon["start_cell"]
			var sprites := [Atlas.FLASK_BLUE, Atlas.FLASK_YELLOW] if data["types"][item["room"]] == RoomTypes.Type.SHOP else [Atlas.SKULL, Atlas.BOMB]
			ok = ok and item["sprite"] in sprites
			for door in dungeon["doors"]:
				if absi(door["cell"].x - cell.x) + absi(door["cell"].y - cell.y) <= 2:
					ok = false
			if not ok:
				bad += 1
				if bad <= 3:
					check(false, "seed %d: bad decor at %s" % [seed_value, cell])
			seen[cell] = true
			rooms_with_decor[item["room"]] = true
		if rooms_with_decor.size() != dungeon["rooms"].size():
			bad += 1
			if bad <= 3:
				check(false, "seed %d: some room has no decor" % seed_value)
	check_eq(bad, 0, "decor placement problems")
