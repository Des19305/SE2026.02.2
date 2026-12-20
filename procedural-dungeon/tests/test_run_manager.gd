extends "res://tests/test_case.gd"
## Characterization tests for RunManager.start_new_run / replay_last_run / end_run.
## They pin the observable behavior (result dictionary, error messages, signals,
## files written) so the start_new_run refactoring can be checked against them.

const RunManager := preload("res://scripts/run_management/run_manager.gd")
const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")
const RunRecordRepository := preload("res://scripts/run_management/run_record_repository.gd")

const CONFIG := {
	"width": 50,
	"height": 50,
	"min_rooms": 8,
	"max_rooms": 12,
	"min_room_size": 5,
	"max_room_size": 10,
}
const RETENTION_SECONDS := 70 * 86400

var manager: Node
var records_dir: String
var started_events: Array = []
var ended_events: Array = []


func before_each() -> void:
	records_dir = "user://test_runs/%d" % Time.get_ticks_usec()
	manager = RunManager.new()
	manager.records_dir = records_dir
	manager.run_started.connect(func(seed_value, dungeon): started_events.append([seed_value, dungeon]))
	manager.run_ended.connect(func(won, reason): ended_events.append([won, reason]))


func after_each() -> void:
	manager.free()
	_remove_dir("user://test_runs")


# --- happy path -------------------------------------------------------------

func test_recording_appends_in_place_and_preserves_sparse_tick_format() -> void:
	manager.start_new_run(42, CONFIG)
	var inputs: Array = manager.current_run["inputs_by_tick"]
	var actions: Array = manager.current_run["actions"]
	check(manager.record_tick_input(10000, Vector2i.LEFT, true), "record a tick after a gap")
	check(manager.record_tick_input(10001, Vector2i.RIGHT), "append the next tick")
	check(manager.record_action(10001, {"type": "take_all", "chest": 2, "index": -1}), "record an action")
	check(is_same(inputs, manager.current_run["inputs_by_tick"]), "the input log keeps the same buffer")
	check(is_same(actions, manager.current_run["actions"]), "the action log keeps the same buffer")
	var recorded: Array = manager.get_replay_inputs()
	check_eq(recorded.size(), 10002, "ticks remain a dense array")
	check_eq(recorded[9999], {
		"move": {"x": 0, "y": 0}, "attack": false, "dash": false, "aim": {"x": 0, "y": 0},
	}, "gaps contain idle inputs")
	check_eq(recorded[10000], {
		"move": {"x": -1, "y": 0}, "attack": true, "dash": false, "aim": {"x": 0, "y": 0},
	}, "saved input format")
	recorded[10000]["move"]["x"] = 0
	check_eq(manager.current_run["inputs_by_tick"][10000]["move"]["x"], -1, "replay getter returns a deep copy")


func test_start_returns_valid_dungeon_and_emits_signal() -> void:
	var result: Dictionary = manager.start_new_run(42, CONFIG)
	check(result["ok"], "start failed: %s" % result["error"])
	check_eq(result["error"], "", "error")
	check_eq(result["seed"], 42, "seed")
	check(result["dungeon"]["ok"], "dungeon not ok")
	check_eq(started_events.size(), 1, "run_started count")
	check_eq(started_events[0][0], 42, "run_started seed")


func test_start_writes_run_record_with_70_day_retention() -> void:
	manager.start_new_run(42, CONFIG)
	var record: Dictionary = manager.current_run
	var path := records_dir.path_join(record["run_id"] + ".json")
	check(FileAccess.file_exists(path), "run record file missing")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check_eq(int(saved["seed"]), 42, "saved seed")
	check_eq(saved["status"], "in_progress", "saved status")
	check_eq(int(saved["generation_version"]), 1, "generation_version")
	check_eq(int(saved["expires_at"]) - int(saved["created_at"]), RETENTION_SECONDS, "retention")
	check_eq(int(saved["config"]["max_attempts"]), 10, "default max_attempts stored")
	check(FileAccess.file_exists(records_dir.path_join("last_run.json")), "last_run.json missing")


func test_caller_config_is_not_mutated() -> void:
	var config := CONFIG.duplicate()
	manager.start_new_run(42, config)
	check(not config.has("max_attempts"), "start_new_run must copy the config")


# --- validation -------------------------------------------------------------

