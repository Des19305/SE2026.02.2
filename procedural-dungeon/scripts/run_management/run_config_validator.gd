extends RefCounted
## Validates the seed and generation config of a run before any generation or
## storage happens. Pure functions: no state, no I/O.

const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const PlayerCharacters := preload("res://scripts/combat/player_characters.gd")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")

const REQUIRED_KEYS := ["width", "height", "min_rooms", "max_rooms", "min_room_size", "max_room_size"]
const MIN_DUNGEON_SIZE := 20
const MAX_DUNGEON_SIZE := 200
const MIN_ROOMS := 2
const MIN_ROOM_SIZE := 3
## Same limit as RunManager.MAX_FLOORS (kept here to avoid a preload cycle).
const MAX_FLOORS := 9


## Returns an empty string when the input is valid, otherwise the first error.
static func validate(run_seed: int, config: Dictionary) -> String:
	var seed_error := validate_seed(run_seed)
	if seed_error != "":
		return seed_error
	if config.has("upgrade_cores") and typeof(config["upgrade_cores"]) != TYPE_BOOL:
		return "Config key upgrade_cores must be a boolean"
	if config.has("shop_rooms") and typeof(config["shop_rooms"]) != TYPE_BOOL:
		return "Config key shop_rooms must be a boolean"
	if config.has("merchants") and typeof(config["merchants"]) != TYPE_BOOL:
		return "Config key merchants must be a boolean"
	if config.has("equipment") and typeof(config["equipment"]) != TYPE_BOOL:
		return "Config key equipment must be a boolean"
	if config.has(PlayerCharacters.CONFIG_KEY) and not PlayerCharacters.has(config[PlayerCharacters.CONFIG_KEY]):
		return "Unknown character: %s" % str(config[PlayerCharacters.CONFIG_KEY])
	if config.has("floors") and (typeof(config["floors"]) != TYPE_INT
			or config["floors"] < 1 or config["floors"] > MAX_FLOORS):
		return "Config key floors must be an integer from 1 to %d" % MAX_FLOORS
	if config.has("layout"):
		return _validate_room_grid(config)
	for key in REQUIRED_KEYS:
		if not config.has(key):
			return "Missing config key: %s" % key
		if typeof(config[key]) != TYPE_INT:
			return "Config key %s must be an integer" % key
	if not _in_range(config["width"]) or not _in_range(config["height"]):
		return "Dungeon size must be between %d and %d tiles" % [MIN_DUNGEON_SIZE, MAX_DUNGEON_SIZE]
	if config["min_rooms"] < MIN_ROOMS or config["min_rooms"] > config["max_rooms"]:
		return "Room count range is invalid"
	if config["min_room_size"] < MIN_ROOM_SIZE or config["min_room_size"] > config["max_room_size"]:
		return "Room size range is invalid"
	if config["max_room_size"] * 2 > mini(config["width"], config["height"]):
		return "Rooms do not fit in the dungeon"
	return ""


static func validate_seed(run_seed: int) -> String:
	if run_seed < 0:
		return "Seed must be non-negative"
	if not SeedUtils.is_valid_seed(run_seed):
		return SeedUtils.ERR_TOO_LARGE
	return ""


static func _in_range(size: int) -> bool:
	return size >= MIN_DUNGEON_SIZE and size <= MAX_DUNGEON_SIZE


const MAX_GRID := 15
const MAX_ROOM_SIDE := 25
const MIN_ROOM_SIDE := 5


## Room-grid runs ("layout": "room_grid") use their own keys; see
## docs/dungeon-generation.md, Room-grid layout.
static func _validate_room_grid(config: Dictionary) -> String:
	if config["layout"] != RoomGridGenerator.LAYOUT:
		return "Unknown layout: %s" % str(config["layout"])
	var generator_error := RoomGridGenerator.check_config(config)
	if generator_error != "":
		return "Invalid room-grid config: %s" % generator_error
	if config["grid_cols"] > MAX_GRID or config["grid_rows"] > MAX_GRID:
		return "Room grid must be at most %dx%d rooms" % [MAX_GRID, MAX_GRID]
	for key in ["room_width", "room_height"]:
		if config[key] < MIN_ROOM_SIDE or config[key] > MAX_ROOM_SIDE:
			return "Room size must be between %d and %d tiles" % [MIN_ROOM_SIDE, MAX_ROOM_SIDE]
	return ""
