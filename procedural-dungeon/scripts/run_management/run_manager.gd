extends Node
## Run Management: starts runs, retains seed + config for replay and stores the
## run record (AC-SEED-01). Public API follows docs/architecture.md §7.3.
##
## Owns the run rules (one run at a time, retry default, retention period).
## Input checks live in RunConfigValidator, file storage in RunRecordRepository.

signal run_started(seed: int, dungeon: Dictionary)
signal run_ended(won: bool, reason: String)
## A later floor of the current run was generated (floor 1 comes with
## run_started). [param floor_seed] is SeedUtils.floor_seed(run seed, floor).
signal floor_started(floor_number: int, floor_seed: int, dungeon: Dictionary)

const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const RunConfigValidator := preload("res://scripts/run_management/run_config_validator.gd")
const RunRecordRepository := preload("res://scripts/run_management/run_record_repository.gd")
const ActiveCheckpointRepository := preload("res://scripts/run_management/active_checkpoint_repository.gd")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")
const ActiveSkillsScript := preload("res://scripts/combat/active_skills.gd")

const RECORD_RETENTION_DAYS := 70
const SECONDS_PER_DAY := 86400
const CHEST_ACTION_TYPES := ["take", "offer", "take_all"]
## Same value as the generator, so a run record always names the algorithm
## that produced its layout (review on PR #6: one source for the version).
const GENERATION_VERSION := DungeonGenerator.GENERATOR_VERSION
## Increment when gameplay rules change the outcome for the same inputs
## (projectile paths, enemies, waves, rewards). Visual-only changes keep it.
## Variable room shapes and shops opt in via the saved config, so older runs keep
## the original spawn, obstacle and reward rules with this version.
## 12: enemy types and counts depend on the seed only, not on player position.
## 13: active skills (fan_shot, explosive_arrow) and updated inventory/attack bindings.
## 14: boss encounter, room layout, burst, enlarged hurtbox and Warrior combat changes.
## 15: boss HP per floor and the ranged spread warning.
## 16: lõi Mưa tên (arrow_rain, phím C) dành riêng cho Cung thủ.
## 17: Địa chấn (earthshatter, phím C) dành riêng cho Chiến binh và quái hầm mộ tầng 2.
## 18: boss Crypt Warden ở tầng 2.
## 19: mở rộng phòng có hình dạng biến đổi, tăng số quái theo tầng và cân bằng quái thường.
## 20: giảm máu và sát thương của quái, boss ở cả 3 tầng, tăng xu rơi.
## 21: boss tầng 3 Infernal Overlord, LavaZone, MoltenPursuitOrb và trạng thái Burn.
## 22: 2 quái thường tầng 3 (Fire Imp, Lava Orc) và vũng dung nham gây Burn.
## 23: cân bằng Chiến binh (20 dmg, blade_fan tầm 5.0 xuyên 1, bomb 2.0x), mở rộng dash_slash, buff Địa chấn 3s (#192), mở rộng quái tầng 2 & cơ chế hồi sinh/lời nguyền (#193), và trượt tường khi đi chéo (#194).
const GAMEPLAY_VERSION := 23
## Config key "floors": how many floors a run has (boss of each floor opens
## the stairs to the next one; the last boss wins the run). Missing = 1, so
## configs and run records from before floors existed keep one floor.
const FLOORS_KEY := "floors"
const MAX_FLOORS := 9
const AIM_VECTOR_QUANTIZE_SCALE := 1000000.0
const SUPPORTED_INPUT_VERSION := 2

var records_dir := "user://runs"
## Returns the current Unix time in seconds; replaceable in tests.
var clock: Callable = func() -> int: return int(Time.get_unix_time_from_system())
var current_run := {}
var last_run := {}
var replay_source_record := {}
var _replay_source_override := {}
## Floor of the current run (1-based); 0 when no run has started.
var current_floor := 0


func _ready() -> void:
	load_last_run()


## A confirmed discard can replace an unsaved result even while storage is
## unavailable. The previous replay stays in place until a result is saved.
func start_new_run(run_seed: int, config: Dictionary, discard_current: bool = false) -> Dictionary:
	if not discard_current and current_run.get("status", "") == "in_progress":
		return _rejected(run_seed, "A run is already in progress")
	var config_error := RunConfigValidator.validate(run_seed, config)
	if config_error != "":
		return _rejected(run_seed, config_error)

	var run_config := _with_defaults(config)
	var generated := _generate_valid_dungeon(run_seed, run_config)
	if generated["error"] != "":
		return _rejected(run_seed, generated["error"])
	for floor_number in range(2, floor_count_of(run_config) + 1):
		var floor_seed := SeedUtils.floor_seed(run_seed, floor_number)
		var floor_result := _generate_valid_dungeon(floor_seed, floor_config(run_config, floor_number))
		if floor_result["error"] != "":
			return _rejected(run_seed, "Floor %d: %s" % [floor_number, floor_result["error"]])

	var record := _new_record(run_seed, run_config, clock.call())
	var keep_last_run := discard_current or not _replay_source_override.is_empty()
	var save_error := _repository().save_new_run(record, not keep_last_run)
	if save_error != "" and not discard_current:
		return _rejected(run_seed, save_error)

	current_run = record
	current_floor = 1
	replay_source_record = _replay_source_override
	if not keep_last_run and last_run.get("status", "") != "completed":
		last_run = record
	if discard_current and _replay_source_override.is_empty():
		_checkpoint_repository().clear_checkpoint()
	run_started.emit(run_seed, generated["dungeon"])
	return {"ok": true, "error": "", "seed": run_seed, "dungeon": generated["dungeon"]}