func test_rejects_negative_seed() -> void:
	_expect_rejected(manager.start_new_run(-1, CONFIG), "Seed must be non-negative")


func test_rejects_missing_config_key() -> void:
	var config := CONFIG.duplicate()
	config.erase("min_rooms")
	_expect_rejected(manager.start_new_run(1, config), "Missing config key: min_rooms")


func test_rejects_non_integer_config_value() -> void:
	var config := CONFIG.duplicate()
	config["width"] = 50.0
	_expect_rejected(manager.start_new_run(1, config), "Config key width must be an integer")


func test_rejects_out_of_range_size() -> void:
	var config := CONFIG.duplicate()
	config["height"] = 201
	_expect_rejected(manager.start_new_run(1, config), "Dungeon size must be between 20 and 200 tiles")


func test_rejects_invalid_room_count_range() -> void:
	var config := CONFIG.duplicate()
	config["min_rooms"] = 13
	_expect_rejected(manager.start_new_run(1, config), "Room count range is invalid")


func test_rejects_fewer_than_two_rooms() -> void:
	var config := CONFIG.duplicate()
	config["min_rooms"] = 1
	_expect_rejected(manager.start_new_run(1, config), "Room count range is invalid")


func test_rejects_rooms_smaller_than_three_tiles() -> void:
	var config := CONFIG.duplicate()
	config["min_room_size"] = 2
	_expect_rejected(manager.start_new_run(1, config), "Room size range is invalid")


func test_accepts_smallest_supported_dungeon() -> void:
	var config := {"width": 20, "height": 20, "min_rooms": 2, "max_rooms": 4, "min_room_size": 3, "max_room_size": 5}
	var result: Dictionary = manager.start_new_run(1, config)
	check(result["ok"], "20x20 should be accepted: %s" % result["error"])


func test_rejects_invalid_room_size_range() -> void:
	var config := CONFIG.duplicate()
	config["min_room_size"] = 11
	_expect_rejected(manager.start_new_run(1, config), "Room size range is invalid")


func test_rejects_rooms_that_do_not_fit() -> void:
	var config := CONFIG.duplicate()
	config["width"] = 20
	config["max_room_size"] = 11
	_expect_rejected(manager.start_new_run(1, config), "Rooms do not fit in the dungeon")


func test_rejects_start_while_run_in_progress() -> void:
	manager.start_new_run(1, CONFIG)
	var result: Dictionary = manager.start_new_run(2, CONFIG)
	check(not result["ok"], "second start should fail")
	check_eq(result["error"], "A run is already in progress", "error")
	check_eq(started_events.size(), 1, "run_started count")


# --- business rules ---------------------------------------------------------

func test_generation_failure_starts_no_run() -> void:
	var config := CONFIG.duplicate()
	config["width"] = 20
	config["height"] = 20
	config["min_rooms"] = 12
	config["max_room_size"] = 5
	var result: Dictionary = manager.start_new_run(1, config)
	check(not result["ok"], "expected failure")
	check(result["error"].begins_with("Generation failed: No valid dungeon after 10 attempts"), "error was: %s" % result["error"])
	check(manager.current_run.is_empty(), "current_run must stay empty")
	check(not DirAccess.dir_exists_absolute(records_dir), "no record may be written")
	check_eq(started_events.size(), 0, "run_started count")


func test_replay_preserves_custom_config_seed_and_layout() -> void:
	var custom_config := {
		"width": 30,
		"height": 24,
		"min_rooms": 3,
		"max_rooms": 5,
		"min_room_size": 4,
		"max_room_size": 6,
	}
	var first: Dictionary = manager.start_new_run(123456, custom_config)
	check(first["ok"], "custom run failed: %s" % first["error"])
	var effective_config: Dictionary = manager.last_run["config"].duplicate(true)
	manager.end_run(false, "player died")
	var replay: Dictionary = manager.replay_last_run()
	check(replay["ok"], "replay failed: %s" % replay["error"])
	check_eq(replay["seed"], 123456, "replay seed")
	check_eq(manager.last_run["seed"], 123456, "stored replay seed")
	check_eq(manager.last_run["config"], effective_config, "effective replay config")
	check_eq(manager.last_run["config"]["width"], 30, "custom width")
	check_eq(manager.last_run["config"]["height"], 24, "custom height")
	check_eq(manager.last_run["config"]["min_rooms"], 3, "custom min_rooms")
	check_eq(manager.last_run["config"]["max_rooms"], 5, "custom max_rooms")
	check_eq(manager.last_run["config"]["min_room_size"], 4, "custom min_room_size")
	check_eq(manager.last_run["config"]["max_room_size"], 6, "custom max_room_size")
	check_eq(manager.last_run["config"]["max_attempts"], DungeonGenerator.DEFAULT_MAX_ATTEMPTS, "default max_attempts")
	check_eq(replay["dungeon"]["tiles"], first["dungeon"]["tiles"], "replay tiles")
	check_eq(replay["dungeon"]["rooms"], first["dungeon"]["rooms"], "replay rooms")
	check_eq(replay["dungeon"]["start_cell"], first["dungeon"]["start_cell"], "replay start_cell")
	check_eq(replay["dungeon"]["boss_cell"], first["dungeon"]["boss_cell"], "replay boss_cell")


