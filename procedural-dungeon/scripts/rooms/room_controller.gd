extends RefCounted
## Runtime room logic: tracks which room the player is in, the state of every
## room (unvisited -> in combat -> cleared), and closes / opens doors through
## the DungeonGrid lock overlay. Generator output is never modified.
##
## Wiring (docs/architecture.md, Room & Map):
##   Player.moved(cell)        -> on_player_moved(cell)
##   enemy spawned in a room   -> register_enemy(id, room_index)
##   Enemy.died                -> on_enemy_died(id)
##   room spawns more waves    -> hold_room_clear(i) ... release_room_clear(i)
##   DungeonGrid.is_walkable() is false on locked doors, so Player and Enemy
##   movement is blocked without either module knowing about rooms.

const RoomTypes := preload("res://scripts/rooms/room_types.gd")

signal room_entered(room_index: int)
signal player_cell_changed(cell: Vector2i)
signal room_locked(room_index: int)
signal room_cleared(room_index: int)
signal combat_room_cleared(room_index: int)
signal doors_changed()

enum State { UNVISITED, IN_COMBAT, CLEARED }

var grid: DungeonGrid = null
var rooms: Array = []
var has_variable_shapes := false
var room_types: Array = []
## Array of Array[Vector2i]: door cells of each room.
var room_doors: Array = []
## Room-grid corridors: [{"rooms": [a, b], "rect": Rect2i, "horizontal": bool}].
var corridors: Array = []
## Door or corridor cell -> rooms it joins (sorted). Doors of shared-wall
## layouts join two rooms; BSP doors list their one room.
var _passage_rooms: Dictionary = {}
var _states: Array = []
var _current_room := -1
var _player_cell := Vector2i(-1, -1)
var _visited_rooms: Dictionary = {}
var _enemy_room := {}
var _living_by_room: Array = []
## room_index -> true while Main still has an enemy wave to spawn there (#71).
var _clear_held: Dictionary = {}


## [param dungeon] is a generator result, [param types] comes from
## RoomTypes.assign_room_types(). Returns {"ok": bool, "error": String}.
func setup(dungeon: Dictionary, new_grid: DungeonGrid, types: Array) -> Dictionary:
	if new_grid == null:
		return {"ok": false, "error": "grid is required"}
	var new_rooms: Variant = dungeon.get("rooms")
	if not (new_rooms is Array) or types.size() != new_rooms.size():
		return {"ok": false, "error": "rooms and room types must have the same size"}
	if grid != null:
		grid.clear_locks()
	grid = new_grid
	grid.clear_locks()
	rooms = new_rooms
	has_variable_shapes = dungeon.has("room_shapes")
	room_types = types.duplicate()
	room_doors = []
	_states = []
	_living_by_room = []
	for i in rooms.size():
		room_doors.append([])
		_states.append(State.UNVISITED)
		_living_by_room.append(0)
	var doors: Variant = dungeon.get("doors")
	if not (doors is Array):
		doors = find_doors(dungeon)
	_passage_rooms = {}
	for door in doors:
		# Corridor doors name the room they open into: only that room's fight
		# closes them. Shared-wall doors belong to both rooms.
		var owners: Array = [door["room"]] if door.has("room") else door["rooms"]
		for room_index in owners:
			if not room_doors[room_index].has(door["cell"]):
				room_doors[room_index].append(door["cell"])
		_passage_rooms[door["cell"]] = _sorted(door["rooms"])
	corridors = []
	for corridor in dungeon.get("corridors", []):
		corridors.append({"rooms": _sorted(corridor["rooms"]), "rect": corridor["rect"],
			"horizontal": corridor.get("horizontal", true)})
		var rect: Rect2i = corridor["rect"]
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				_passage_rooms[Vector2i(x, y)] = _sorted(corridor["rooms"])
	_current_room = -1
	_player_cell = Vector2i(-1, -1)
	_visited_rooms.clear()
	_enemy_room.clear()
	_clear_held.clear()
	return {"ok": true, "error": ""}


