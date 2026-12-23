extends "res://tests/test_case.gd"

const BenchmarkStats := preload("res://scripts/generation/benchmark_stats.gd")
const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")


func test_parse_args_defaults_and_overrides() -> void:
	var defaults := BenchmarkStats.parse_args(PackedStringArray())
	check_eq(defaults, {
		"error": "", "seed_count": 1000, "start_seed": 1, "end_seed": 1000,
		"size": "all", "generator": "room_grid", "output_path": "",
	}, "default arguments")
	for size: String in ["small", "medium", "large", "all"]:
		var options := BenchmarkStats.parse_args(PackedStringArray([
			"--seeds=12", "--start=20", "--size=" + size, "--generator=room_grid",
			"--out=user://a=b.json",
		]))
		check_eq(options, {
			"error": "", "seed_count": 12, "start_seed": 20, "end_seed": 31,
			"size": size, "generator": "room_grid", "output_path": "user://a=b.json",
		}, "arguments for %s" % size)


func test_parse_args_rejects_invalid_values() -> void:
	var cases := {
		"--size=huge": "--size must be",
		"--generator=other": "--generator must be",
		"--seeds=0": "positive integer",
		"--seeds=-1": "positive integer",
		"--seeds=1.5": "positive integer",
		"--seeds=18446744073709551617": "Last seed must be",
		"--start=-1": "--start:",
		"--start=2147483648": "--start:",
		"--out=": "Expected",
		"--size": "Expected",
		"--unknown=1": "Unknown option",
	}
	for arg: String in cases:
		var options := BenchmarkStats.parse_args(PackedStringArray([arg]))
		var error: String = options["error"]
		check(error.contains(cases[arg]), "expected an argument error for %s, got '%s'" % [arg, error])


func test_parse_args_accepts_seed_boundaries_and_rejects_overflow() -> void:
	var max_seed_arg := "--start=%d" % SeedUtils.MAX_SEED
	var last := BenchmarkStats.parse_args(PackedStringArray([max_seed_arg, "--seeds=1"]))
	check_eq(last["start_seed"], SeedUtils.MAX_SEED, "largest start seed")
	check_eq(last["end_seed"], SeedUtils.MAX_SEED, "largest end seed")
	var full := BenchmarkStats.parse_args(PackedStringArray([
		"--start=0", "--seeds=%d" % (SeedUtils.MAX_SEED + 1),
	]))
	check_eq(full["start_seed"], 0, "smallest start seed")
	check_eq(full["end_seed"], SeedUtils.MAX_SEED, "full inclusive range")
	var overflow := BenchmarkStats.parse_args(PackedStringArray([max_seed_arg, "--seeds=2"]))
	check_eq(overflow["error"], "Last seed must be at most %d" % SeedUtils.MAX_SEED, "seed range overflow")


func test_timing_stats_use_mean_and_nearest_rank_p95() -> void:
	var samples := PackedInt64Array()
	for i in range(20, 0, -1):
		samples.append(i * 1000)
	check_eq(BenchmarkStats.timing_stats(samples), {
		"average_ms": 10.5, "p95_ms": 19.0, "max_ms": 20.0,
	}, "timings for twenty unsorted samples")
	check_eq(samples[0], 20000, "timing stats preserve sample order")
	check_eq(BenchmarkStats.timing_stats(PackedInt64Array([1500])), {
		"average_ms": 1.5, "p95_ms": 1.5, "max_ms": 1.5,
	}, "timings for a single sample")
	check_eq(BenchmarkStats.timing_stats(PackedInt64Array()), {
		"average_ms": 0.0, "p95_ms": 0.0, "max_ms": 0.0,
	}, "timings for an empty sample")
	check_eq(BenchmarkStats.average(PackedInt64Array()), 0.0, "mean of an empty sample")


