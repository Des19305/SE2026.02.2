extends SceneTree
## Headless benchmark for the default dungeon generation config.
## Run with --script res://tests/benchmark_dungeon_generation.gd.

const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")

## Default config from architecture.md §5.2 and test_dungeon_generator.gd.
const CONFIG := {
	"width": 50,
	"height": 50,
	"min_rooms": 8,
	"max_rooms": 12,
	"min_room_size": 5,
	"max_room_size": 10,
}


func _init() -> void:
	call_deferred("_run_benchmark")


func _run_benchmark() -> void:
	var seed_count := 1000
	var start_seed := 1
	var output_path := ""
	for arg: String in OS.get_cmdline_user_args():
		var parts := arg.split("=", true, 1)
		if parts.size() != 2 or parts[1].is_empty():
			_fail("Expected --seeds=N, --start=S or --out=PATH, got %s" % arg)
			return
		var value := parts[1]
		match parts[0]:
			"--seeds":
				if not value.is_valid_int() or value.to_int() <= 0:
					_fail("--seeds must be a positive integer")
					return
				seed_count = value.to_int()
			"--start":
				var parsed := SeedUtils.parse_seed(value)
				if not parsed["ok"]:
					_fail("--start: %s" % parsed["error"])
					return
				start_seed = parsed["seed"]
			"--out":
				output_path = value
			_:
				_fail("Unknown option: %s" % parts[0])
				return
	if seed_count > SeedUtils.MAX_SEED - start_seed + 1:
		_fail("Last seed must be at most %d" % SeedUtils.MAX_SEED)
		return

	var end_seed := start_seed + seed_count - 1
	var config := CONFIG.duplicate()
	var max_attempts := DungeonGenerator.DEFAULT_MAX_ATTEMPTS
	config["max_attempts"] = max_attempts
	var durations_usec := PackedInt64Array()
	var total_usec := 0
	var total_attempts := 0
	var total_retries := 0
	var final_failures := 0
	for seed_value in range(start_seed, end_seed + 1):
		var started_usec := Time.get_ticks_usec()
		var dungeon := DungeonGenerator.generate_dungeon(seed_value, config)
		var elapsed_usec := Time.get_ticks_usec() - started_usec

		var attempts: int
		if dungeon["ok"]:
			attempts = dungeon["attempts"]
		elif dungeon["error"] == DungeonGenerator.ERR_GENERATION_FAILED:
			# This error is returned only after the full attempt budget is used.
			attempts = max_attempts
			final_failures += 1
		else:
			_fail("Seed %d returned %s: %s" % [seed_value, dungeon["error"], dungeon["error_message"]])
			return
		durations_usec.append(elapsed_usec)
		total_usec += elapsed_usec
		total_attempts += attempts
		total_retries += attempts - 1

	durations_usec.sort()
	var p95_index := ceili(0.95 * seed_count) - 1
	var report := {
		"godot_version": Engine.get_version_info(),
		"os_name": OS.get_name(),
		"processor_name": OS.get_processor_name(),
		"processor_count": OS.get_processor_count(),
		"generator_version": DungeonGenerator.GENERATOR_VERSION,
		"config": config,
		"seed_count": seed_count,
		"start_seed": start_seed,
		"end_seed": end_seed,
		"average_ms": float(total_usec) / seed_count / 1000.0,
		"p95_ms": durations_usec[p95_index] / 1000.0,
		"total_attempts": total_attempts,
		"total_retries": total_retries,
		"final_failures": final_failures,
	}
	print("Godot version: %s" % JSON.stringify(report["godot_version"]))
	print("OS: %s" % report["os_name"])
	print("Processor: %s (%d logical cores)" % [report["processor_name"], report["processor_count"]])
	print("Generator version: %d" % report["generator_version"])
	print("Generation config: %s" % JSON.stringify(config))
	print("Seeds: %d..%d (%d total)" % [start_seed, end_seed, seed_count])
	print("Average: %.3f ms" % report["average_ms"])
	print("P95: %.3f ms" % report["p95_ms"])
	print("Total generation attempts: %d" % total_attempts)
	print("Total retries: %d" % total_retries)
	print("Final failures: %d" % final_failures)

	if not output_path.is_empty():
		var file := FileAccess.open(output_path, FileAccess.WRITE)
		if file == null:
			_fail("Cannot open %s: %s" % [output_path, error_string(FileAccess.get_open_error())])
			return
		if not file.store_string(JSON.stringify(report, "\t") + "\n"):
			_fail("Cannot write %s: %s" % [output_path, error_string(file.get_error())])
			return
		file.close()
		print("JSON report: %s" % output_path)
	quit()


func _fail(message: String) -> void:
	printerr("Benchmark error: %s" % message)
	quit(1)