func test_replay_preserves_legacy_four_tile_corridors() -> void:
	var legacy_config := Main.DEFAULT_RUN_CONFIG.duplicate()
	legacy_config["corridor_length"] = 4
	legacy_config.erase("variable_room_shapes")
	legacy_config.erase("shop_rooms")
	check_eq(Main.DEFAULT_RUN_CONFIG["corridor_length"], 2, "new runs use short corridors")
	check_eq(RoomGridGenerator.DEFAULT_CONFIG["corridor_length"], 2, "generator uses short corridors")
	check_eq(Main.DEFAULT_RUN_CONFIG["corridor_width"], 3, "corridor width is unchanged")
	var first: Dictionary = manager.start_new_run(42, legacy_config)
	check(first["ok"], "old config starts")
	check_eq(first["dungeon"]["width"], 91, "legacy map width")
	check_eq(first["dungeon"]["height"], 71, "legacy map height")
	check(manager.end_run(false, "test replay")["ok"], "save legacy config")
	manager.last_run = {}
	check(manager.load_last_run().get("ok", false), "reload the stored record")
	var replay: Dictionary = manager.replay_last_run()
	check(replay["ok"], "legacy record replays")
	check_eq(manager.current_run["config"]["corridor_length"], 4, "saved length wins over default")
	check_eq(replay["dungeon"]["tiles"], first["dungeon"]["tiles"], "legacy tiles reproduce exactly")
	check_eq(replay["dungeon"]["doors"], first["dungeon"]["doors"], "legacy door cells reproduce exactly")


func test_failed_new_run_preserves_previous_last_run() -> void:
	var first: Dictionary = manager.start_new_run(77, CONFIG)
	check(first["ok"], "valid run failed: %s" % first["error"])
	check(manager.end_run(false, "player died")["ok"], "end valid run failed")
	var retained_last_run: Dictionary = manager.last_run.duplicate(true)

	var invalid_config := CONFIG.duplicate()
	invalid_config["width"] = 201
	var failed: Dictionary = manager.start_new_run(88, invalid_config)
	check(not failed["ok"], "invalid run should fail")
	check_eq(manager.last_run, retained_last_run, "failed run leaves last_run unchanged")

	var replay: Dictionary = manager.replay_last_run()
	check(replay["ok"], "retained last_run replay failed: %s" % replay["error"])
	check_eq(replay["seed"], retained_last_run["seed"], "replay retained seed")
	check_eq(replay["dungeon"]["tiles"], first["dungeon"]["tiles"], "replay retained tiles")
	check_eq(replay["dungeon"]["rooms"], first["dungeon"]["rooms"], "replay retained rooms")
	check_eq(replay["dungeon"]["start_cell"], first["dungeon"]["start_cell"], "replay retained start_cell")
	check_eq(replay["dungeon"]["boss_cell"], first["dungeon"]["boss_cell"], "replay retained boss_cell")


func test_replay_without_previous_run_fails() -> void:
	var result: Dictionary = manager.replay_last_run()
	check(not result["ok"], "expected failure")
	check_eq(result["error"], "No previous run to replay", "error")


