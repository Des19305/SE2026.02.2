extends RefCounted
## Persists the single active floor-start checkpoint for Continue.
##
## Uses a write-temp -> verify -> backup -> replace sequence so a crash or
## failed write preserves the previously valid checkpoint.

const SeedUtils := preload("res://scripts/generation/seed_utils.gd")

const CHECKPOINT_FILE := "active_checkpoint.json"
const BACKUP_FILE := "active_checkpoint.bak.json"
const TEMP_FILE := "active_checkpoint.tmp.json"
const SCHEMA_VERSION := 1
const REQUIRED_SUMMARY_KEYS := ["floor", "hp", "coins", "seed"]
const EXPECTED_TICK_RATE := 60

var records_dir: String


func _init(dir: String) -> void:
	records_dir = dir


func has_checkpoint() -> bool:
	return FileAccess.file_exists(_path(CHECKPOINT_FILE)) or FileAccess.file_exists(_path(BACKUP_FILE))


## Safely saves [param checkpoint]: writes to a temporary file, reads it back
## to verify integrity, backs up the previous valid checkpoint, then replaces
## the active checkpoint file. Returns "" on success or an error message.
func save_checkpoint(checkpoint: Dictionary) -> String:
	if records_dir.is_empty():
		return "Records directory is empty"
	var check := validate_checkpoint(checkpoint)
	if not bool(check["ok"]):
		return str(check["error"])

	var err := DirAccess.make_dir_recursive_absolute(records_dir)
	if err != OK:
		return "Cannot create checkpoint directory: %s" % error_string(err)

	var temp_path := _path(TEMP_FILE)
	var active_path := _path(CHECKPOINT_FILE)
	var backup_path := _path(BACKUP_FILE)

	var serialized := JSON.stringify(checkpoint, "\t")
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return "Cannot write temp checkpoint: %s" % error_string(FileAccess.get_open_error())
	file.store_string(serialized)
	file.flush()
	file.close()

	# Re-read and validate temp file before replacing the live checkpoint.
	var verified := _read_and_validate(TEMP_FILE)
	if verified.is_empty():
		DirAccess.remove_absolute(temp_path)
		return "Temp checkpoint failed validation after write"

	# Keep the previous valid checkpoint as a backup during replacement.
	if FileAccess.file_exists(active_path):
		var old_valid := _read_and_validate(CHECKPOINT_FILE)
		if not old_valid.is_empty():
			var bak_file := FileAccess.open(backup_path, FileAccess.WRITE)
			if bak_file != null:
				bak_file.store_string(FileAccess.get_file_as_string(active_path))
				bak_file.flush()
				bak_file.close()

	# Replace active checkpoint safely. On Windows rename_absolute can fail if
	# destination exists, so remove destination only after backup is written.
	var rename_err := DirAccess.rename_absolute(temp_path, active_path)
	if rename_err != OK:
		if FileAccess.file_exists(active_path):
			DirAccess.remove_absolute(active_path)
		rename_err = DirAccess.rename_absolute(temp_path, active_path)
	if rename_err != OK:
		# Attempt recovery from backup if destination was removed.
		if not FileAccess.file_exists(active_path) and FileAccess.file_exists(backup_path):
			DirAccess.rename_absolute(backup_path, active_path)
		DirAccess.remove_absolute(temp_path)
		return "Cannot replace active checkpoint: %s" % error_string(rename_err)

	return ""


## Loads the active checkpoint, falling back to backup if primary is corrupt
## or missing. Returns an empty Dictionary if no valid checkpoint exists.
func load_checkpoint(expected_gameplay_version: int = -1, expected_generation_version: int = -1) -> Dictionary:
	var primary := _read_and_validate(CHECKPOINT_FILE, expected_gameplay_version, expected_generation_version)
	if not primary.is_empty():
		return primary
	return _read_and_validate(BACKUP_FILE, expected_gameplay_version, expected_generation_version)