func test_outcome_counts_distinguish_retries_and_failures() -> void:
	var first := BenchmarkStats.outcome_counts({"ok": true, "attempts": 1}, true, 10)
	check_eq(first["total_attempts"], 1, "first attempt counted")
	check_eq(first["total_retries"], 0, "first attempt is not a retry")
	check_eq(first["validated_success_count"], 1, "validated success counted")

	var retried := BenchmarkStats.outcome_counts({"ok": true, "attempts": 3}, false, 10)
	check_eq(retried, {
		"total_attempts": 3, "total_retries": 2, "final_failures": 0,
		"success_count": 1, "validated_success_count": 0, "validation_failures": 1,
	}, "retried generation with a benchmark validation failure")

	var exhausted := BenchmarkStats.outcome_counts({
		"ok": false, "error": DungeonGenerator.ERR_GENERATION_FAILED,
	}, false, 10)
	check_eq(exhausted, {
		"total_attempts": 10, "total_retries": 9, "final_failures": 1,
		"success_count": 0, "validated_success_count": 0, "validation_failures": 0,
	}, "exhausted attempt budget")

	var rejected := BenchmarkStats.outcome_counts({
		"ok": false, "error": DungeonGenerator.ERR_INVALID_CONFIG,
	}, false, 10)
	check_eq(rejected["total_attempts"], 0, "invalid config is rejected before any attempt")
	check_eq(rejected["total_retries"], 0, "invalid config has no retries")
	check_eq(rejected["final_failures"], 1, "invalid config is a failed seed")


func test_build_size_report_includes_seed_config_and_metrics() -> void:
	var config := {"width": 32, "height": 32, "max_attempts": 10}
	var options := {"seed_count": 2, "start_seed": 5, "end_seed": 6}
	var godot_version := {"major": 4, "minor": 7}
	var counts := {
		"total_attempts": 12, "total_retries": 10, "final_failures": 1,
		"success_count": 1, "validated_success_count": 1, "validation_failures": 0,
	}
	var report := BenchmarkStats.build_size_report(config, options, godot_version, counts,
		PackedInt64Array([1000, 2000]), PackedInt64Array([1024, -512]))
	check_eq(report, {
		"config": config, "godot_version": godot_version,
		"seed_count": 2, "start_seed": 5, "end_seed": 6, "success_rate": 0.5,
		"total_attempts": 12, "total_retries": 10, "final_failures": 1,
		"success_count": 1, "validated_success_count": 1, "validation_failures": 0,
		"average_ms": 1.5, "p95_ms": 2.0, "max_ms": 2.0,
		"average_static_memory_delta_kb": 0.25, "peak_static_memory_delta_kb": 1.0,
		"estimated_grid_kb": 1.0,
	}, "complete size report")


func test_write_report_returns_error_for_invalid_path() -> void:
	var path := "res://tests/test_benchmark_stats.gd/benchmark.json"
	var error := BenchmarkStats.write_report(path, {"sizes": {}})
	check(error.begins_with("Cannot open "), "invalid path returns an open error")
	check(error.contains(path), "error identifies the path")


func test_grid_dimensions_for_bsp_and_room_grid_configs() -> void:
	var legacy := Main.DEFAULT_RUN_CONFIG.merged({"variable_room_shapes": false}, true)
	check_eq(BenchmarkStats.grid_dimensions(legacy), Vector2i(83, 63),
		"default room-grid dimensions include the walled corridors")
	check_eq(BenchmarkStats.grid_dimensions(Main.DEFAULT_RUN_CONFIG), Vector2i(85, 73),
		"variable room-grid upper bound includes 13x11 shaped rooms and one 15x11 boss room")
	check_eq(BenchmarkStats.grid_dimensions({"width": 50, "height": 40}), Vector2i(50, 40),
		"BSP config uses width and height")
	check_eq(BenchmarkStats.grid_dimensions({
		"grid_cols": 5, "grid_rows": 5, "room_width": 13, "room_height": 9,
	}), Vector2i(71, 51), "room-grid config matches RoomGridGenerator tile size")
	var room_grid_report := BenchmarkStats.build_size_report(
		{"grid_cols": 3, "grid_rows": 3, "room_width": 3, "room_height": 3},
		{"seed_count": 1, "start_seed": 1, "end_seed": 1}, {},
		BenchmarkStats.EMPTY_COUNTS.duplicate(), PackedInt64Array([1000]), PackedInt64Array([0]))
	check_eq(room_grid_report["estimated_grid_kb"], 169.0 / 1024.0,
		"room-grid report estimates grid size without width/height keys")