func test_replay_requires_current_integer_gameplay_version() -> void:
	check(manager.start_new_run(42, CONFIG)["ok"], "source starts")
	check(manager.end_run(false, "test")["ok"], "source completes")
	var original: Dictionary = RunRecordRepository.new(records_dir).load_last_run()
	var version: Variant = original.get("gameplay_version")
	var current_version := RunManager.GAMEPLAY_VERSION
	check(typeof(version) == TYPE_INT, "gameplay version loads as an integer")
	check_eq(version, current_version, "current gameplay version is saved")
	check(manager.validate_replay_record(original)["ok"], "saved version is accepted")
	for invalid in [null, current_version - 1, current_version + 1, str(current_version), current_version + 0.5]:
		manager.last_run = original.duplicate(true)
		if invalid == null:
			manager.last_run.erase("gameplay_version")
		else:
			manager.last_run["gameplay_version"] = invalid
		var replay: Dictionary = manager.replay_last_run()
		check(not replay["ok"], "invalid gameplay version %s is rejected" % [invalid])
		check(String(replay["error"]).contains("gameplay_version"), "error names gameplay_version")
		check_eq(started_events.size(), 1, "incompatible run never starts")
		if not manager.current_run.is_empty():
			manager.abandon_run()


func test_seed_range_matches_seed_utils_on_start_and_replay() -> void:
	for seed_value in [SeedUtils.MAX_SEED + 1, 9_007_199_254_740_992]:
		var rejected: Dictionary = manager.start_new_run(seed_value, CONFIG)
		check(not rejected["ok"], "out-of-range seed %d cannot start" % seed_value)
		check_eq(rejected["error"], SeedUtils.ERR_TOO_LARGE, "start reports the seed limit")
		if rejected["ok"]:
			manager.abandon_run()
	check(manager.start_new_run(SeedUtils.MAX_SEED, CONFIG)["ok"], "maximum supported seed starts")
	check(manager.end_run(false, "test")["ok"], "maximum supported seed saves")
	var repo := RunRecordRepository.new(records_dir)
	var loaded := repo.load_last_run()
	check_eq(loaded["seed"], SeedUtils.MAX_SEED, "maximum supported seed round-trips")
	manager.last_run = loaded
	var replay: Dictionary = manager.replay_last_run()
	check(replay["ok"], "maximum supported seed replays")
	check_eq(replay["seed"], SeedUtils.MAX_SEED, "replay uses the exact seed")
	for invalid_seed in [-1, SeedUtils.MAX_SEED + 1, 9_007_199_254_740_992]:
		loaded["seed"] = invalid_seed
		var validation: Dictionary = manager.validate_replay_record(loaded)
		check(not validation["ok"], "out-of-range seed %d cannot replay" % invalid_seed)
		var reason := "Seed must be non-negative" if invalid_seed < 0 else SeedUtils.ERR_TOO_LARGE
		check_eq(validation["error"], "Invalid replay record: " + reason, "replay error names the seed limit")


func test_unfinished_runs_preserve_completed_record_even_with_same_seed() -> void:
	manager.clock = func() -> int: return 1000
	check(manager.start_new_run(42, CONFIG)["ok"], "source starts")
	check(manager.end_run(false, "test")["ok"], "source completes")
	var completed: Dictionary = manager.last_run.duplicate(true)
	var repo := RunRecordRepository.new(records_dir)
	check(manager.start_new_run(42, CONFIG)["ok"], "another run starts in the same second")
	check_eq(manager.last_run, completed, "last completed run stays available in memory")
	check_eq(repo.load_last_run(), completed, "starting keeps the completed record on disk")
	check_eq(repo.load_run(completed["run_id"]), completed, "starting preserves its individual record")
	check(manager.abandon_run()["ok"], "unfinished run can be abandoned")
	check_eq(repo.load_last_run(), completed, "abandoning preserves the completed record on disk")
	check_eq(repo.load_run(completed["run_id"]), completed, "abandoning preserves its individual record")