## Removes active checkpoint, backup, and any leftover temp file.
func clear_checkpoint() -> String:
	var errors: Array[String] = []
	for file_name in [CHECKPOINT_FILE, BACKUP_FILE, TEMP_FILE]:
		var full_path := _path(file_name)
		if FileAccess.file_exists(full_path):
			var err := DirAccess.remove_absolute(full_path)
			if err != OK:
				errors.append("%s: %s" % [file_name, error_string(err)])
	return ", ".join(errors)


## Validates checkpoint schema, summary shape, tick boundary, and ordering.
## Returns {"ok": bool, "error": String}.
static func validate_checkpoint(
	checkpoint: Variant,
	expected_gameplay_version: int = -1,
	expected_generation_version: int = -1
) -> Dictionary:
	if not (checkpoint is Dictionary):
		return _invalid("Checkpoint must be a dictionary")
	var data := checkpoint as Dictionary
	if data.is_empty():
		return _invalid("Checkpoint is empty")

	if not _is_whole_number(data.get("schema_version")) or int(data["schema_version"]) != SCHEMA_VERSION:
		return _invalid("Incompatible checkpoint schema_version")

	var run_id: Variant = data.get("run_id")
	if not (run_id is String) or (run_id as String).strip_edges().is_empty():
		return _invalid("Checkpoint run_id must be a non-empty string")

	if not _is_whole_number(data.get("seed")) or not SeedUtils.is_valid_seed(int(data["seed"])):
		return _invalid("Checkpoint seed is invalid")

	if not (data.get("config") is Dictionary):
		return _invalid("Checkpoint config must be a dictionary")

	if not _is_whole_number(data.get("gameplay_version")):
		return _invalid("Checkpoint gameplay_version must be an integer")
	if expected_gameplay_version >= 0 and int(data["gameplay_version"]) != expected_gameplay_version:
		return _invalid("Checkpoint gameplay_version %d does not match %d" % [int(data["gameplay_version"]), expected_gameplay_version])

	if not _is_whole_number(data.get("generation_version")):
		return _invalid("Checkpoint generation_version must be an integer")
	if expected_generation_version >= 0 and int(data["generation_version"]) != expected_generation_version:
		return _invalid("Checkpoint generation_version %d does not match %d" % [int(data["generation_version"]), expected_generation_version])

	if not _is_whole_number(data.get("tick_rate")) or int(data["tick_rate"]) != EXPECTED_TICK_RATE:
		return _invalid("Checkpoint tick_rate must be %d" % EXPECTED_TICK_RATE)

	if not _is_whole_number(data.get("checkpoint_tick")) or int(data["checkpoint_tick"]) < 0:
		return _invalid("Checkpoint checkpoint_tick must be a non-negative integer")
	var checkpoint_tick := int(data["checkpoint_tick"])

	if not _is_whole_number(data.get("floor")) or int(data["floor"]) < 1:
		return _invalid("Checkpoint floor must be >= 1")

	var summary: Variant = data.get("summary")
	if not (summary is Dictionary):
		return _invalid("Checkpoint summary must be a dictionary")
	var sum_dict := summary as Dictionary
	for key in REQUIRED_SUMMARY_KEYS:
		if not sum_dict.has(key) or not _is_whole_number(sum_dict[key]):
			return _invalid("Checkpoint summary missing valid integer field: %s" % key)
	if int(sum_dict["floor"]) < 1 or int(sum_dict["hp"]) < 0 or int(sum_dict["coins"]) < 0:
		return _invalid("Checkpoint summary has out-of-range values")
	if not SeedUtils.is_valid_seed(int(sum_dict["seed"])):
		return _invalid("Checkpoint summary seed is invalid")
	if int(sum_dict["seed"]) != int(data["seed"]):
		return _invalid("Checkpoint summary seed does not match checkpoint seed")
	if int(sum_dict["floor"]) != int(data["floor"]):
		return _invalid("Checkpoint summary floor does not match checkpoint floor")

	var inputs: Variant = data.get("inputs_by_tick")
	if not (inputs is Array):
		return _invalid("Checkpoint inputs_by_tick must be an array")
	var inputs_arr := inputs as Array
	if inputs_arr.size() > checkpoint_tick:
		return _invalid("Checkpoint inputs_by_tick contains ticks at or after checkpoint_tick")

	var actions: Variant = data.get("actions", [])
	if not (actions is Array):
		return _invalid("Checkpoint actions must be an array")
	var previous_tick := -1
	for i in (actions as Array).size():
		var action: Variant = actions[i]
		if not (action is Dictionary) or not _is_whole_number(action.get("tick")):
			return _invalid("Checkpoint action %d has invalid tick" % i)
		var tick := int(action["tick"])
		if tick < 0 or tick >= checkpoint_tick:
			return _invalid("Checkpoint action %d tick %d is outside 0..%d" % [i, tick, checkpoint_tick - 1])
		if tick < previous_tick:
			return _invalid("Checkpoint actions must be ordered by tick")
		previous_tick = tick

	return {"ok": true, "error": ""}