## Doors for layouts without explicit doors (BSP): walkable tiles just outside a
## room's rectangle that touch its interior edge. Returns the same shape as the
## room-grid "doors" key: [{"cell": Vector2i, "rooms": [index]}], stable order.
static func find_doors(dungeon: Dictionary) -> Array:
	var tiles: Array = dungeon.get("tiles", [])
	var rooms_data: Array = dungeon.get("rooms", [])
	var doors: Array = []
	for i in rooms_data.size():
		var rect := Rect2i(rooms_data[i]["position"], rooms_data[i]["size"])
		var ring: Array[Vector2i] = []
		for x in range(rect.position.x, rect.end.x):
			ring.append(Vector2i(x, rect.position.y - 1))
			ring.append(Vector2i(x, rect.end.y))
		for y in range(rect.position.y, rect.end.y):
			ring.append(Vector2i(rect.position.x - 1, y))
			ring.append(Vector2i(rect.end.x, y))
		for cell in ring:
			if cell.y < 0 or cell.y >= tiles.size() or cell.x < 0 or cell.x >= tiles[cell.y].size():
				continue
			if tiles[cell.y][cell.x] == 1:
				doors.append({"cell": cell, "rooms": [i]})
	return doors


## Index of the room whose interior holds [param cell], or -1 (door, corridor, wall).
func room_at(cell: Vector2i) -> int:
	for i in rooms.size():
		if Rect2i(rooms[i]["position"], rooms[i]["size"]).has_point(cell):
			return i
	return -1


func get_state(room_index: int) -> State:
	return _states[room_index]


func get_current_room() -> int:
	return _current_room


func get_player_cell() -> Vector2i:
	return _player_cell


func has_visited_room(room_index: int) -> bool:
	return _visited_rooms.has(room_index)


func is_room_unvisited(room_index: int) -> bool:
	if room_index < 0 or room_index >= _states.size():
		return false
	return _states[room_index] == State.UNVISITED and not _visited_rooms.has(room_index)


## Returns true when a projectile originating at [param origin_cell] may cross into
## [param target_cell]. Shots fired from outside an unvisited room cannot enter
## that unvisited room's interior until the player enters the room.
func can_projectile_cross_cell(origin_cell: Vector2i, target_cell: Vector2i) -> bool:
	var target_room := room_at(target_cell)
	if target_room != -1 and not has_visited_room(target_room):
		return room_at(origin_cell) == target_room
	return true


func get_room_rect(room_index: int) -> Rect2i:
	return Rect2i(rooms[room_index]["position"], rooms[room_index]["size"])


## The spawn must leave the immediate doorway and the player's dodge space free.
func has_spawn_clearance(cell: Vector2i, room_index: int, player_cell: Vector2i) -> bool:
	var delta := (cell - player_cell).abs()
	if maxi(delta.x, delta.y) <= 2:
		return false
	for door in room_doors[room_index]:
		var approach: Vector2i = (cell - door).abs()
		if approach.x + approach.y <= 1:
			return false
	return true


## True for cells that has_spawn_clearance() can reject for a player who has
## just stepped through one of the room's doors.
func is_near_door(cell: Vector2i, room_index: int) -> bool:
	for door in room_doors[room_index]:
		var delta: Vector2i = (cell - door).abs()
		if maxi(delta.x, delta.y) <= 3:
			return true
	return false


func get_living_enemy_count(room_index: int) -> int:
	return _living_by_room[room_index]


func is_cell_locked(cell: Vector2i) -> bool:
	return grid != null and grid.is_cell_locked(cell)


func get_locked_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for doors in room_doors:
		for cell in doors:
			if is_cell_locked(cell) and not cells.has(cell):
				cells.append(cell)
	return cells


## Rooms sharing a door with [param room_index], in index order.
func get_neighbors(room_index: int) -> Array:
	var result: Array = []
	for door in room_doors[room_index]:
		for other in rooms_of_door(door):
			if other != room_index and not result.has(other):
				result.append(other)
	result.sort()
	return result


## Rooms a door cell joins (two for room-grid doors), in index order.
func rooms_of_door(cell: Vector2i) -> Array:
	if is_door(cell) and _passage_rooms.has(cell):
		return _passage_rooms[cell].duplicate()
	var result: Array = []
	for i in room_doors.size():
		if room_doors[i].has(cell):
			result.append(i)
	return result