func test_replay_rejects_incompatible_generation_version() -> void:
	for config: Dictionary in [CONFIG, Main.DEFAULT_RUN_CONFIG]:
		var version := (RoomGridGenerator.GENERATOR_VERSION if config.has("layout")
			else DungeonGenerator.GENERATOR_VERSION)
		check(manager.start_new_run(42, config)["ok"], "source run starts")
		check(manager.end_run(false, "version test")["ok"], "source run ends")
		check_eq(manager.last_run["generation_version"], version, "record uses the selected generator's version")
		check(manager.validate_replay_record(manager.last_run)["ok"], "matching version is accepted")
		var incompatible := version + 1
		manager.last_run["generation_version"] = incompatible
		var validation: Dictionary = manager.validate_replay_record(manager.last_run)
		var error := "Invalid replay record: generation_version %d does not match current version %d" % [incompatible, version]
		check(not validation["ok"], "version mismatch must fail validation")
		check_eq(validation["error"], error, "validation reports both versions")
		var replay: Dictionary = manager.replay_last_run()
		check(not replay["ok"], "version mismatch must prevent replay")
		check_eq(replay["error"], error, "replay forwards the version error")
		check(manager.current_run.is_empty(), "mismatched replay must not start a run")
		if not manager.current_run.is_empty():
			manager.end_run(false, "unexpected replay")
		manager.last_run.erase("generation_version")
		check(not manager.validate_replay_record(manager.last_run)["ok"], "missing version prevents replay")


func test_replay_record_validation_rejects_invalid_metadata_and_inputs() -> void:
	manager.start_new_run(42, CONFIG)
	manager.record_tick_input(0, Vector2i.RIGHT, true)
	manager.end_run(false, "validation test")

	var missing_tick_rate: Dictionary = manager.last_run.duplicate(true)
	missing_tick_rate.erase("tick_rate")
	manager.last_run = missing_tick_rate
	var missing_rate_result: Dictionary = manager.replay_last_run()
	check(not missing_rate_result["ok"], "missing tick_rate should reject replay")
	check(missing_rate_result["error"].begins_with("Invalid replay record"), "missing tick_rate should report replay validation")

	var bad_count: Dictionary = manager.last_run.duplicate(true)
	bad_count["tick_rate"] = 60
	bad_count["tick_count"] = 2
	bad_count["inputs_by_tick"] = [{"move": {"x": 1, "y": 0}, "attack": false}]
	manager.last_run = bad_count
	var bad_count_result: Dictionary = manager.replay_last_run()
	check(not bad_count_result["ok"], "tick_count mismatch should reject replay")

	var bad_move: Dictionary = manager.last_run.duplicate(true)
	bad_move["tick_count"] = 1
	bad_move["inputs_by_tick"] = [{"move": {"x": 2, "y": 0}, "attack": false}]
	manager.last_run = bad_move
	var bad_move_result: Dictionary = manager.replay_last_run()
	check(not bad_move_result["ok"], "out-of-range move should reject replay")

	var bad_attack: Dictionary = manager.last_run.duplicate(true)
	bad_attack["inputs_by_tick"] = [{"move": {"x": 0, "y": 0}, "attack": 1}]
	manager.last_run = bad_attack
	var bad_attack_result: Dictionary = manager.replay_last_run()
	check(not bad_attack_result["ok"], "non-boolean attack should reject replay")

	var missing_move: Dictionary = manager.last_run.duplicate(true)
	missing_move["inputs_by_tick"] = [{"attack": false}]
	missing_move["tick_count"] = 1
	manager.last_run = missing_move
	var missing_move_result: Dictionary = manager.replay_last_run()
	check(not missing_move_result["ok"], "missing move should reject replay")


func test_replay_start_preserves_completed_last_run_and_end_updates_it() -> void:
	manager.start_new_run(42, CONFIG)
	manager.record_tick_input(0, Vector2i.RIGHT, true)
	manager.end_run(false, "original completed")
	var original_run_id: String = manager.last_run["run_id"]
	var last_run_path: String = records_dir.path_join("last_run.json")
	var original_last_run: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(last_run_path))
	check_eq(original_last_run["run_id"], original_run_id, "completed source is initially last_run")

	var replay: Dictionary = manager.replay_last_run()
	check(replay["ok"], "valid replay should start")
	check_eq(manager.last_run["run_id"], original_run_id, "in-progress replay must preserve source last_run in memory")
	var replay_last_run: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(last_run_path))
	check_eq(replay_last_run["run_id"], original_run_id, "active replay must preserve disk last_run")
	check_eq(replay_last_run["status"], "completed", "disk last_run must remain completed")

	manager.end_run(false, "replay completed")
	var completed_last_run: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(last_run_path))
	check_eq(completed_last_run["status"], "completed", "completed replay is stored as last_run")
	check_eq(completed_last_run["reason"], "replay completed", "completed replay replaces source after end")