## Number of floors of the current run (config key "floors", default 1).
func get_floor_count() -> int:
	return floor_count_of(current_run.get("config", {}))


static func floor_count_of(config: Dictionary) -> int:
	return clampi(int(config.get(FLOORS_KEY, 1)), 1, MAX_FLOORS)


## True while the current run is on its last floor (its boss ends the run).
func is_last_floor() -> bool:
	return current_floor >= get_floor_count()


## Generates the next floor of the run in progress from
## SeedUtils.floor_seed(run seed, floor) and floor_config(), stores the floor
## in the record and emits floor_started. Called when the player takes the
## stairs; inputs keep being recorded on the same tick timeline, so replay
## reaches the same floors. Returns {"ok", "error", "floor", "seed", "dungeon"}.
func start_next_floor() -> Dictionary:
	var fail := {"ok": false, "error": "", "floor": current_floor, "seed": 0, "dungeon": {}}
	if current_run.get("status", "") != "in_progress":
		fail["error"] = "No run in progress"
		return fail
	if is_last_floor():
		fail["error"] = "Already on the last floor"
		return fail
	var next_floor := current_floor + 1
	var next_seed := SeedUtils.floor_seed(int(current_run["seed"]), next_floor)
	var generated := _generate_valid_dungeon(next_seed, floor_config(current_run["config"], next_floor))
	if generated["error"] != "":
		fail["error"] = generated["error"]
		return fail
	current_floor = next_floor
	current_run["floor"] = next_floor
	floor_started.emit(next_floor, next_seed, generated["dungeon"])
	return {"ok": true, "error": "", "floor": next_floor, "seed": next_seed, "dungeon": generated["dungeon"]}


## Generation config of floor [param floor_number]: room-grid floors get one
## more room per floor (min and max), capped by the grid. Floor 1 is the run
## config unchanged.
static func floor_config(config: Dictionary, floor_number: int) -> Dictionary:
	var floor_cfg := config.duplicate(true)
	if floor_number <= 1 or floor_cfg.get("layout", "") != RoomGridGenerator.LAYOUT:
		return floor_cfg
	var extra := floor_number - 1
	var slots: int = int(floor_cfg["grid_cols"]) * int(floor_cfg["grid_rows"])
	floor_cfg["max_rooms"] = mini(int(floor_cfg["max_rooms"]) + extra, slots)
	floor_cfg["min_rooms"] = mini(int(floor_cfg["min_rooms"]) + extra, int(floor_cfg["max_rooms"]))
	return floor_cfg


## Starts a fresh run with the previous run's seed, config and replay timeline.
func replay_last_run() -> Dictionary:
	if last_run.is_empty():
		return {"ok": false, "error": "No previous run to replay", "seed": 0, "dungeon": {}}
	var validation: Dictionary = validate_replay_record(last_run)
	if not bool(validation.get("ok", false)):
		var seed_value: Variant = last_run.get("seed")
		return {
			"ok": false,
			"error": str(validation.get("error", "Invalid replay record")),
			"seed": seed_value if typeof(seed_value) == TYPE_INT else 0,
			"dungeon": {},
		}
	_replay_source_override = last_run.duplicate(true)
	var replay_result: Dictionary = start_new_run(last_run["seed"], last_run["config"])
	_replay_source_override = {}
	if bool(replay_result.get("ok", false)):
		replay_result["replay"] = true
		replay_result["replay_source_run_id"] = replay_source_record.get("run_id", "")
	return replay_result


