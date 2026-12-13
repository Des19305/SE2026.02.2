---
name: Bug Report / Báo lỗi
about: Báo cáo lỗi kèm seed, phiên bản/commit và cấu hình để tái hiện tất định (Report a bug with deterministic reproduction details)
title: "[Bug] "
labels: bug
---

> Vui lòng điền đầy đủ các mục bắt buộc bên dưới để nhóm có thể tái hiện lỗi một cách tất định theo seed.
> *(Please fill in all required sections below so the team can deterministically reproduce the bug.)*

## 1. Seed *(Bắt buộc / Required)*

- **Seed:** `42` *(lấy từ HUD, popup kết quả thắng/thua, hoặc trường `"seed"` trong `user://runs/last_run.json`)*

## 2. Phiên bản / Commit (Version / Commit) *(Bắt buộc / Required)*

- **Godot:** `4.7.2` *(Standard, không phải .NET)*
- **Commit / Branch / Release tag:** *(ví dụ: kết quả `git rev-parse --short HEAD`, nhánh `main`, hoặc tag phát hành)*

## 3. Cấu hình chạy (Run Config) *(Bắt buộc / Required)*

Copy nguyên khối `"config"` (và `"seed"` ở mục 1) trực tiếp từ tệp `user://runs/last_run.json` để đảm bảo đúng cấu hình thực tế của lượt chơi:
*(Copy the raw `"config"` object directly from `user://runs/last_run.json`:)*

- **Windows:** `%APPDATA%\Godot\app_userdata\Procedural Dungeon\runs\last_run.json`
- **Linux:** `~/.local/share/godot/app_userdata/Procedural Dungeon/runs/last_run.json`
- **macOS:** `~/Library/Application Support/Godot/app_userdata/Procedural Dungeon/runs/last_run.json`

```json
{
  "layout": "room_grid",
  "grid_cols": 5,
  "grid_rows": 5,
  "room_width": 13,
  "room_height": 9,
  "min_rooms": 7,
  "max_rooms": 9,
  "min_boss_distance": 3
}
```

<details>
<summary>Tham khảo schema cấu hình hợp lệ (Valid config schemas)</summary>

- **Room-grid (`DEFAULT_RUN_CONFIG`):** `layout` chỉ nhận `"room_grid"` cùng các khóa `grid_cols`, `grid_rows`, `room_width`, `room_height`, `min_rooms`, `max_rooms` (tùy chọn `min_boss_distance`):

```json
{
  "layout": "room_grid",
  "grid_cols": 5,
  "grid_rows": 5,
  "room_width": 13,
  "room_height": 9,
  "min_rooms": 7,
  "max_rooms": 9,
  "min_boss_distance": 3
}
```

- **BSP:** Không có khóa `layout`; dùng các khóa phẳng `width`, `height`, `min_rooms`, `max_rooms`, `min_room_size`, `max_room_size`:

```json
{
  "width": 60,
  "height": 40,
  "min_rooms": 6,
  "max_rooms": 10,
  "min_room_size": 5,
  "max_room_size": 10
}
```

</details>

## 4. Các bước tái hiện (Steps to Reproduce) *(Bắt buộc / Required)*

1. Mở game / chạy từ Godot hoặc `godot --path procedural-dungeon` với seed và cấu hình ở trên.
2. ...
3. ...

## 5. Kết quả mong đợi (Expected Behavior) *(Bắt buộc / Required)*

Mô tả ngắn gọn hành vi đúng lẽ ra phải xảy ra.

## 6. Kết quả thực tế (Actual Behavior) *(Bắt buộc / Required)*

Mô tả lỗi thực tế đã xảy ra.

## 7. Ảnh chụp màn hình / Log lỗi (Screenshots / Console Logs) *(Tùy chọn / Optional)*

- Ảnh chụp màn hình hoặc video minh họa (nếu có).
- Log lỗi từ Godot Output / console (nếu có):

```text

```