func test_replay_from_disk_rejects_fractional_integer_fields() -> void:
	check(manager.start_new_run(42, CONFIG)["ok"], "source run starts")
	manager.record_tick_input(0, Vector2i.RIGHT)
	check(manager.end_run(false, "disk validation test")["ok"], "source run ends")
	var path := records_dir.path_join("last_run.json")
	var record: Dictionary = manager.last_run.duplicate(true)
	record["inputs_by_tick"][0]["move"]["x"] = 0.5
	_write_json(path, record)
	check(manager.load_last_run()["ok"], "record with bad movement loads for validation")
	var replay: Dictionary = manager.replay_last_run()
	check(not replay["ok"], "fractional movement must block replay")
	check_eq(replay["error"], "Invalid replay record: move x/y at tick 0 must be integers", "movement error")

	record["inputs_by_tick"][0]["move"]["x"] = 1
	record["config"]["width"] = 50.5
	_write_json(path, record)
	check(manager.load_last_run()["ok"], "record with bad config loads for validation")
	replay = manager.replay_last_run()
	check(not replay["ok"], "fractional width must block replay")
	check_eq(replay["error"], "Config key width must be an integer", "config error")

	record["config"]["width"] = 50
	record["seed"] = {"value": 42}
	_write_json(path, record)
	check(manager.load_last_run()["ok"], "record with malformed seed loads for validation")
	replay = manager.replay_last_run()
	check(not replay["ok"], "malformed seed must block replay")
	check_eq(replay["error"], "Invalid replay record: seed must be an integer", "seed error")


func test_end_run_updates_record_and_emits_signal() -> void:
	manager.start_new_run(5, CONFIG)
	var run_id: String = manager.current_run["run_id"]
	manager.end_run(true, "boss defeated")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(records_dir.path_join(run_id + ".json")))
	check_eq(saved["status"], "completed", "status")
	check_eq(saved["won"], true, "won")
	check_eq(saved["reason"], "boss defeated", "reason")
	check(manager.current_run.is_empty(), "current_run cleared")
	check_eq(ended_events, [[true, "boss defeated"]], "run_ended events")


# --- persistence ------------------------------------------------------------

func test_expired_records_are_pruned_and_fresh_ones_kept() -> void:
	DirAccess.make_dir_recursive_absolute(records_dir)
	var now := int(Time.get_unix_time_from_system())
	_write_json(records_dir.path_join("old.json"), {"run_id": "old", "expires_at": now - 1})
	_write_json(records_dir.path_join("fresh.json"), {"run_id": "fresh", "expires_at": now + 3600})
	manager.start_new_run(8, CONFIG)
	check(not FileAccess.file_exists(records_dir.path_join("old.json")), "expired record should be removed")
	check(FileAccess.file_exists(records_dir.path_join("fresh.json")), "fresh record should be kept")


func test_storage_failure_blocks_run_start() -> void:
	# A file where the records directory should be makes the directory unwritable.
	DirAccess.make_dir_recursive_absolute("user://test_runs")
	_write_json("user://test_runs/blocker", {})
	manager.records_dir = "user://test_runs/blocker/runs"
	expect_error("Could not create directory")
	var result: Dictionary = manager.start_new_run(8, CONFIG)
	check(not result["ok"], "current behavior: storage failure rejects the run")
	check(result["error"].begins_with("Cannot save run record"), "error was: %s" % result["error"])
	check(manager.current_run.is_empty(), "current_run must stay empty")
	check_eq(started_events.size(), 0, "run_started count")


func test_failed_last_run_write_leaves_no_run_record() -> void:
	# Review on PR #6 (P2-1): the run record was kept when last_run.json failed.
	# A folder named last_run.json makes that write fail.
	DirAccess.make_dir_recursive_absolute(records_dir.path_join("last_run.json"))
	var result: Dictionary = manager.start_new_run(8, CONFIG)
	check(not result["ok"], "start must fail when last_run.json cannot be written")
	check(result["error"].begins_with("Cannot save run record"), "error was: %s" % result["error"])
	check_eq(Array(DirAccess.get_files_at(records_dir)), [], "files left in the records folder")
	check(manager.current_run.is_empty(), "current_run must stay empty")
	check(manager.last_run.is_empty(), "last_run must stay empty")
	check_eq(started_events.size(), 0, "run_started count")