## Validates the versions and timeline of a completed replay record.
func validate_replay_record(record: Dictionary) -> Dictionary:
	if typeof(record) != TYPE_DICTIONARY:
		return {"ok": false, "error": "Invalid replay record: record must be a dictionary"}
	if record.get("status", "") != "completed":
		return {"ok": false, "error": "Invalid replay record: source run is not completed"}
	if not (record.get("config") is Dictionary):
		return {"ok": false, "error": "Invalid replay record: config must be a dictionary"}
	if typeof(record.get("gameplay_version")) != TYPE_INT:
		return {"ok": false, "error": "Invalid replay record: gameplay_version is required and must be an integer"}
	if record["gameplay_version"] != GAMEPLAY_VERSION:
		return {"ok": false, "error": "Invalid replay record: gameplay_version %d does not match current version %d" % [record["gameplay_version"], GAMEPLAY_VERSION]}
	if typeof(record.get("generation_version")) != TYPE_INT:
		return {"ok": false, "error": "Invalid replay record: generation_version must be an integer"}
	var version: int = record["generation_version"]
	var expected_version := _generation_version(record["config"])
	if version != expected_version:
		return {"ok": false, "error": "Invalid replay record: generation_version %d does not match current version %d" % [version, expected_version]}
	if typeof(record.get("seed")) != TYPE_INT:
		return {"ok": false, "error": "Invalid replay record: seed must be an integer"}
	var seed_error := RunConfigValidator.validate_seed(record["seed"])
	if seed_error != "":
		return {"ok": false, "error": "Invalid replay record: " + seed_error}
	var input_version_value: Variant = record.get("input_version", 1)
	if not _is_whole_number(input_version_value):
		return {"ok": false, "error": "Invalid replay record: input_version must be an integer"}
	var input_version: int = int(input_version_value)
	if input_version > SUPPORTED_INPUT_VERSION:
		return {"ok": false, "error": "Unsupported replay input_version %d; supported maximum is %d" % [input_version, SUPPORTED_INPUT_VERSION]}
	if input_version < 1:
		return {"ok": false, "error": "Invalid replay record: input_version must be 1 or 2"}
	if typeof(record.get("tick_rate")) != TYPE_INT:
		return {"ok": false, "error": "Invalid replay record: tick_rate must be an integer"}
	if int(record["tick_rate"]) != 60:
		return {"ok": false, "error": "Invalid replay record: tick_rate must be 60"}
	if not _is_whole_number(record.get("tick_count")):
		return {"ok": false, "error": "Invalid replay record: tick_count must be an integer"}
	var tick_count: int = int(record["tick_count"])
	if tick_count < 0:
		return {"ok": false, "error": "Invalid replay record: tick_count must not be negative"}
	if not (record.get("inputs_by_tick") is Array):
		return {"ok": false, "error": "Invalid replay record: inputs_by_tick must be an array"}
	var inputs: Array = record["inputs_by_tick"]
	if inputs.size() != tick_count:
		return {"ok": false, "error": "Invalid replay record: inputs_by_tick length does not match tick_count"}

	for tick in range(tick_count):
		var entry: Variant = inputs[tick]
		if not (entry is Dictionary):
			return {"ok": false, "error": "Invalid replay record: input at tick %d must be a dictionary" % tick}
		var move: Variant = entry.get("move")
		if not (move is Dictionary):
			return {"ok": false, "error": "Invalid replay record: move at tick %d must be a dictionary" % tick}
		if not _is_whole_number(move.get("x")) or not _is_whole_number(move.get("y")):
			return {"ok": false, "error": "Invalid replay record: move x/y at tick %d must be integers" % tick}
		var move_x: int = int(move["x"])
		var move_y: int = int(move["y"])
		if absi(move_x) > 1 or absi(move_y) > 1:
			return {"ok": false, "error": "Invalid replay record: move x/y at tick %d must be in range -1..1" % tick}
		if typeof(entry.get("attack")) != TYPE_BOOL:
			return {"ok": false, "error": "Invalid replay record: attack at tick %d must be a boolean" % tick}
		if entry.has("dash") and typeof(entry["dash"]) != TYPE_BOOL:
			return {"ok": false, "error": "Invalid replay record: dash at tick %d must be a boolean" % tick}
		if entry.has("aim"):
			var aim: Variant = entry["aim"]
			if not (aim is Dictionary):
				return {"ok": false, "error": "Invalid replay record: aim at tick %d must be a dictionary" % tick}
			if not _is_whole_number(aim.get("x")) or not _is_whole_number(aim.get("y")):
				return {"ok": false, "error": "Invalid replay record: aim x/y at tick %d must be integers" % tick}
			var aim_x: int = int(aim["x"])
			var aim_y: int = int(aim["y"])
			if absi(aim_x) > 1 or absi(aim_y) > 1:
				return {"ok": false, "error": "Invalid replay record: aim x/y at tick %d must be in range -1..1" % tick}
		if entry.has("auto_aim") and typeof(entry.get("auto_aim")) != TYPE_BOOL:
			return {"ok": false, "error": "Invalid replay record: auto_aim at tick %d must be a boolean" % tick}
		if entry.has("aim_assist"):
			var aim_assist_val: Variant = entry.get("aim_assist")
			if not (aim_assist_val is String) or not (aim_assist_val in ["off", "light", "strong"]):
				return {"ok": false, "error": "Invalid replay record: aim_assist at tick %d must be off, light, or strong" % tick}
		if entry.has("aim_vec"):
			var aim_vec: Variant = entry.get("aim_vec")
			if not _is_valid_aim_vec(aim_vec):
				return {"ok": false, "error": "Invalid replay record: aim_vec at tick %d must be a 2-element numeric array" % tick}
		if entry.has("aim_dir"):
			var aim_dir: Variant = entry.get("aim_dir")
			if not _is_valid_aim_dir(aim_dir):
				return {"ok": false, "error": "Invalid replay record: aim_dir at tick %d must be a valid 8-dir vector" % tick}

		if entry.has("skills"):
			var skills_val: Variant = entry["skills"]
			if not (skills_val is Array):
				return {"ok": false, "error": "Invalid replay record: skills at tick %d must be an array" % tick}
			for raw_skill in (skills_val as Array):
				if not (raw_skill is String or raw_skill is StringName) or not ActiveSkillsScript.has_skill(raw_skill):
					return {"ok": false, "error": "Invalid replay record: unknown skill at tick %d" % tick}

	# An absent action list represents a run with no actions.
	var actions: Variant = record.get("actions", [])
	if not (actions is Array):
		return {"ok": false, "error": "Invalid replay record: actions must be an array"}
	var previous_tick := -1
	for i in (actions as Array).size():
		if not _is_valid_action(actions[i], tick_count):
			return {"ok": false, "error": "Invalid replay record: action %d is malformed" % i}
		var tick := int(actions[i]["tick"])
		if tick < previous_tick:
			return {"ok": false, "error": "Invalid replay record: actions must be ordered by tick"}
		previous_tick = tick

	return {"ok": true, "error": ""}


