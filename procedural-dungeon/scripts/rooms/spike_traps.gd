class_name SpikeTraps
extends Node2D
## Floor spike traps that rise and sink on a fixed rhythm.
##
## Layout: build() is a pure function of the dungeon, the room types, the solid
## obstacles and the run seed. It uses its own RNG stream (seed +
## TRAP_RNG_SALT), so it never changes layouts, room types, decor, obstacles,
## spawns or loot.
##
## Rhythm: the state of a trap is a pure function of the fixed gameplay tick
## (Main.current_tick) and the trap's phase offset, so a replay fed the same
## inputs sees exactly the same spikes and takes exactly the same damage.
## Main calls step_tick() once per fixed tick, right after the player moves.
##
## Spikes do not block movement (they are not solid): the player may cross them
## between beats. Placement rules (checked by tests/test_spike_traps.gd):
## - only in combat rooms, only on room interior cells, never on the ring of
##   cells along the walls, so every door reaches every other door and the room
##   centre without stepping on a spike;
## - never within 2 steps of a door and never on the room centre cross (spawn,
##   ladder, chest, stairs, boss marker), same rule as RoomObstacles;
## - never on or 8-adjacent to an obstacle or another trap, so traps never form
##   a wall and never close a gap between pillars.

const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RoomObstacles := preload("res://scripts/rooms/room_obstacles.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")

## Distinct from every other *_RNG_SALT in the project.
const TRAP_RNG_SALT := 7_351_093

enum State { DOWN, WARNING, UP }
## How the traps of one room are timed against each other.
enum Pattern { TOGETHER, ALTERNATE, WAVE }

## One cycle, in fixed ticks (60 per second): 2.5 s.
const PERIOD_TICKS := 150
## Ticks [0, WARNING_START) down, [WARNING_START, UP_START) warning (spikes
## peek out, harmless), [UP_START, PERIOD_TICKS) up (hurts).
const WARNING_START := 84
const UP_START := 114
## Frames at the start of the up window drawn half raised.
const RISE_TICKS := 4
## Delay between neighbouring traps in a WAVE room.
const WAVE_STEP_TICKS := 20
## Damage per hit. A trap hurts at most once per rise, even if the player
## stays on it longer than their invulnerability window.
const SPIKE_DAMAGE := 10

## Traps per room type, inclusive [min, max]. Rooms not listed get none.
const TRAP_COUNT := {
	RoomTypes.Type.COMBAT: [3, 5],
}

## floor_spikes_anim_f0..f3 (0x72 DungeonTileset II v1.7).
const FRAME_DOWN := Rect2(16, 192, 16, 16)
const FRAME_WARNING := Rect2(32, 192, 16, 16)
const FRAME_RISING := Rect2(48, 192, 16, 16)
const FRAME_UP := Rect2(64, 192, 16, 16)
const FALLBACK_DOWN := Color(0.55, 0.55, 0.6, 0.35)
const FALLBACK_UP := Color(0.85, 0.85, 0.9, 0.9)

## build() entries: {"cell": Vector2i, "room": int, "offset": int}.
var traps: Array = []
var _trap_at: Dictionary = {}
## cell -> index of the last rise that already hurt the player.
var _hit_rise: Dictionary = {}
var _tick: int = 0
var _drawn_key: Array = []
var _tileset: Texture2D = null
var visual_room_controller = null