func test_failed_end_run_write_keeps_run_in_progress() -> void:
	# Review on PR #6 (P2-2): end_run ignored a failed update and still ended the run.
	# A folder in place of the run record file makes the update fail.
	manager.start_new_run(5, CONFIG)
	var record_path := records_dir.path_join(manager.current_run["run_id"] + ".json")
	DirAccess.remove_absolute(record_path)
	DirAccess.make_dir_recursive_absolute(record_path)
	var result := _end_run(false, "player died")
	check(not result.get("ok", true), "end_run must report the failed write")
	check(String(result.get("error", "")).begins_with("Cannot save run record"), "error was: %s" % result.get("error", ""))
	check_eq(manager.current_run.get("status", ""), "in_progress", "run must stay in progress")
	check_eq(ended_events, [], "run_ended must not be emitted")


func test_end_run_can_be_retried_after_failed_write() -> void:
	manager.start_new_run(5, CONFIG)
	var run_id: String = manager.current_run["run_id"]
	var record_path := records_dir.path_join(run_id + ".json")
	DirAccess.remove_absolute(record_path)
	DirAccess.make_dir_recursive_absolute(record_path)
	_end_run(false, "player died")
	DirAccess.remove_absolute(record_path)
	var result := _end_run(false, "player died")
	check(result.get("ok", false), "second end_run should succeed: %s" % result.get("error", ""))
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(record_path))
	check(saved is Dictionary and saved.get("status", "") == "completed", "stored record: %s" % [saved])
	check(manager.current_run.is_empty(), "current_run cleared")
	check_eq(ended_events, [[false, "player died"]], "run_ended emitted once")


func test_end_run_without_run_reports_error() -> void:
	var result := _end_run(true, "nothing")
	check(not result.get("ok", true), "end_run without a run must fail")
	check_eq(result.get("error", ""), "No run in progress", "error")
	check_eq(ended_events, [], "run_ended must not be emitted")


func test_run_record_uses_generator_version() -> void:
	manager.start_new_run(42, CONFIG)
	check_eq(manager.current_run["generation_version"], DungeonGenerator.GENERATOR_VERSION, "generation_version")


func test_version2_dash_aim_recording_and_resize_ticks() -> void:
	manager.start_new_run(42, CONFIG)
	check_eq(manager.current_run["input_version"], 2, "new records use input_version 2")
	check(manager.record_input(
		2,
		{
			"move": {"x": 1, "y": 0},
			"attack": true,
			"dash": true,
			"aim": {"x": -1, "y": 1},
		}
	), "version 2 tick should record")
	var inputs: Array = manager.current_run["inputs_by_tick"]
	check_eq(inputs.size(), 3, "resize creates tick 0 through tick 2")
	check_eq(inputs[0], {
		"move": {"x": 0, "y": 0},
		"attack": false,
		"dash": false,
		"aim": {"x": 0, "y": 0},
	}, "resize-created tick 0 is neutral")
	check_eq(inputs[1]["dash"], false, "resize-created tick 1 Dash defaults false")
	check_eq(inputs[1]["aim"], {"x": 0, "y": 0}, "resize-created tick 1 Aim defaults neutral")
	check_eq(inputs[2]["dash"], true, "Dash is preserved")
	check_eq(inputs[2]["aim"], {"x": -1, "y": 1}, "Aim is preserved")


func test_record_input_updates_in_place_and_preserves_out_of_order_tick_integrity() -> void:
	manager.start_new_run(42, CONFIG)
	check(manager.record_input(
		2,
		{
			"move": {"x": 1, "y": 0},
			"attack": true,
			"dash": true,
			"aim": {"x": -1, "y": 1},
		}
	), "later tick records")
	var inputs: Array = manager.current_run["inputs_by_tick"]
	check_eq(inputs[0]["move"], {"x": 0, "y": 0}, "tick 0 remains neutral")
	check_eq(inputs[1]["attack"], false, "tick 1 remains neutral")
	check_eq(inputs[2]["move"], {"x": 1, "y": 0}, "tick 2 preserves movement")
	check_eq(manager.current_run["tick_count"], 3, "tick count follows highest recorded tick")

	check(manager.record_input(
		0,
		{
			"move": {"x": -1, "y": 1},
			"attack": false,
			"dash": false,
			"aim": {"x": 1, "y": -1},
		}
	), "earlier tick updates")
	check_eq(inputs.size(), 3, "out-of-order update does not resize or drop ticks")
	check_eq(inputs[0]["move"], {"x": -1, "y": 1}, "earlier tick updates in place")
	check_eq(inputs[2]["aim"], {"x": -1, "y": 1}, "later tick remains intact")
	check_eq(manager.current_run["tick_count"], 3, "out-of-order update does not shrink tick count")