## Records a chest or inventory change against the next gameplay tick. Replay
## applies actions in append order before that tick's movement and attack.
func record_action(tick: int, action: Dictionary) -> bool:
	if current_run.get("status", "") != "in_progress" or not replay_source_record.is_empty():
		return false
	var entry := action.duplicate(true)
	entry["tick"] = tick
	var actions: Array = current_run["actions"]
	if not _is_valid_action(entry, -1) or (not actions.is_empty() and tick < actions.back()["tick"]):
		return false
	actions.append(entry)
	return true


## Actions of the record being replayed, in recorded order.
func get_replay_actions() -> Array:
	var source: Dictionary = replay_source_record if not replay_source_record.is_empty() else last_run
	return source.get("actions", []).duplicate(true)


## [param tick_count] -1 skips the upper bound (run still in progress).
static func _is_valid_action(action: Variant, tick_count: int) -> bool:
	if not (action is Dictionary) or not _is_whole_number(action.get("tick")):
		return false
	var tick := int(action["tick"])
	if tick < 0 or (tick_count >= 0 and tick >= tick_count):
		return false
	var type: Variant = action.get("type")
	if not (type is String):
		return false
	var slot: Variant = action.get("slot")
	var item: Variant = action.get("item")
	var has_item: bool = item is String and not item.is_empty()
	var has_equipment_slot: bool = slot is String and not slot.is_empty()
	var has_hotbar_slot: bool = _is_whole_number(slot) and slot >= 0 and slot < HotbarUI.SLOT_COUNT
	match type:
		"core":
			var index: Variant = action.get("index")
			return _is_whole_number(index) and index >= 0 and index < UpgradeCores.OFFERS_PER_LEVEL
		"buy":
			var shop: Variant = action.get("shop")
			var index: Variant = action.get("index")
			return _is_whole_number(shop) and shop >= 0 and _is_whole_number(index) and index >= 0 and index < 4
		"take", "offer", "take_all":
			var chest: Variant = action.get("chest")
			var index: Variant = action.get("index")
			return _is_whole_number(chest) and chest >= 0 and _is_whole_number(index) \
				and (index == -1 if type == "take_all" else index >= 0)
		"use", "queue_use":
			return has_item
		"flush_uses":
			return true
		"drop":
			return has_item and _is_whole_number(action.get("amount")) and action["amount"] > 0
		"equip":
			return has_item and has_equipment_slot
		"unequip":
			return has_equipment_slot
		"hotbar_assign":
			return has_item and has_hotbar_slot
		"hotbar_use":
			return has_hotbar_slot and typeof(action.get("deferred")) == TYPE_BOOL
	return false


## JSON loads every number as float, so 3.0 counts as a whole number too.
static func _is_whole_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	return typeof(value) == TYPE_FLOAT and absf(value) <= 9_007_199_254_740_991.0 and value == floorf(value)


## Quantizes a normalized aim vector into a clean JSON-serializable [x, y] pair.
static func quantize_aim_vector(vec: Vector2) -> Array:
	if vec.is_zero_approx():
		return [0.0, 0.0]
	var norm := vec.normalized()
	return [
		roundf(norm.x * AIM_VECTOR_QUANTIZE_SCALE) / AIM_VECTOR_QUANTIZE_SCALE,
		roundf(norm.y * AIM_VECTOR_QUANTIZE_SCALE) / AIM_VECTOR_QUANTIZE_SCALE,
	]


