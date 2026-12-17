# Dungeon generation benchmark

## Run locally

Run from the repository root with Godot 4.7.2 available on `PATH`. These commands use the same 200 seeds per preset as CI.

**Windows PowerShell**

```powershell
godot --headless --audio-driver Dummy --path procedural-dungeon -s res://tests/benchmark_dungeon_generation.gd '--' '--generator=all' '--seeds=200' '--out=user://benchmark.json'
```

**Linux**

```bash
godot --headless --audio-driver Dummy --path procedural-dungeon -s res://tests/benchmark_dungeon_generation.gd -- --generator=all --seeds=200 --out=user://benchmark.json
```

The benchmark prints a Markdown table. Pass script options after `--`.

| Option | Default | Meaning |
|---|---|---|
| `--size=small\|medium\|large\|all` | `all` | Presets to run |
| `--generator=bsp\|room_grid\|all` | `room_grid` | Generator to benchmark. `all` runs both generators. |
| `--seeds=N` | `1000` | Number of consecutive seeds per preset. Must be positive. |
| `--start=S` | `1` | First seed. The inclusive range must fit in `0..2147483647`. |
| `--out=PATH` | Omitted | Write a JSON report. `user://` points to the project's Godot user data directory. |

The JSON report groups results under `sizes` for a single generator. With `--generator=all`, each generator has a `sizes` object under `generators`. Each preset includes its effective config, Godot version, and inclusive seed range. The report also records the generator version, OS, processor name, and logical processor count. CI uploads `benchmark.log` and `benchmark.json` in the `dungeon-generation-benchmark` artifact. A final generation failure, a validation failure, or a report write error causes Godot to exit with a nonzero status and fails the CI workflow. CI still uploads the log and any JSON report written before the failure.

## Presets

The small room-grid preset uses `Main.DEFAULT_RUN_CONFIG`. The other room-grid presets change the slot grid and room-count limits. All three use 13 × 9 room interiors, walled corridors 4 tiles long and 3 tiles wide, and a minimum boss distance of 3 room steps. Each sample generates three floors using `SeedUtils.floor_seed()` and `RunManager.floor_config()`.

| Room-grid size | Slot grid | Tiles per floor | Floor 1 rooms | Floor 2 rooms | Floor 3 rooms |
|---|---:|---:|---:|---:|---:|
| Small (game default) | 5 × 5 | 91 × 71 | 7–9 | 8–10 | 9–11 |
| Medium | 7 × 7 | 129 × 101 | 8–12 | 9–13 | 10–14 |
| Large | 10 × 10 | 186 × 146 | 20–30 | 21–31 | 22–32 |

Each BSP sample generates one floor.

| Size | Grid (tiles) | Room count | Room side (tiles) |
|---|---:|---:|---:|
| Small | 30 × 30 | 4–6 | 4–7 |
| Medium | 50 × 50 | 8–12 | 5–10 |
| Large | 100 × 100 | 20–30 | 5–10 |

Each preset uses `start + i` as the input seed for sample `i`. The retry budget is 10 total attempts per floor. Attempt `k` starts at zero and uses `floor_seed + k * 1_000_003`.

## Metrics

| Metric | Definition |
|---|---|
| Avg, P95, max (ms) | Mean, nearest-rank 95th percentile (`ceil(0.95 × N)`), and maximum of total generation time per seed. Each total sums the timed generator calls for that seed. Timing uses `Time.get_ticks_usec()` and includes internal validation and retries. Separate validation, scene setup, and rendering take place outside the timed calls. |
| Attempts and retries | Summed across all attempted floors. Each floor contributes one initial attempt and up to nine retries. Config rejection contributes zero attempts. |
| Final failures | Seeds for which at least one floor returned `ok = false`. |
| Successes | Seeds for which every floor returned `ok = true`. |
| Validated successes and validation failures | A validated success generated all floors and passed a separate `validate_dungeon` call per floor. A validation failure is a seed with at least one floor failing that separate check. |
| Success rate | Successes divided by seeds measured. The table reports a percentage and JSON reports a fraction. |
| Avg and peak static delta (KB) | For each seed, take the largest net difference in `OS.get_static_memory_usage()` across its floor generation calls. Report the mean and maximum of those differences. The second reading still holds the returned floor. Godot supplies static memory usage in debug builds. |
| Estimated grid (KB/floor) | `width × height / 1024`, assuming one byte per tile for a compact grid. Actual GDScript arrays and their integer values have additional storage overhead. |

## Results

Measured on 2026-12-13 with Godot 4.7.2-stable (official, `ed1daf0bf`), headless with the Dummy audio driver, on Windows (build 26300.10251), Intel Core i5-11400H @ 2.70 GHz (12 logical cores). Each preset used seeds 1–1000. Both generators reported version `1`.

```powershell
godot --headless --audio-driver Dummy --path procedural-dungeon -s res://tests/benchmark_dungeon_generation.gd '--' '--generator=all' '--seeds=1000' '--out=user://benchmark.json'
```

### Room-grid generator (used by the game)

| Size | Map (tiles/floor) | Floors/sample | Avg ms | P95 ms | Max ms | Attempts | Retries | Final failures | Successes | Validated successes | Validation failures | Success rate | Avg static delta KB | Peak static delta KB | Est. grid KB/floor |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Small | 91×71 | 3 | 7.795 | 8.424 | 14.797 | 3262 | 262 | 0 | 1000 | 1000 | 0 | 100.00% | 222.998 | 228.473 | 6.310 |
| Medium | 129×101 | 3 | 10.892 | 12.271 | 24.721 | 3025 | 25 | 0 | 1000 | 1000 | 0 | 100.00% | 396.876 | 406.574 | 12.724 |
| Large | 186×146 | 3 | 24.094 | 26.347 | 35.288 | 3000 | 0 | 0 | 1000 | 1000 | 0 | 100.00% | 842.034 | 862.082 | 26.520 |

### BSP generator

| Size | Map (tiles/floor) | Floors/sample | Avg ms | P95 ms | Max ms | Attempts | Retries | Final failures | Successes | Validated successes | Validation failures | Success rate | Avg static delta KB | Peak static delta KB | Est. grid KB/floor |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Small | 30×30 | 1 | 0.423 | 0.504 | 0.759 | 1000 | 0 | 0 | 1000 | 1000 | 0 | 100.00% | 28.852 | 29.316 | 0.879 |
| Medium | 50×50 | 1 | 1.217 | 1.415 | 1.725 | 1000 | 0 | 0 | 1000 | 1000 | 0 | 100.00% | 71.001 | 72.395 | 2.441 |
| Large | 100×100 | 1 | 4.159 | 4.434 | 8.410 | 1000 | 0 | 0 | 1000 | 1000 | 0 | 100.00% | 264.722 | 264.848 | 9.766 |

### Observations

- Every preset generated and validated all 1000 seeds. The room-grid presets generated 3,000 floors each.
- The small room-grid preset used 262 retries across 3,000 floors. Its 7.795 ms mean and 8.424 ms P95 are totals for all three floors of a run.
- The measured memory delta includes Godot's tile arrays, room dictionaries, and doors. The grid estimate assumes a single byte per tile.
- CI runs 200 seeds per preset on `ubuntu-24.04` and uploads the `dungeon-generation-benchmark` artifact.
