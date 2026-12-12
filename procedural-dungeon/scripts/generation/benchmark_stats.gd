extends RefCounted
## Argument parsing, sample summaries and JSON reporting for the dungeon generation benchmark.

const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")
const SIZES := ["small", "medium", "large"]
const EMPTY_COUNTS := {
	"total_attempts": 0,
	"total_retries": 0,
	"final_failures": 0,
	"success_count": 0,
	"validated_success_count": 0,
	"validation_failures": 0,
}


static func parse_args(args: PackedStringArray) -> Dictionary:
	var seed_count := 1000
	var start_seed := 1
	var size := "all"
	var generator_name := "bsp"
	var output_path := ""
	for arg: String in args:
		var parts := arg.split("=", true, 1)
		if parts.size() != 2 or parts[1].is_empty():
			return {"error": "Expected --seeds=N, --start=S, --size=SIZE, --generator=NAME or --out=PATH, got %s" % arg}
		var value := parts[1]
		match parts[0]:
			"--seeds":
				if not value.is_valid_int() or value.begins_with("-"):
					return {"error": "--seeds must be a positive integer"}
				var digits := value.lstrip("+0")
				if digits.is_empty():
					return {"error": "--seeds must be a positive integer"}
				if digits.length() > str(SeedUtils.MAX_SEED + 1).length():
					return {"error": "Last seed must be at most %d" % SeedUtils.MAX_SEED}
				seed_count = digits.to_int()
			"--start":
				var parsed := SeedUtils.parse_seed(value)
				if not parsed["ok"]:
					return {"error": "--start: %s" % parsed["error"]}
				start_seed = parsed["seed"]
			"--size":
				if value != "all" and value not in SIZES:
					return {"error": "--size must be small, medium, large or all"}
				size = value
			"--generator":
				if value not in ["bsp", "room_grid", "all"]:
					return {"error": "--generator must be bsp, room_grid or all"}
				generator_name = value
			"--out":
				output_path = value
			_:
				return {"error": "Unknown option: %s" % parts[0]}
	if seed_count > SeedUtils.MAX_SEED - start_seed + 1:
		return {"error": "Last seed must be at most %d" % SeedUtils.MAX_SEED}
	return {
		"error": "",
		"seed_count": seed_count,
		"start_seed": start_seed,
		"end_seed": start_seed + seed_count - 1,
		"size": size,
		"generator": generator_name,
		"output_path": output_path,
	}


static func average(samples: PackedInt64Array) -> float:
	if samples.is_empty():
		return 0.0
	var total := 0.0
	for sample: int in samples:
		total += sample
	return total / samples.size()


static func timing_stats(durations_usec: PackedInt64Array) -> Dictionary:
	if durations_usec.is_empty():
		return {"average_ms": 0.0, "p95_ms": 0.0, "max_ms": 0.0}
	var sorted := durations_usec.duplicate()
	sorted.sort()
	var p95_index := ceili(0.95 * sorted.size()) - 1
	return {
		"average_ms": average(durations_usec) / 1000.0,
		"p95_ms": sorted[p95_index] / 1000.0,
		"max_ms": sorted[sorted.size() - 1] / 1000.0,
	}


static func outcome_counts(result: Dictionary, validated: bool, max_attempts: int) -> Dictionary:
	var succeeded: bool = result["ok"]
	var attempts := 0
	if succeeded:
		attempts = result["attempts"]
	elif result["error"] == DungeonGenerator.ERR_GENERATION_FAILED:
		attempts = max_attempts
	return {
		"total_attempts": attempts,
		"total_retries": maxi(0, attempts - 1),
		"final_failures": int(not succeeded),
		"success_count": int(succeeded),
		"validated_success_count": int(succeeded and validated),
		"validation_failures": int(succeeded and not validated),
	}


static func build_size_report(config: Dictionary, options: Dictionary, godot_version: Dictionary,
		counts: Dictionary, durations_usec: PackedInt64Array, memory_deltas: PackedInt64Array) -> Dictionary:
	var peak_bytes := 0
	if not memory_deltas.is_empty():
		peak_bytes = memory_deltas[0]
		for delta: int in memory_deltas:
			peak_bytes = maxi(peak_bytes, delta)
	var seed_count: int = options["seed_count"]
	var dims := grid_dimensions(config)
	var width: int = dims.x
	var height: int = dims.y
	var report := {
		"config": config,
		"godot_version": godot_version,
		"seed_count": seed_count,
		"start_seed": options["start_seed"],
		"end_seed": options["end_seed"],
		"success_rate": float(counts["success_count"]) / seed_count,
		"average_static_memory_delta_kb": average(memory_deltas) / 1024.0,
		"peak_static_memory_delta_kb": peak_bytes / 1024.0,
		"estimated_grid_kb": float(width * height) / 1024.0,
	}
	report.merge(counts)
	report.merge(timing_stats(durations_usec))
	return report


## Tile size of the generated map: BSP configs give width/height directly,
## room-grid configs derive it the same way RoomGridGenerator does.
static func grid_dimensions(config: Dictionary) -> Vector2i:
	if config.has("width") and config.has("height"):
		return Vector2i(config["width"], config["height"])
	var cols: int = config["grid_cols"]
	var rows: int = config["grid_rows"]
	return Vector2i(cols * (int(config["room_width"]) + 1) + 1,
		rows * (int(config["room_height"]) + 1) + 1)


## Returns an empty string on success or a message describing the file error.
static func write_report(path: String, report: Dictionary) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "Cannot open %s: %s" % [path, error_string(FileAccess.get_open_error())]
	if not file.store_string(JSON.stringify(report, "\t") + "\n"):
		return "Cannot write %s: %s" % [path, error_string(file.get_error())]
	file.close()
	return ""
