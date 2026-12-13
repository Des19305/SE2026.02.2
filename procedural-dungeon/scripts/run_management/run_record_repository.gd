extends RefCounted
## Stores run records as JSON files and removes records past their expires_at.
## Knows nothing about seeds, configs or run rules beyond the record fields it
## reads (run_id, created_at, expires_at).

const LAST_RUN_FILE := "last_run.json"

var records_dir: String


func _init(dir: String) -> void:
	records_dir = dir


## Prunes expired records, then writes the new record and last_run.json.
## All or nothing: if last_run.json cannot be written, the new record file is
## removed again so no half-saved run is left behind.
## Returns an empty string on success, otherwise an error message.
func save_new_run(record: Dictionary, write_last_run: bool = true) -> String:
	var err := DirAccess.make_dir_recursive_absolute(records_dir)
	if err != OK:
		return "Cannot save run record: %s" % error_string(err)
	prune_expired(record["created_at"])
	var record_file: String = record["run_id"] + ".json"
	var write_error := _write(record_file, record)
	if write_error != "":
		return write_error
	if not write_last_run:
		return ""
	write_error = _write(LAST_RUN_FILE, record)
	if write_error != "":
		DirAccess.remove_absolute(records_dir.path_join(record_file))
	return write_error


## Overwrites an existing run record.
## Returns an empty string on success, otherwise an error message.
func update(record: Dictionary) -> String:
	var record_file: String = record["run_id"] + ".json"
	var record_path: String = records_dir.path_join(record_file)
	var old_record_text: String = ""
	var last_run_path: String = records_dir.path_join(LAST_RUN_FILE)
	var old_last_run_text: String = ""
	if FileAccess.file_exists(record_path):
		old_record_text = FileAccess.get_file_as_string(record_path)
	if FileAccess.file_exists(last_run_path):
		old_last_run_text = FileAccess.get_file_as_string(last_run_path)

	var write_error := _write(record_file, record)
	if write_error != "":
		return write_error
	write_error = _write(LAST_RUN_FILE, record)
	if write_error == "":
		return ""

	if not old_record_text.is_empty():
		var old_file := FileAccess.open(record_path, FileAccess.WRITE)
		if old_file != null:
			old_file.store_string(old_record_text)
			old_file.close()
	else:
		DirAccess.remove_absolute(record_path)

	if not old_last_run_text.is_empty():
		var old_last_run_file := FileAccess.open(last_run_path, FileAccess.WRITE)
		if old_last_run_file != null:
			old_last_run_file.store_string(old_last_run_text)
			old_last_run_file.close()
	else:
		DirAccess.remove_absolute(last_run_path)
	return write_error


## Loads last_run.json for replay after process restart.
## Returns an empty Dictionary when no valid saved record exists.
func load_last_run() -> Dictionary:
	var path := records_dir.path_join(LAST_RUN_FILE)
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	return {}


func load_run(run_id: String) -> Dictionary:
	if run_id.is_empty():
		return {}
	var path := records_dir.path_join(run_id + ".json")
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	return {}


func prune_expired(now: int) -> void:
	var dir := DirAccess.open(records_dir)
	if dir == null:
		return
	for file_name in dir.get_files():
		if not file_name.ends_with(".json") or file_name == LAST_RUN_FILE:
			continue
		var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(records_dir.path_join(file_name)))
		if old is Dictionary and int(old.get("expires_at", 0)) <= now:
			dir.remove(file_name)


func _write(file_name: String, record: Dictionary) -> String:
	var file := FileAccess.open(records_dir.path_join(file_name), FileAccess.WRITE)
	if file == null:
		return "Cannot save run record: %s" % error_string(FileAccess.get_open_error())
	file.store_string(JSON.stringify(record, "\t"))
	file.close()
	return ""
