extends Node
## Run Management: starts runs, retains seed + config for replay and stores the
## run record (AC-SEED-01). Public API follows docs/architecture.md §7.3.
##
## Owns the run rules (one run at a time, retry default, retention period).
## Input checks live in RunConfigValidator, file storage in RunRecordRepository.

signal run_started(seed: int, dungeon: Dictionary)
signal run_ended(won: bool, reason: String)

const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const RunConfigValidator := preload("res://scripts/run_management/run_config_validator.gd")
const RunRecordRepository := preload("res://scripts/run_management/run_record_repository.gd")

const RECORD_RETENTION_DAYS := 70
const SECONDS_PER_DAY := 86400
## Same value as the generator, so a run record always names the algorithm
## that produced its layout (review on PR #6: one source for the version).
const GENERATION_VERSION := DungeonGenerator.GENERATOR_VERSION

var records_dir := "user://runs"
## Returns the current Unix time in seconds; replaceable in tests.
var clock: Callable = func() -> int: return int(Time.get_unix_time_from_system())
var current_run := {}
var last_run := {}


func start_new_run(run_seed: int, config: Dictionary) -> Dictionary:
	if current_run.get("status", "") == "in_progress":
		return _rejected(run_seed, "A run is already in progress")
	var config_error := RunConfigValidator.validate(run_seed, config)
	if config_error != "":
		return _rejected(run_seed, config_error)

	var run_config := _with_defaults(config)
	var generated := _generate_valid_dungeon(run_seed, run_config)
	if generated["error"] != "":
		return _rejected(run_seed, generated["error"])

	var record := _new_record(run_seed, run_config, clock.call())
	var save_error := _repository().save_new_run(record)
	if save_error != "":
		return _rejected(run_seed, save_error)

	current_run = record
	last_run = record
	run_started.emit(run_seed, generated["dungeon"])
	return {"ok": true, "error": "", "seed": run_seed, "dungeon": generated["dungeon"]}


## Starts a fresh run with the previous run's seed and configuration.
## Does not restore health, inventory, enemies or combat progress.
func replay_last_run() -> Dictionary:
	if last_run.is_empty():
		return {"ok": false, "error": "No previous run to replay", "seed": 0, "dungeon": {}}
	return start_new_run(last_run["seed"], last_run["config"])


## Marks the current run as completed. The run is only cleared and run_ended
## only emitted after the completed record is saved; if saving fails, the run
## stays in progress and end_run can be called again.
## Returns {"ok": bool, "error": String}.
func end_run(won: bool, reason: String) -> Dictionary:
	if current_run.is_empty():
		return {"ok": false, "error": "No run in progress"}
	var finished := current_run.duplicate(true)
	finished["status"] = "completed"
	finished["won"] = won
	finished["reason"] = reason
	var save_error := _repository().update(finished)
	if save_error != "":
		return {"ok": false, "error": save_error}
	current_run = {}
	last_run = finished
	run_ended.emit(won, reason)
	return {"ok": true, "error": ""}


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
	return {
		"run_id": "%d_%d" % [now, run_seed],
		"seed": run_seed,
		"config": run_config,
		"generation_version": _generation_version(run_config),
		"created_at": now,
		"expires_at": now + RECORD_RETENTION_DAYS * SECONDS_PER_DAY,
		"status": "in_progress",
		"won": false,
		"reason": "",
	}


## Version of the generator that the config selects (BSP or room-grid).
func _generation_version(run_config: Dictionary) -> int:
	if run_config.get("layout", "") == RoomGridGenerator.LAYOUT:
		return RoomGridGenerator.GENERATOR_VERSION
	return GENERATION_VERSION


func _repository() -> RunRecordRepository:
	return RunRecordRepository.new(records_dir)


func _rejected(run_seed: int, error: String) -> Dictionary:
	return {"ok": false, "error": error, "seed": run_seed, "dungeon": {}}
