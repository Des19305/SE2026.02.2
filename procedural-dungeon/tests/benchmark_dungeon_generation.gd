extends SceneTree
## Headless benchmark for three BSP map sizes, with room-grid presets available on request.

const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const BenchmarkStats := preload("res://scripts/generation/benchmark_stats.gd")

const GENERATORS := {
	"room_grid": {
		"small": {
			"layout": "room_grid", "grid_cols": 5, "grid_rows": 5,
			"room_width": 13, "room_height": 9, "min_rooms": 4, "max_rooms": 5,
		},
		"medium": {
			"layout": "room_grid", "grid_cols": 7, "grid_rows": 7,
			"room_width": 13, "room_height": 9, "min_rooms": 8, "max_rooms": 12,
		},
		"large": {
			"layout": "room_grid", "grid_cols": 10, "grid_rows": 10,
			"room_width": 13, "room_height": 9, "min_rooms": 20, "max_rooms": 30,
		},
	},
	"bsp": {
		"small": {
			"width": 30, "height": 30, "min_rooms": 4, "max_rooms": 6,
			"min_room_size": 4, "max_room_size": 7,
		},
		"medium": {
			"width": 50, "height": 50, "min_rooms": 8, "max_rooms": 12,
			"min_room_size": 5, "max_room_size": 10,
		},
		"large": {
			"width": 100, "height": 100, "min_rooms": 20, "max_rooms": 30,
			"min_room_size": 5, "max_room_size": 10,
		},
	},
}


func _init() -> void:
	call_deferred("_run_benchmark")


func _run_benchmark() -> void:
	var options := BenchmarkStats.parse_args(OS.get_cmdline_user_args())
	var argument_error: String = options["error"]
	if not argument_error.is_empty():
		printerr("Benchmark error: %s" % argument_error)
		quit(1)
		return

	var godot_version := Engine.get_version_info()
	var generators := {}
	var failed := false
	var selected_generator: String = options["generator"]
	for generator_name: String in GENERATORS:
		if selected_generator != "all" and selected_generator != generator_name:
			continue
		var room_grid := generator_name == "room_grid"
		var max_attempts := (RoomGridGenerator.DEFAULT_MAX_ATTEMPTS if room_grid
			else DungeonGenerator.DEFAULT_MAX_ATTEMPTS)
		var generator_version := (RoomGridGenerator.GENERATOR_VERSION if room_grid
			else DungeonGenerator.GENERATOR_VERSION)
		var sizes := {}
		for size: String in BenchmarkStats.SIZES:
			if options["size"] != "all" and options["size"] != size:
				continue
			var config: Dictionary = GENERATORS[generator_name][size].duplicate()
			config["max_attempts"] = max_attempts
			var size_report := _benchmark_size(generator_name, size, config,
				options, godot_version)
			sizes[size] = size_report
			if size_report["final_failures"] > 0 or size_report["validation_failures"] > 0:
				failed = true
		generators[generator_name] = {
			"generator_version": generator_version,
			"sizes": sizes,
		}

	var report := {
		"godot_version": godot_version,
		"os_name": OS.get_name(),
		"processor_name": OS.get_processor_name(),
		"processor_count": OS.get_processor_count(),
	}
	if selected_generator == "all":
		report["generators"] = generators
	else:
		report["generator"] = selected_generator
		report.merge(generators[selected_generator])
	print("Godot %s | %s | %s (%d logical cores)" % [
		godot_version["string"], report["os_name"], report["processor_name"],
		report["processor_count"],
	])
	print("Seeds %d through %d (%d per preset)" % [
		options["start_seed"], options["end_seed"], options["seed_count"],
	])
	for generator_name: String in generators:
		print("\n### %s (generator version %d)\n" % [
			generator_name, generators[generator_name]["generator_version"],
		])
		_print_table(generators[generator_name]["sizes"])

	var output_path: String = options["output_path"]
	if not output_path.is_empty():
		var write_error := BenchmarkStats.write_report(output_path, report)
		if not write_error.is_empty():
			printerr("Benchmark error: %s" % write_error)
			failed = true
		else:
			print("\nJSON report: %s" % ProjectSettings.globalize_path(output_path))
	quit(1 if failed else 0)


func _benchmark_size(generator_name: String, size: String,
		config: Dictionary, options: Dictionary, godot_version: Dictionary) -> Dictionary:
	var durations_usec := PackedInt64Array()
	var memory_deltas := PackedInt64Array()
	var counts := BenchmarkStats.EMPTY_COUNTS.duplicate()
	var start_seed: int = options["start_seed"]
	var seed_count: int = options["seed_count"]
	var max_attempts: int = config["max_attempts"]
	var room_grid := generator_name == "room_grid"
	for i: int in seed_count:
		var seed_value := start_seed + i
		var memory_before := OS.get_static_memory_usage()
		var started_usec := Time.get_ticks_usec()
		var dungeon := (RoomGridGenerator.generate_dungeon(seed_value, config) if room_grid
			else DungeonGenerator.generate_dungeon(seed_value, config))
		var elapsed_usec := Time.get_ticks_usec() - started_usec
		var memory_after := OS.get_static_memory_usage()
		durations_usec.append(elapsed_usec)
		memory_deltas.append(memory_after - memory_before)

		var validated := false
		if dungeon["ok"]:
			var validation := (RoomGridGenerator.validate_dungeon(dungeon, config) if room_grid
				else DungeonGenerator.validate_dungeon(dungeon, config))
			validated = validation["valid"]
			if not validated:
				printerr("%s/%s seed %d failed benchmark validation: %s" % [
					generator_name, size, seed_value, "; ".join(validation["errors"]),
				])
		else:
			printerr("%s/%s seed %d returned %s: %s" % [
				generator_name, size, seed_value, dungeon["error"], dungeon["error_message"],
			])
		var outcome := BenchmarkStats.outcome_counts(dungeon, validated, max_attempts)
		for key: String in counts:
			counts[key] += outcome[key]
		# Release the measured layout before taking the next baseline.
		dungeon.clear()
	return BenchmarkStats.build_size_report(config, options, godot_version, counts,
		durations_usec, memory_deltas)


func _print_table(sizes: Dictionary) -> void:
	print("| Size | Map (tiles) | Avg ms | P95 ms | Max ms | Attempts | Retries | Final failures | Successes | Validated successes | Validation failures | Success rate | Avg static delta KB | Peak static delta KB | Est. grid KB |")
	print("|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|")
	for size: String in sizes:
		var row: Dictionary = sizes[size]
		var dims := BenchmarkStats.grid_dimensions(row["config"])
		print("| %s | %dx%d | %.3f | %.3f | %.3f | %d | %d | %d | %d | %d | %d | %.2f%% | %.3f | %.3f | %.3f |" % [
			size, dims.x, dims.y, row["average_ms"], row["p95_ms"], row["max_ms"],
			row["total_attempts"], row["total_retries"], row["final_failures"],
			row["success_count"], row["validated_success_count"], row["validation_failures"],
			row["success_rate"] * 100.0, row["average_static_memory_delta_kb"],
			row["peak_static_memory_delta_kb"], row["estimated_grid_kb"],
		])