static func _normalize_aim_vec_input(aim_value: Variant) -> Array:
	if aim_value is Array and (aim_value as Array).size() == 2:
		var arr := aim_value as Array
		if _is_finite_number(arr[0]) and _is_finite_number(arr[1]):
			return quantize_aim_vector(Vector2(float(arr[0]), float(arr[1])))
	elif aim_value is Vector2:
		return quantize_aim_vector(aim_value as Vector2)
	elif aim_value is Vector2i:
		var dir := aim_value as Vector2i
		return quantize_aim_vector(Vector2(dir))
	elif aim_value is Dictionary:
		var dict := aim_value as Dictionary
		if _is_finite_number(dict.get("x")) and _is_finite_number(dict.get("y")):
			return quantize_aim_vector(Vector2(float(dict["x"]), float(dict["y"])))
	return [0.0, 0.0]


static func _is_finite_number(value: Variant) -> bool:
	var t := typeof(value)
	if t == TYPE_INT:
		return true
	if t == TYPE_FLOAT:
		return is_finite(float(value))
	return false


static func _is_valid_aim_vec(value: Variant) -> bool:
	if not (value is Array):
		return false
	var arr := value as Array
	if arr.size() != 2:
		return false
	return _is_finite_number(arr[0]) and _is_finite_number(arr[1])


static func _is_valid_aim_dir(value: Variant) -> bool:
	if value is Vector2i:
		var v := value as Vector2i
		return absi(v.x) <= 1 and absi(v.y) <= 1
	if value is Dictionary:
		var d := value as Dictionary
		if not _is_whole_number(d.get("x")) or not _is_whole_number(d.get("y")):
			return false
		return absi(int(d["x"])) <= 1 and absi(int(d["y"])) <= 1
	return false


## Records one normalized live/replay input snapshot at a fixed tick.
## Returns false and leaves the run unchanged when no run is in progress or the
## tick/input shape is invalid.
func record_input(tick: int, input: Dictionary) -> bool:
	if current_run.is_empty():
		return false
	if tick < 0 or not input is Dictionary:
		return false

	var movement: Variant = input.get("move", {})
	var normalized_move := {"x": 0, "y": 0}
	if movement is Dictionary:
		if not _is_whole_number(movement.get("x")) or not _is_whole_number(movement.get("y")):
			return false
		normalized_move = {
			"x": int(movement.get("x", 0)),
			"y": int(movement.get("y", 0)),
		}
	elif movement is Vector2i:
		normalized_move = {
			"x": int((movement as Vector2i).x),
			"y": int((movement as Vector2i).y),
		}
	elif not movement is Dictionary:
		return false

	if not _is_whole_number(normalized_move["x"]) or not _is_whole_number(normalized_move["y"]):
		return false
	var move_x: int = int(normalized_move["x"])
	var move_y: int = int(normalized_move["y"])
	if absi(move_x) > 1 or absi(move_y) > 1:
		return false
	normalized_move = {"x": move_x, "y": move_y}

	if input.has("attack") and typeof(input["attack"]) != TYPE_BOOL:
		return false
	var dash_pressed: bool = false
	if input.has("dash"):
		if typeof(input["dash"]) != TYPE_BOOL:
			return false
		dash_pressed = bool(input["dash"])

	var normalized_aim := {"x": 0, "y": 0}
	if input.has("aim"):
		var aim_value: Variant = input["aim"]
		if aim_value is Dictionary:
			if not _is_whole_number(aim_value.get("x")) or not _is_whole_number(aim_value.get("y")):
				return false
			var aim_x: int = int(aim_value["x"])
			var aim_y: int = int(aim_value["y"])
			if absi(aim_x) > 1 or absi(aim_y) > 1:
				return false
			normalized_aim = {"x": aim_x, "y": aim_y}
		elif aim_value is Vector2i:
			var aim_vector: Vector2i = aim_value as Vector2i
			if absi(aim_vector.x) > 1 or absi(aim_vector.y) > 1:
				return false
			normalized_aim = {"x": aim_vector.x, "y": aim_vector.y}
		else:
			return false

	var aim_source: Variant = input.get("aim_vec", null)
	if aim_source == null and input.has("aim_dir"):
		aim_source = input.get("aim_dir")
	var normalized_aim_vec: Array = _normalize_aim_vec_input(aim_source)

	var normalized := {
		"move": normalized_move,
		"attack": bool(input.get("attack", false)),
		"dash": dash_pressed,
		"aim": normalized_aim,
	}
	# Free-aim fields are only stored when used, so idle ticks keep the compact format.
	if not (is_zero_approx(float(normalized_aim_vec[0])) and is_zero_approx(float(normalized_aim_vec[1]))):
		normalized["aim_vec"] = normalized_aim_vec
	if bool(input.get("auto_aim", false)):
		normalized["auto_aim"] = true
	var aim_assist_raw: Variant = input.get("aim_assist", "")
	if aim_assist_raw is String and not (aim_assist_raw as String).is_empty():
		var mode := (aim_assist_raw as String).strip_edges().to_lower()
		if not (mode in ["off", "light", "strong"]):
			return false
		normalized["aim_assist"] = mode
	var normalized_skills: Array[String] = []
	if input.has("skills"):
		var raw_skills: Variant = input["skills"]
		if not (raw_skills is Array):
			return false
		for raw_skill in (raw_skills as Array):
			if not (raw_skill is String or raw_skill is StringName):
				return false
			var normalized_skill_id := ActiveSkillsScript.normalize_skill_id(raw_skill)
			if normalized_skill_id == &"":
				return false
			var skill_str := String(normalized_skill_id)
			if not normalized_skills.has(skill_str):
				normalized_skills.append(skill_str)
	elif input.has("skill") and input["skill"] != null and str(input["skill"]) != "":
		var raw_single: Variant = input["skill"]
		if not (raw_single is String or raw_single is StringName):
			return false
		var single_id := ActiveSkillsScript.normalize_skill_id(raw_single)
		if single_id == &"":
			return false
		normalized_skills.append(String(single_id))
	if not normalized_skills.is_empty():
		normalized["skills"] = normalized_skills
	# The run owns this array. Replay and saved records take their own copies.
	var inputs: Array = current_run.get("inputs_by_tick", [])
	if inputs.size() <= tick:
		var previous_size: int = inputs.size()
		inputs.resize(tick + 1)
		for index in range(previous_size, tick + 1):
			inputs[index] = {
				"move": {"x": 0, "y": 0},
				"attack": false,
				"dash": false,
				"aim": {"x": 0, "y": 0},
			}
	inputs[tick] = normalized
	current_run["inputs_by_tick"] = inputs
	if not replay_source_record.is_empty():
		current_run["tick_count"] = tick + 1
	else:
		current_run["tick_count"] = maxi(
			int(current_run.get("tick_count", 0)),
			tick + 1
		)
	return true


