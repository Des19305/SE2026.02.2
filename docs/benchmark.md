# Dungeon generation benchmark

## Run locally

Run from the repository root with Godot 4.7.2 available on `PATH`. These commands use the same 200 seeds per preset as CI.

**Windows PowerShell**

```powershell
godot --headless --path procedural-dungeon -s res://tests/benchmark_dungeon_generation.gd '--' '--seeds=200' '--out=user://benchmark.json'
```

**Linux**

```bash
godot --headless --path procedural-dungeon -s res://tests/benchmark_dungeon_generation.gd -- --seeds=200 --out=user://benchmark.json
```

The benchmark prints a Markdown table. Pass script options after `--`.

| Option | Default | Meaning |
|---|---|---|
| `--size=small\|medium\|large\|all` | `all` | Presets to run |
| `--generator=bsp\|room_grid\|all` | `bsp` | Generator to benchmark. `all` runs both generators. |
| `--seeds=N` | `1000` | Number of consecutive seeds per preset. Must be positive. |
| `--start=S` | `1` | First seed. The inclusive range must fit in `0..2147483647`. |
| `--out=PATH` | Omitted | Write a JSON report. `user://` points to the project's Godot user data directory. |

The JSON report groups results under `sizes` for a single generator. With `--generator=all`, each generator has a `sizes` object under `generators`. Each preset includes its effective config, Godot version, and inclusive seed range. The report also records the generator version, OS, processor name, and logical processor count. CI uploads `benchmark.log` and `benchmark.json` in the `dungeon-generation-benchmark` artifact. A final generation failure, a validation failure, or a report write error causes Godot to exit with a nonzero status and fails the CI workflow. CI still uploads the log and any JSON report written before the failure.

## BSP presets

| Size | Grid (tiles) | Room count | Room side (tiles) |
|---|---:|---:|---:|
| Small | 30 × 30 | 4–6 | 4–7 |
| Medium | 50 × 50 | 8–12 | 5–10 |
| Large | 100 × 100 | 20–30 | 5–10 |

Each preset uses `start + i` as the input seed for sample `i`. The accepted retry contract gives each seed up to 10 total attempts. Attempt `k` starts at zero and uses `seed + k * 1_000_003`.

The optional room-grid presets use 5 × 5, 7 × 7, and 10 × 10 grids of room slots, respectively. Each room interior is 13 × 9 tiles. The room count ranges are 4–5, 8–12, and 20–30.

## Metrics

| Metric | Definition |
|---|---|
| Avg, P95, max (ms) | Mean, nearest-rank 95th percentile (`ceil(0.95 × N)`), and maximum elapsed time across all generator calls. Timing uses `Time.get_ticks_usec()` and includes internal validation and retries. The separate benchmark validation and any scene setup or rendering are outside the timed call. |
| Attempts and retries | Attempts include the initial attempt. Retries count the attempts after the first for each seed. A seed that exhausts the budget contributes 10 attempts and 9 retries. Config rejection contributes zero attempts. |
| Final failures | Seeds for which the generator returned `ok = false`. |
| Successes | Seeds for which the generator returned `ok = true`. |
| Validated successes and validation failures | Generator successes that pass or fail a separate `validate_dungeon` call with the same config. |
| Success rate | Successes divided by seeds measured. Shown as a percentage in the table and a fraction in JSON. |
| Avg and peak static delta (KB) | Mean and largest signed difference between `OS.get_static_memory_usage()` immediately before and after each generator call. The second sample still holds the returned dungeon. Godot supplies static memory usage in debug builds. The delta measures net change across the call. |
| Estimated grid (KB) | `width × height / 1024`, assuming one byte per tile for a compact grid. Actual GDScript arrays and their integer values have additional storage overhead. |

## Results

Measured locally with Godot 4.7.2-stable (official, headless) on Windows 11, Intel Core i5-11400H (12 logical cores), seeds 1–1000 per preset (1000 samples each), commit `707101a`:

```powershell
godot --headless --path procedural-dungeon -s res://tests/benchmark_dungeon_generation.gd -- --generator=all --seeds=1000
```

### Room-grid generator (used by the game)

| Size | Map (tiles) | Avg ms | P95 ms | Max ms | Attempts | Retries | Final failures | Successes | Validated successes | Validation failures | Success rate | Avg static delta KB | Peak static delta KB | Est. grid KB |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Small | 71×51 | 1.273 | 1.604 | 3.079 | 1061 | 61 | 0 | 1000 | 1000 | 0 | 100.00% | 98.665 | 99.750 | 3.536 |
| Medium | 99×71 | 2.717 | 3.642 | 11.088 | 1001 | 1 | 0 | 1000 | 1000 | 0 | 100.00% | 189.347 | 192.332 | 6.864 |
| Large | 141×101 | 6.379 | 7.931 | 15.808 | 1000 | 0 | 0 | 1000 | 1000 | 0 | 100.00% | 384.821 | 392.770 | 13.907 |

### BSP generator

| Size | Map (tiles) | Avg ms | P95 ms | Max ms | Attempts | Retries | Final failures | Successes | Validated successes | Validation failures | Success rate | Avg static delta KB | Peak static delta KB | Est. grid KB |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Small | 30×30 | 0.463 | 0.560 | 1.070 | 1000 | 0 | 0 | 1000 | 1000 | 0 | 100.00% | 28.583 | 29.047 | 0.879 |
| Medium | 50×50 | 1.370 | 1.747 | 3.528 | 1000 | 0 | 0 | 1000 | 1000 | 0 | 100.00% | 70.732 | 72.125 | 2.441 |
| Large | 100×100 | 4.501 | 5.027 | 10.318 | 1000 | 0 | 0 | 1000 | 1000 | 0 | 100.00% | 264.452 | 264.848 | 9.766 |

### Observations

- Every preset generated and validated all 1000 seeds with zero final failures.
- Time and memory grow roughly linearly with map area: the large room-grid floor (≈14,200 tiles) takes ≈6.4 ms on average (P95 < 8 ms), well under one 60 FPS frame.
- The small room-grid preset needs the most retries (61 over 1000 seeds, ≈6%) because a 5×5 slot grid with 4–5 rooms more often fails placement constraints; every retry is deterministic (`seed + k × 1_000_003`).
- The static memory delta is the net allocation held by the returned dungeon (tile rows, room and door dictionaries), so it exceeds the compact 1-byte-per-tile estimate.
- CI runs the same benchmark with 200 seeds per preset on `ubuntu-24.04` and uploads the `dungeon-generation-benchmark` artifact; absolute times there differ from this machine.
