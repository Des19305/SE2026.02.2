# ADR-001: Thêm generator room-grid bên cạnh BSP

- Trạng thái: Đang áp dụng
- Quyết định: 05/12/2026, [#42](https://github.com/Des19305/SE2026.02.2/pull/42)
- Yêu cầu: FR-01, FR-02, FR-04
- Ghi lại ngày 25/12/2026 từ issue, PR và code đã có.

## Bối cảnh

Game chơi theo phòng: vào phòng thì cửa khóa, dọn hết quái thì cửa mở. [#38](https://github.com/Des19305/SE2026.02.2/issues/38) ban đầu chốt giữ nguyên generator BSP và chỉ đặt luật phòng lên trên, để không mất contract, test và benchmark đã có.

Với BSP, hành lang có thể chạm phòng ở nhiều chỗ nên cửa phải suy ra từ các ô đi được quanh phòng. Review của [#42](https://github.com/Des19305/SE2026.02.2/pull/42) cũng nêu rủi ro nhận nhầm cửa trên bố cục BSP.

## Các cách đã cân nhắc

| Cách | Được | Mất |
|---|---|---|
| Chỉ dùng BSP, thêm luật phòng | Không phải viết generator mới | Cửa phải dò lại, phòng to nhỏ khó đoán |
| Thay hẳn BSP | Chỉ còn một generator | Seed cũ, test và benchmark cũ mất giá trị |
| **Thêm room-grid, giữ BSP (đã chọn)** | Cửa có sẵn trong dữ liệu, seed BSP cũ không đổi | Phải giữ hai generator |

## Quyết định

Thêm `room_grid_generator.gd` riêng. Config có `"layout": "room_grid"` thì dùng generator mới, còn lại dùng BSP. Game mặc định dùng room-grid.

## Hệ quả

- Config được lưu trong bản ghi lượt chơi, nên phát lại đúng generator đã dùng.
- Mỗi generator có `GENERATOR_VERSION` và một test giữ nguyên bố cục của seed `12345`.
- Property test và benchmark phải chạy cho cả hai.
- Hành lang ([#92](https://github.com/Des19305/SE2026.02.2/pull/92)) và phòng nhiều hình dạng ([#141](https://github.com/Des19305/SE2026.02.2/pull/141)) được thêm sau bằng khóa config, không làm đổi bố cục của config cũ.
