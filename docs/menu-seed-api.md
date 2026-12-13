# Seed API cho menu bắt đầu

Phần của Hùng (B1, bảng phân công 12/12): hàm để menu gọi khi bắt đầu lượt chơi.
Menu (Long) chỉ cần làm UI rồi gọi các hàm dưới đây; mọi logic seed nằm trong `main.gd`.

## Cách 1: menu là scene riêng, đổi scene sang `main.tscn`

```gdscript
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")

# Nút "Chơi" của menu
func _on_play_pressed() -> void:
	var text: String = seed_input.text            # ô nhập seed, để trống = ngẫu nhiên
	if text.strip_edges().is_empty():
		Main.queue_start_seed(Main.RANDOM_SEED)
	else:
		var parsed := SeedUtils.parse_seed(text)  # res://scripts/generation/seed_utils.gd
		if not parsed["ok"]:
			error_label.text = parsed["error"]     # "Seed must contain only digits 0-9", ...
			return
		Main.queue_start_seed(parsed["seed"])
	get_tree().change_scene_to_file("res://main.tscn")
```

`main.tscn` đọc seed đã xếp hàng trong `_ready()` rồi xóa nó. Không xếp hàng gì thì game vẫn vào thẳng seed 42 như trước.

## Cách 2: menu nằm trong `main.tscn` (hoặc nút "Chơi lại với seed khác" giữa trận)

```gdscript
var result := main.start_run_from_seed_text(seed_input.text)  # trống = ngẫu nhiên
if not result["ok"]:
	error_label.text = result["error"]   # lượt đang chơi (nếu có) vẫn giữ nguyên
```

Muốn mở game mà chưa chạy lượt nào (menu che lên trước): đặt `auto_start_run = false` trên node Main.

## Danh sách hàm

| Hàm | Ý nghĩa |
| --- | --- |
| `start_run_with_seed(seed := RANDOM_SEED) -> Dictionary` | Bắt đầu lượt trên tầng mặc định. Seed âm = ngẫu nhiên. Lượt đang chơi bị bỏ (lưu `status: "abandoned"`, không hiện popup kết quả, không replay được). Bỏ pause nếu đang pause. |
| `start_run_from_seed_text(text) -> Dictionary` | Giống trên nhưng nhận chữ người chơi gõ (bỏ khoảng trắng, số 0 ở đầu). Sai định dạng trả `ok = false` + `error` của `SeedUtils`. |
| `get_current_seed() -> int` | Seed lượt đang chơi, `-1` nếu chưa có. |
| `Main.queue_start_seed(seed)` / `has_queued_start_seed()` / `take_queued_start_seed()` | Xếp hàng seed trước khi đổi scene. |
| `auto_start_run` (export, mặc định `true`) | Tắt để `_ready()` không tự chạy seed 42. |
| `RunManager.abandon_run()` | Bỏ lượt đang chơi mà không ghi kết quả. |

Kết quả trả về giống `start_run()`: `{"ok", "error", "seed", "dungeon"}`.
Test: `procedural-dungeon/tests/test_start_seed_api.gd`.

## Nhiều tầng

Cấu hình mặc định (`Main.DEFAULT_RUN_CONFIG`) có thêm khóa `"floors": 3`. Cấu hình hoặc run record không có khóa này vẫn là lượt 1 tầng như cũ, nên replay cũ không đổi.

- Tầng `n` sinh từ `SeedUtils.floor_seed(seed, n)`; tầng 1 chính là `seed`. Cấu hình tầng `n` là `RunManager.floor_config(config, n)` (thêm `n - 1` phòng).
- Hạ Boss tầng chưa phải cuối: mở cửa, đặt cầu thang (`Main.get_staircase_cell()`) ở ô Boss. Bước lên cầu thang thì cuối tick đó gọi `RunManager.start_next_floor()`. Bộ đếm tick không reset, input vẫn ghi tiếp vào cùng run record, nên replay đi qua đúng các tầng.
- Hạ Boss tầng cuối: `end_run(true, "boss defeated")` như trước.
- Tín hiệu cho UI và âm thanh: `Main.floor_changed(floor_number, floor_count)` (phát cả lúc bắt đầu lượt), `RunManager.floor_started(floor_number, floor_seed, dungeon)` (chỉ tầng 2 trở đi).
- Màn kết quả: `run_manager.last_run["floor"]` là tầng đã tới. Đang chơi: `main.current_floor`, `main.floor_count`.

Test: `procedural-dungeon/tests/test_floors.gd`.