## Compares a reconstructed summary against the checkpoint summary.
## Returns {"ok": bool, "error": String}.
static func compare_summary(expected: Dictionary, actual: Dictionary) -> Dictionary:
	for key in REQUIRED_SUMMARY_KEYS:
		if not actual.has(key) or not _is_whole_number(actual[key]):
			return _invalid("Reconstructed state missing valid field: %s" % key)
		if int(expected.get(key, -999999)) != int(actual[key]):
			return _invalid("Checkpoint mismatch on '%s': expected %d, got %d" % [key, int(expected[key]), int(actual[key])])
	return {"ok": true, "error": ""}


func _read_and_validate(
	file_name: String,
	expected_gameplay_version: int = -1,
	expected_generation_version: int = -1
) -> Dictionary:
	var full_path := _path(file_name)
	if not FileAccess.file_exists(full_path):
		return {}
	var text := FileAccess.get_file_as_string(full_path)
	if text.strip_edges().is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return {}
	var record := parsed as Dictionary
	_restore_integers(record, [
		"schema_version", "seed", "generation_version", "gameplay_version",
		"input_version", "tick_rate", "checkpoint_tick", "floor", "saved_at"
	])
	if record.get("config") is Dictionary:
		_restore_integers(record["config"], (record["config"] as Dictionary).keys())
	if record.get("summary") is Dictionary:
		_restore_integers(record["summary"], REQUIRED_SUMMARY_KEYS)
	if record.get("inputs_by_tick") is Array:
		for entry in record["inputs_by_tick"]:
			if entry is Dictionary:
				for field in ["move", "aim"]:
					if entry.get(field) is Dictionary:
						_restore_integers(entry[field], ["x", "y"])
	if record.get("actions") is Array:
		for action in record["actions"]:
			if action is Dictionary:
				_restore_integers(action, ["tick", "chest", "index", "slot", "amount"])
	var check := validate_checkpoint(record, expected_gameplay_version, expected_generation_version)
	if not bool(check["ok"]):
		return {}
	return record


static func _restore_integers(fields: Dictionary, keys: Array) -> void:
	for key in keys:
		var value: Variant = fields.get(key)
		if typeof(value) == TYPE_FLOAT and is_finite(float(value)) and absf(float(value)) <= 9_007_199_254_740_991.0 and float(value) == floorf(float(value)):
			fields[key] = int(value)


static func _is_whole_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	return typeof(value) == TYPE_FLOAT and is_finite(float(value)) and absf(float(value)) <= 9_007_199_254_740_991.0 and float(value) == floorf(float(value))


func _path(file_name: String) -> String:
	return records_dir.path_join(file_name)


static func _invalid(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}
