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