## Rooms joined by the door or corridor at [param cell], in index order; empty
## inside a room or a wall.
func rooms_of_passage(cell: Vector2i) -> Array:
	if is_corridor(cell):
		return _passage_rooms[cell].duplicate()
	return rooms_of_door(cell)


## True on the floor between two doors of a room-grid corridor.
func is_corridor(cell: Vector2i) -> bool:
	return _passage_rooms.has(cell) and not is_door(cell)


static func _sorted(values: Array) -> Array:
	var copy := values.duplicate()
	copy.sort()
	return copy


func is_door(cell: Vector2i) -> bool:
	for doors in room_doors:
		if doors.has(cell):
			return true
	return false


## Counts [param enemy_id] (e.g. get_instance_id()) as a living enemy of a room.
func register_enemy(enemy_id: int, room_index: int) -> void:
	if room_index < 0 or room_index >= rooms.size() or _enemy_room.has(enemy_id):
		return
	_enemy_room[enemy_id] = room_index
	_living_by_room[room_index] += 1


func on_enemy_died(enemy_id: int) -> void:
	if not _enemy_room.has(enemy_id):
		return
	var room_index: int = _enemy_room[enemy_id]
	_enemy_room.erase(enemy_id)
	_living_by_room[room_index] = maxi(_living_by_room[room_index] - 1, 0)
	if _living_by_room[room_index] == 0 and _states[room_index] == State.IN_COMBAT \
			and not _clear_held.has(room_index):
		_clear_room(room_index)


## Keeps [param room_index] from clearing while Main still has an enemy wave to
## spawn there (issue #71). A flag, not a counter: holding twice is one hold.
## While held, the last enemy dying does not open the doors, and entering the
## room with no living enemy still locks it (START / TREASURE stay peaceful).
func hold_room_clear(room_index: int) -> void:
	if room_index < 0 or room_index >= rooms.size():
		return
	_clear_held[room_index] = true


## Call after register_enemy() for every enemy of the last wave, in the same
## tick (or when the remaining waves are dropped). If the room is in combat with
## no living enemy left, it clears right away.
func release_room_clear(room_index: int) -> void:
	if not _clear_held.has(room_index):
		return
	_clear_held.erase(room_index)
	if _states[room_index] == State.IN_COMBAT and _living_by_room[room_index] == 0:
		_clear_room(room_index)


func is_room_clear_held(room_index: int) -> bool:
	return _clear_held.has(room_index)


func on_player_moved(cell: Vector2i) -> void:
	_player_cell = cell
	player_cell_changed.emit(cell)
	var room_index := room_at(cell)
	if room_index == -1 or room_index == _current_room:
		return
	_current_room = room_index
	_visited_rooms[room_index] = true
	room_entered.emit(room_index)
	if _states[room_index] != State.UNVISITED:
		return
	var type: int = room_types[room_index]
	var peaceful := type in [RoomTypes.Type.START, RoomTypes.Type.TREASURE, RoomTypes.Type.SHOP]
	if peaceful or (_living_by_room[room_index] == 0 and not _clear_held.has(room_index)):
		_states[room_index] = State.CLEARED
		room_cleared.emit(room_index)
		return
	_states[room_index] = State.IN_COMBAT
	for door in room_doors[room_index]:
		if door != cell:
			grid.set_cell_locked(door, true)
	room_locked.emit(room_index)
	doors_changed.emit()


func _clear_room(room_index: int) -> void:
	_states[room_index] = State.CLEARED
	for door in room_doors[room_index]:
		grid.set_cell_locked(door, false)
	room_cleared.emit(room_index)
	combat_room_cleared.emit(room_index)
	doors_changed.emit()


## Marks all non-cleared rooms as CLEARED and clears all door locks (e.g. after Boss defeat).
func unlock_all_rooms() -> void:
	_clear_held.clear()
	if grid != null:
		grid.clear_locks()
	for i in rooms.size():
		if _states[i] != State.CLEARED:
			_states[i] = State.CLEARED
			room_cleared.emit(i)
	doors_changed.emit()
