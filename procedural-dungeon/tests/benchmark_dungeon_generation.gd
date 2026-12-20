extends SceneTree
## Headless benchmark for three room-grid run sizes and three BSP floor sizes.

const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const BenchmarkStats := preload("res://scripts/generation/benchmark_stats.gd")
const RunManager := preload("res://scripts/run_management/run_manager.gd")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")

const GENERATORS := {
	"room_grid": {
		# Overrides to Main.DEFAULT_RUN_CONFIG. Small is the config used by the game.
		"small": {},
		"medium": {
			"grid_cols": 7, "grid_rows": 7, "min_rooms": 8, "max_rooms": 12,
		},
		"large": {
			"grid_cols": 10, "grid_rows": 10, "min_rooms": 20, "max_rooms": 30,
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
			var config := Main.DEFAULT_RUN_CONFIG.duplicate() if room_grid else {}
			config.merge(GENERATORS[generator_name][size], true)
			config.get_or_add("max_attempts", max_attempts)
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
	var min_dimensions := Vector2i(2147483647, 2147483647)
	var max_dimensions := Vector2i.ZERO
	var room_floor_tiles := 0
	var room_count := 0
	var floor_configs: Array[Dictionary] = []
	for floor_number in range(1, RunManager.floor_count_of(config) + 1):
		floor_configs.append(RunManager.floor_config(config, floor_number))
	for i: int in seed_count:
		var seed_value := start_seed + i
		var elapsed_usec := 0
		var max_memory_delta := 0
		var generated := true
		var validated := true
		for floor_index in floor_configs.size():
			var floor_config := floor_configs[floor_index]
			var floor_seed := SeedUtils.floor_seed(seed_value, floor_index + 1)
			var memory_before := OS.get_static_memory_usage()
			var started_usec := Time.get_ticks_usec()
			var dungeon := (RoomGridGenerator.generate_dungeon(floor_seed, floor_config) if room_grid
				else DungeonGenerator.generate_dungeon(floor_seed, floor_config))
			elapsed_usec += Time.get_ticks_usec() - started_usec
			var memory_delta := OS.get_static_memory_usage() - memory_before
			max_memory_delta = memory_delta if floor_index == 0 else maxi(max_memory_delta, memory_delta)
			var outcome := BenchmarkStats.outcome_counts(dungeon, true, max_attempts)
			counts["total_attempts"] += outcome["total_attempts"]
			counts["total_retries"] += outcome["total_retries"]
			if not dungeon["ok"]:
				generated = false
				printerr("%s/%s seed %d floor %d returned %s: %s" % [
					generator_name, size, seed_value, floor_index + 1, dungeon["error"], dungeon["error_message"],
				])
				break
			var dimensions := Vector2i(dungeon["width"], dungeon["height"])
			min_dimensions = min_dimensions.min(dimensions)
			max_dimensions = max_dimensions.max(dimensions)
			for room in dungeon["rooms"]:
				var rect := Rect2i(room["position"], room["size"])
				room_count += 1
				for y in range(rect.position.y, rect.end.y):
					for x in range(rect.position.x, rect.end.x):
						room_floor_tiles += int(dungeon["tiles"][y][x] == 1)
			var validation := (RoomGridGenerator.validate_dungeon(dungeon, floor_config) if room_grid
				else DungeonGenerator.validate_dungeon(dungeon, floor_config))
			if not validation["valid"]:
				validated = false
				printerr("%s/%s seed %d floor %d failed benchmark validation: %s" % [
					generator_name, size, seed_value, floor_index + 1, "; ".join(validation["errors"]),
				])
			# Release the measured layout before taking the next baseline.
			dungeon.clear()
		counts["final_failures"] += int(not generated)
		counts["success_count"] += int(generated)
		counts["validated_success_count"] += int(generated and validated)
		counts["validation_failures"] += int(not validated)
		durations_usec.append(elapsed_usec)
		memory_deltas.append(max_memory_delta)
	var report := BenchmarkStats.build_size_report(config, options, godot_version, counts,
		durations_usec, memory_deltas)
	report["min_map_size"] = [min_dimensions.x, min_dimensions.y] if room_count > 0 else [0, 0]
	report["max_map_size"] = [max_dimensions.x, max_dimensions.y]
	report["average_room_floor_tiles"] = float(room_floor_tiles) / maxi(1, room_count)
	return report


func _print_table(sizes: Dictionary) -> void:
	print("| Size | Map bounds (tiles/floor) | Floors/sample | Avg ms | P95 ms | Max ms | Attempts | Retries | Final failures | Successes | Validated successes | Validation failures | Success rate | Avg static delta KB | Peak static delta KB | Max est. grid KB/floor |")
	print("|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|")
	for size: String in sizes:
		var row: Dictionary = sizes[size]
		var min_size: Array = row["min_map_size"]
		var max_size: Array = row["max_map_size"]
		var dims := "%dx%d" % max_size if min_size == max_size else "%d–%d x %d–%d" % [min_size[0], max_size[0], min_size[1], max_size[1]]
		print("| %s | %s | %d | %.3f | %.3f | %.3f | %d | %d | %d | %d | %d | %d | %.2f%% | %.3f | %.3f | %.3f |" % [
			size, dims, RunManager.floor_count_of(row["config"]), row["average_ms"], row["p95_ms"], row["max_ms"],
			row["total_attempts"], row["total_retries"], row["final_failures"],
			row["success_count"], row["validated_success_count"], row["validation_failures"],
			row["success_rate"] * 100.0, row["average_static_memory_delta_kb"],
			row["peak_static_memory_delta_kb"], row["estimated_grid_kb"],
		])