## Convenience API for callers that already have movement and attack-edge values.
func record_tick_input(
	tick: int,
	movement: Vector2i,
	attack_pressed: bool = false,
	dash_pressed: bool = false,
	aim_dir: Vector2i = Vector2i.ZERO,
	aim_input: Variant = Vector2.ZERO,
	auto_aim: bool = false,
	aim_assist: String = "",
	skills: Array = []
) -> bool:
	var payload := {
		"move": {"x": movement.x, "y": movement.y},
		"attack": attack_pressed,
		"dash": dash_pressed,
		"aim": {"x": aim_dir.x, "y": aim_dir.y},
		"aim_vec": aim_input,
		"auto_aim": auto_aim,
		"aim_assist": aim_assist,
	}
	if not skills.is_empty():
		payload["skills"] = skills
	return record_input(tick, payload)


func get_replay_inputs() -> Array:
	if not replay_source_record.is_empty():
		return replay_source_record.get("inputs_by_tick", []).duplicate(true)
	return last_run.get("inputs_by_tick", []).duplicate(true)


func get_replay_source_record() -> Dictionary:
	return replay_source_record.duplicate(true)


func load_last_run() -> Dictionary:
	if records_dir.is_empty():
		return {"ok": false, "error": "Records directory is empty"}
	var loaded: Dictionary = _repository().load_last_run()
	if loaded.is_empty():
		return {"ok": false, "error": "No saved run"}
	if loaded.get("status", "") == "completed":
		last_run = loaded
	return {"ok": true, "error": "", "record": loaded}


## Drops the run in progress without a result, e.g. when the player starts a
## new game from the menu mid-run. The record is saved with status
## "abandoned"; run_ended is not emitted, so no result popup appears, and an
## abandoned run can never be replayed (validate_replay_record needs completed).
## Returns {"ok": bool, "error": String}; ok with no run in progress.
func abandon_run() -> Dictionary:
	if current_run.is_empty():
		return {"ok": true, "error": ""}
	var abandoned := current_run.duplicate(true)
	abandoned["status"] = "abandoned"
	abandoned["won"] = false
	abandoned["reason"] = "abandoned"
	var save_error := _repository().update(abandoned)
	if save_error != "":
		return {"ok": false, "error": save_error}
	if last_run.get("run_id", "") == abandoned["run_id"]:
		last_run = abandoned
	current_run = {}
	return {"ok": true, "error": ""}


## Undo for abandon_run() when the replacement run could not start: the
## previous run continues in memory and is saved as in progress again.
func restore_abandoned_run(record: Dictionary) -> void:
	if record.is_empty() or not current_run.is_empty():
		return
	current_run = record.duplicate(true)
	current_floor = int(current_run.get("floor", 1))
	if last_run.get("run_id", "") == current_run.get("run_id", ""):
		last_run = current_run
	_repository().update(current_run)


## Marks the current run as completed. The run is only cleared and run_ended
## only emitted after the completed record is saved; if saving fails, the run
## stays in progress and end_run can be called again.
## Returns {"ok": bool, "error": String}.
func end_run(won: bool, reason: String) -> Dictionary:
	if current_run.is_empty():
		return {"ok": false, "error": "No run in progress"}
	var finished := current_run.duplicate(true)
	_trim_to_tick_count(finished)
	finished["status"] = "completed"
	finished["won"] = won
	finished["reason"] = reason
	var save_error := _repository().update(finished)
	if save_error != "":
		return {"ok": false, "error": save_error}
	current_run = {}
	last_run = finished
	_checkpoint_repository().clear_checkpoint()
	run_ended.emit(won, reason)
	return {"ok": true, "error": ""}