func test_record_input_handles_long_sequence_at_10000_ticks() -> void:
	manager.start_new_run(42, CONFIG)
	var all_recorded := true
	for tick in range(10000):
		if not manager.record_input(
			tick,
			{
				"move": {"x": tick % 2, "y": -1 if tick % 3 == 0 else 0},
				"attack": tick % 7 == 0,
				"dash": tick % 11 == 0,
				"aim": {"x": 1 if tick % 5 == 0 else 0, "y": -1 if tick % 13 == 0 else 0},
			}
		):
			all_recorded = false
	check(all_recorded, "all 10,000 ticks record successfully")

	var inputs: Array = manager.current_run["inputs_by_tick"]
	check_eq(inputs.size(), 10000, "10,000-tick array is complete")
	check_eq(manager.current_run["tick_count"], 10000, "10,000-tick count is complete")
	check_eq(inputs[0], {
		"move": {"x": 0, "y": -1},
		"attack": true,
		"dash": true,
		"aim": {"x": 1, "y": -1},
	}, "first tick remains exact")
	check_eq(inputs[9999]["move"], {"x": 1, "y": -1}, "last tick movement remains exact")
	check_eq(inputs[9999]["attack"], false, "last tick attack remains exact")
	check_eq(inputs[9999]["dash"], true, "last tick dash remains exact")
	check_eq(inputs[9999]["aim"], {"x": 0, "y": 0}, "last tick aim remains exact")


func test_legacy_dash_aim_defaults_and_malformed_fields() -> void:
	# Use current gameplay metadata with the previous input format.
	var legacy: Dictionary = {
		"status": "completed",
		"seed": 42,
		"config": CONFIG,
		"generation_version": RunManager.GENERATION_VERSION,
		"gameplay_version": RunManager.GAMEPLAY_VERSION,
		"tick_rate": 60,
		"tick_count": 1,
		"inputs_by_tick": [{
			"move": {"x": 0, "y": 0},
			"attack": false,
		}],
	}
	check(manager.validate_replay_record(legacy)["ok"],
		"legacy record missing input_version/dash/aim should remain valid")

	var future: Dictionary = legacy.duplicate(true)
	future["input_version"] = 3
	var future_result: Dictionary = manager.validate_replay_record(future)
	check(not future_result["ok"], "future input_version should reject")
	check(future_result["error"].begins_with("Unsupported replay input_version"),
		"future input_version should report a clear error")

	var bad_dash: Dictionary = legacy.duplicate(true)
	bad_dash["input_version"] = 2
	bad_dash["inputs_by_tick"] = [{
		"move": {"x": 0, "y": 0},
		"attack": false,
		"dash": 1,
		"aim": {"x": 0, "y": 0},
	}]
	check(not manager.validate_replay_record(bad_dash)["ok"],
		"present non-Boolean Dash must reject")

	var bad_aim: Dictionary = legacy.duplicate(true)
	bad_aim["input_version"] = 2
	bad_aim["inputs_by_tick"] = [{
		"move": {"x": 0, "y": 0},
		"attack": false,
		"dash": false,
		"aim": {"x": 2, "y": 0},
	}]
	check(not manager.validate_replay_record(bad_aim)["ok"],
		"present out-of-range Aim must reject")


# --- helpers ----------------------------------------------------------------

## end_run returns {ok, error}. Before the fix it returned nothing.
func _end_run(won: bool, reason: String) -> Dictionary:
	var result: Variant = manager.end_run(won, reason)
	if not result is Dictionary:
		check(false, "end_run must return {ok, error}, got <%s>" % [result])
		return {}
	return result


func _expect_rejected(result: Dictionary, expected_error: String) -> void:
	check(not result["ok"], "expected rejection: %s" % expected_error)
	check_eq(result["error"], expected_error, "error")
	check(manager.current_run.is_empty(), "current_run must stay empty")
	check(not DirAccess.dir_exists_absolute(records_dir), "no record may be written")
	check_eq(started_events.size(), 0, "run_started count")


func _write_json(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)
