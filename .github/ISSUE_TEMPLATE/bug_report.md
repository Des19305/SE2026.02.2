---
name: Bug Report / Báo lỗi
about: Báo cáo lỗi kèm seed, phiên bản/commit và cấu hình để tái hiện tất định (Report a bug with deterministic reproduction details)
title: "[Bug] "
labels: bug
---

> Vui lòng điền đầy đủ các mục bắt buộc bên dưới để nhóm có thể tái hiện lỗi một cách tất định theo seed.
> *(Please fill in all required sections below so the team can deterministically reproduce the bug.)*

## 1. Seed *(Bắt buộc / Required)*

- **Seed:** `42` *(lấy từ HUD hoặc popup kết quả thắng/thua)*

## 2. Phiên bản / Commit (Version / Commit) *(Bắt buộc / Required)*

- **Godot:** `4.7.2` *(Standard, không phải .NET)*
- **Commit / Branch / Release tag:** *(ví dụ: kết quả `git rev-parse --short HEAD`, nhánh `main`, hoặc tag phát hành)*

## 3. Cấu hình chạy (Run Config) *(Bắt buộc / Required)*

- **Cấu hình:** `DEFAULT_RUN_CONFIG` *(hoặc ghi rõ thông số tùy chỉnh bên dưới; có thể lấy trường `config` trong `user://runs/last_run.json`)*
  - `layout`: `room_grid` *(hoặc `bsp`)*
  - `grid_cols` / `grid_rows`: `5` / `5`
  - `room_width` / `room_height`: `13` / `9`
  - `min_rooms` / `max_rooms`: `4` / `5`
  - Thông số khác / độ khó *(nếu có)*:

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