## A replay copies the source's inputs before it starts; if it ends sooner than
## the source, the extra inputs (and actions) past tick_count are dropped so the
## replay record itself passes validate_replay_record.
static func _trim_to_tick_count(record: Dictionary) -> void:
	var tick_count := int(record.get("tick_count", 0))
	var inputs: Array = record.get("inputs_by_tick", [])
	if inputs.size() > tick_count:
		inputs.resize(tick_count)
		record["inputs_by_tick"] = inputs
	var kept: Array = []
	for action in record.get("actions", []):
		if action is Dictionary and int(action.get("tick", 0)) < tick_count:
			kept.append(action)
	record["actions"] = kept


func _with_defaults(config: Dictionary) -> Dictionary:
	var run_config := config.duplicate(true)
	if not run_config.has("max_attempts"):
		run_config["max_attempts"] = DungeonGenerator.DEFAULT_MAX_ATTEMPTS
	return run_config


## Returns {"dungeon": Dictionary, "error": String}; error is empty on success.
func _generate_valid_dungeon(run_seed: int, run_config: Dictionary) -> Dictionary:
	var room_grid: bool = run_config.get("layout", "") == RoomGridGenerator.LAYOUT
	var dungeon: Dictionary
	if room_grid:
		dungeon = RoomGridGenerator.generate_dungeon(run_seed, run_config)
	else:
		dungeon = DungeonGenerator.generate_dungeon(run_seed, run_config)
	if not dungeon["ok"]:
		return {"dungeon": {}, "error": "Generation failed: %s" % dungeon["error_message"]}
	var check: Dictionary
	if room_grid:
		check = RoomGridGenerator.validate_dungeon(dungeon, run_config)
	else:
		check = DungeonGenerator.validate_dungeon(dungeon, run_config)
	if not check["valid"]:
		return {"dungeon": {}, "error": "Generated dungeon is invalid: %s" % ", ".join(check["errors"])}
	return {"dungeon": dungeon, "error": ""}


func _new_record(run_seed: int, run_config: Dictionary, now: int) -> Dictionary:
	var run_id := "%d_%d" % [now, run_seed]
	var record := {
		"run_id": run_id,
		"seed": run_seed,
		"config": run_config,
		"input_version": SUPPORTED_INPUT_VERSION,
		"generation_version": _generation_version(run_config),
		"gameplay_version": GAMEPLAY_VERSION,
		"created_at": now,
		"expires_at": now + RECORD_RETENTION_DAYS * SECONDS_PER_DAY,
		"status": "in_progress",
		"won": false,
		"reason": "",
		"tick_rate": 60,
		"tick_count": 0,
		"inputs_by_tick": [],
		"actions": [],
		"replay_source_run_id": "",
		"floor": 1,
	}
	if not _replay_source_override.is_empty():
		record["run_id"] = "%s_replay_%s" % [
			run_id,
			str(_replay_source_override.get("run_id", "source")),
		]
		record["tick_rate"] = int(_replay_source_override.get("tick_rate", 60))
		record["tick_count"] = int(_replay_source_override.get("tick_count", 0))
		record["inputs_by_tick"] = _replay_source_override.get("inputs_by_tick", []).duplicate(true)
		record["actions"] = _replay_source_override.get("actions", []).duplicate(true)
		record["replay_source_run_id"] = str(_replay_source_override.get("run_id", ""))
	var base_id: String = record["run_id"]
	var suffix := 1
	while (
		FileAccess.file_exists(records_dir.path_join(record["run_id"] + ".json"))
		or record["run_id"] == str(current_run.get("run_id", ""))
		or record["run_id"] == str(last_run.get("run_id", ""))
	):
		record["run_id"] = "%s_%d" % [base_id, suffix]
		suffix += 1
	return record


## Version of the generator that the config selects (BSP or room-grid).
func _generation_version(run_config: Dictionary) -> int:
	if run_config.get("layout", "") == RoomGridGenerator.LAYOUT:
		return RoomGridGenerator.GENERATOR_VERSION
	return GENERATION_VERSION