static func trap_rng(run_seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed + TRAP_RNG_SALT
	return rng


## Returns [{"cell": Vector2i, "room": int, "offset": int}], rooms in index order.
## [param obstacles] are RoomObstacles.build() entries; traps keep clear of them.
static func build(dungeon: Dictionary, types: Array, obstacles: Array,
		rng: RandomNumberGenerator) -> Array:
	var rooms: Array = dungeon.get("rooms", [])
	var door_cells: Array = []
	for door in dungeon.get("doors", []):
		door_cells.append(door["cell"])
	var reserved := {}
	for key in ["start_cell", "boss_cell"]:
		if dungeon.get(key) is Vector2i:
			reserved[dungeon[key]] = true
	var taken := {}
	for entry in obstacles:
		taken[entry["cell"]] = true
	var result: Array = []
	for i in rooms.size():
		var type: int = types[i] if i < types.size() else RoomTypes.Type.COMBAT
		if not TRAP_COUNT.has(type):
			continue
		var rect := Rect2i(rooms[i]["position"], rooms[i]["size"])
		var candidates: Array[Vector2i] = []
		for y in range(rect.position.y + 1, rect.end.y - 1):
			for x in range(rect.position.x + 1, rect.end.x - 1):
				candidates.append(Vector2i(x, y))
		var count: int = rng.randi_range(TRAP_COUNT[type][0], TRAP_COUNT[type][1])
		var shaped := dungeon.has("room_shapes")
		if shaped:
			count = mini(count, 3)
		var pattern: int = rng.randi_range(0, Pattern.size() - 1)
		var base: int = rng.randi_range(0, PERIOD_TICKS - 1)
		var cells: Array[Vector2i] = []
		# Seeded Fisher-Yates over the candidates; first cells that fit win.
		for k in candidates.size():
			if cells.size() >= count:
				break
			var j := rng.randi_range(k, candidates.size() - 1)
			var picked := candidates[j]
			candidates[j] = candidates[k]
			candidates[k] = picked
			if reserved.has(picked) or not RoomObstacles.can_place(picked, rect, door_cells, taken):
				continue
			if shaped and (dungeon["tiles"][picked.y][picked.x] != 1 \
					or picked.x == rect.get_center().x or picked.y == rect.get_center().y):
				continue
			taken[picked] = true
			cells.append(picked)
		# Left to right (then top to bottom), so a WAVE sweeps across the room.
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.x < b.x or (a.x == b.x and a.y < b.y))
		for n in cells.size():
			var offset := base
			match pattern:
				Pattern.ALTERNATE:
					offset += (PERIOD_TICKS / 2) * (n % 2)
				Pattern.WAVE:
					offset += WAVE_STEP_TICKS * n
			result.append({"cell": cells[n], "room": i, "offset": posmod(offset, PERIOD_TICKS)})
	return result


## Position inside the cycle of a trap with [param offset] at [param tick].
static func cycle_tick(tick: int, offset: int) -> int:
	return posmod(tick + offset, PERIOD_TICKS)


static func state_at(tick: int, offset: int) -> int:
	var t := cycle_tick(tick, offset)
	if t >= UP_START:
		return State.UP
	if t >= WARNING_START:
		return State.WARNING
	return State.DOWN


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func setup(new_traps: Array) -> void:
	traps = new_traps
	_trap_at.clear()
	for entry in traps:
		_trap_at[entry["cell"]] = entry
	_hit_rise.clear()
	_tick = 0
	_drawn_key = []
	if _tileset == null:
		_tileset = Atlas.get_texture()
	queue_redraw()


func has_trap(cell: Vector2i) -> bool:
	return _trap_at.has(cell)


## UP, WARNING or DOWN for the trap on [param cell] at [param tick];
## DOWN when there is no trap there.
func get_state(cell: Vector2i, tick: int) -> int:
	var entry: Variant = _trap_at.get(cell)
	if entry == null:
		return State.DOWN
	return state_at(tick, entry["offset"])


## One fixed tick. Hurts [param target] (the player) if it stands on a raised
## spike; returns true when that damage landed.
func step_tick(tick: int, target: Node) -> bool:
	_tick = tick
	if _visual_key(tick) != _drawn_key:
		queue_redraw()
	if target == null or not is_instance_valid(target) or not ("cell" in target):
		return false
	if get_state(target.cell, tick) != State.UP:
		return false
	var rise := floori(float(tick + _trap_at[target.cell]["offset"]) / PERIOD_TICKS)
	if _hit_rise.get(target.cell, -1) == rise:
		return false
	if target.has_method("is_alive") and not target.is_alive():
		return false
	if target.has_method("is_invulnerable") and target.is_invulnerable():
		return false
	var result: Variant = target.take_damage(SPIKE_DAMAGE, self)
	var landed: bool = result is Dictionary and result.get("ok", false)
	if landed:
		_hit_rise[target.cell] = rise
	return landed


func _frame_for(tick: int, offset: int) -> int:
	var t := cycle_tick(tick, offset)
	if t >= UP_START:
		return 3 if t >= UP_START + RISE_TICKS else 2
	return 1 if t >= WARNING_START else 0


func _visual_key(tick: int) -> Array:
	var key: Array = []
	for entry in traps:
		key.append(_frame_for(tick, entry["offset"]))
	return key


func _draw() -> void:
	_drawn_key = _visual_key(_tick)
	var frames := [FRAME_DOWN, FRAME_WARNING, FRAME_RISING, FRAME_UP]
	for n in traps.size():
		if visual_room_controller != null and not visual_room_controller.has_visited_room(traps[n]["room"]):
			continue
		var cell: Vector2i = traps[n]["cell"]
		var rect := Rect2(Vector2(cell * DungeonGrid.CELL_SIZE), Vector2.ONE * DungeonGrid.CELL_SIZE)
		var frame: int = _drawn_key[n]
		if _tileset == null:
			draw_rect(rect.grow(-6.0), FALLBACK_UP if frame >= 2 else FALLBACK_DOWN)
		else:
			draw_texture_rect_region(_tileset, rect, frames[frame])