## Saves an active floor-start checkpoint for Continue.
## Trims inputs and actions strictly to tick < checkpoint_tick (Decision 3).
## Write failures preserve the previous valid checkpoint and do not interrupt play.
func save_floor_checkpoint(checkpoint_tick: int, summary: Dictionary) -> Dictionary:
	if current_run.get("status", "") != "in_progress" or not replay_source_record.is_empty():
		return {"ok": false, "error": "No live run in progress", "checkpoint": {}}
	var safe_tick := maxi(0, checkpoint_tick)
	var trimmed_inputs: Array = []
	var source_inputs: Array = current_run.get("inputs_by_tick", [])
	var input_limit := mini(source_inputs.size(), safe_tick)
	for i in range(input_limit):
		trimmed_inputs.append(source_inputs[i].duplicate(true))
	var trimmed_actions: Array = []
	for action in current_run.get("actions", []):
		if action is Dictionary and int(action.get("tick", -1)) >= 0 and int(action.get("tick", -1)) < safe_tick:
			trimmed_actions.append(action.duplicate(true))

	var checkpoint_summary := {
		"floor": int(summary.get("floor", current_floor)),
		"hp": int(summary.get("hp", 0)),
		"coins": int(summary.get("coins", 0)),
		"seed": int(summary.get("seed", current_run["seed"])),
	}
	var checkpoint := {
		"schema_version": ActiveCheckpointRepository.SCHEMA_VERSION,
		"run_id": str(current_run["run_id"]),
		"seed": int(current_run["seed"]),
		"config": current_run["config"].duplicate(true),
		"input_version": int(current_run.get("input_version", SUPPORTED_INPUT_VERSION)),
		"generation_version": int(current_run.get("generation_version", _generation_version(current_run["config"]))),
		"gameplay_version": int(current_run.get("gameplay_version", GAMEPLAY_VERSION)),
		"tick_rate": int(current_run.get("tick_rate", 60)),
		"checkpoint_tick": safe_tick,
		"floor": int(current_floor),
		"summary": checkpoint_summary,
		"inputs_by_tick": trimmed_inputs,
		"actions": trimmed_actions,
		"saved_at": int(clock.call()),
	}
	var save_error := _checkpoint_repository().save_checkpoint(checkpoint)
	if save_error != "":
		return {"ok": false, "error": save_error, "checkpoint": {}}
	return {"ok": true, "error": "", "checkpoint": checkpoint}


## Public Continue query API (Decision 2).
## Returns {"available": bool, "summary": Dictionary, "reason": String}.
func get_continue_info() -> Dictionary:
	var repo := _checkpoint_repository()
	var checkpoint := repo.load_checkpoint(GAMEPLAY_VERSION, -1)
	if checkpoint.is_empty():
		return {"available": false, "summary": {}, "reason": "No valid unfinished run."}
	var expected_gen := _generation_version(checkpoint.get("config", {}))
	var check := ActiveCheckpointRepository.validate_checkpoint(checkpoint, GAMEPLAY_VERSION, expected_gen)
	if not bool(check["ok"]):
		return {"available": false, "summary": {}, "reason": str(check["error"])}
	return {
		"available": true,
		"summary": (checkpoint["summary"] as Dictionary).duplicate(true),
		"reason": "",
	}


## Public Continue execution API (Decision 2).
## Starts a replay run using the trimmed active checkpoint without overwriting
## last_run.json. Returns {"ok": true, "completed": false, "checkpoint": ...}
## on start, or {"ok": false, "error": String} on failure.
func begin_continue() -> Dictionary:
	var repo := _checkpoint_repository()
	var checkpoint := repo.load_checkpoint(GAMEPLAY_VERSION, -1)
	if checkpoint.is_empty():
		return {"ok": false, "error": "No valid unfinished run."}
	var expected_gen := _generation_version(checkpoint.get("config", {}))
	var check := ActiveCheckpointRepository.validate_checkpoint(checkpoint, GAMEPLAY_VERSION, expected_gen)
	if not bool(check["ok"]):
		return {"ok": false, "error": str(check["error"])}

	var replay_record := {
		"run_id": str(checkpoint["run_id"]),
		"seed": int(checkpoint["seed"]),
		"config": (checkpoint["config"] as Dictionary).duplicate(true),
		"input_version": int(checkpoint.get("input_version", SUPPORTED_INPUT_VERSION)),
		"generation_version": int(checkpoint["generation_version"]),
		"gameplay_version": int(checkpoint["gameplay_version"]),
		"tick_rate": int(checkpoint["tick_rate"]),
		"tick_count": int(checkpoint["checkpoint_tick"]),
		"inputs_by_tick": (checkpoint["inputs_by_tick"] as Array).duplicate(true),
		"actions": (checkpoint["actions"] as Array).duplicate(true),
		"floor": 1,
	}
	_replay_source_override = replay_record
	var start_result := start_new_run(int(checkpoint["seed"]), checkpoint["config"], true)
	_replay_source_override = {}
	if not bool(start_result.get("ok", false)):
		return {"ok": false, "error": str(start_result.get("error", "Unable to restore unfinished run."))}
	return {"ok": true, "completed": false, "checkpoint": checkpoint}


## Clears the active floor-start checkpoint file(s).
func clear_active_checkpoint() -> String:
	return _checkpoint_repository().clear_checkpoint()


func _repository() -> RunRecordRepository:
	return RunRecordRepository.new(records_dir)


func _checkpoint_repository() -> ActiveCheckpointRepository:
	return ActiveCheckpointRepository.new(records_dir)


func _rejected(run_seed: int, error: String) -> Dictionary:
	return {"ok": false, "error": error, "seed": run_seed, "dungeon": {}}
