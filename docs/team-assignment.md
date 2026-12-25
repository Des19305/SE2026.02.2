# Bảng phân công nhóm

Bảng này là bản trong `docs/` của mục **Bảng phân công** trong [README](../README.md#9-bảng-phân-công).
Đầu việc giai đoạn cuối lấy theo [issue #58](https://github.com/Des19305/SE2026.02.2/issues/58).
Quy trình branch, pull request và CI xem ở [`workflow.md`](workflow.md).

| Thành viên | Mảng phụ trách | Đầu việc giai đoạn cuối |
| --- | --- | --- |
| Hiển Long (@Des19305) | Trưởng nhóm, điều phối kiến trúc, tích hợp, CI và review. Inventory Manager, Equipment Manager và giao diện túi đồ/trang bị. | Hành vi cốt lõi của quái, màn kết quả thắng/thua (#36), tick cố định và replay theo input. |
| Văn Duy (@duy-tranvan) | Player, chỉ số, di chuyển, va chạm, Combat và Boss. | Giai đoạn 2 và thanh máu Boss, rương Treasure Room và mẫu báo lỗi. |
| Chí Kiên (@presence17) | Kiểm thử và phát hành. | Hiệu ứng và đạn địch, cân bằng quái, smoke test E2E (#37), bản build Windows/Web và GitHub Release. |
| Thanh Hùng (@n4tuh) | Dungeon generator, Room/Map, kiểm tra khả năng tái tạo theo seed và Run Management Backend. | Room-grid 3 tầng với hành lang có tường, API seed, replay từ record lưu đĩa, property test 1.000 seed và benchmark 3 kích thước. Sprite DungeonTileset II, fog-of-war, minimap, camera, âm thanh, vật cản, phần thưởng phòng, mũ/giáp và rương chọn 1 trong 3. |

## Đầu ra của đề và người chịu trách nhiệm

| Đầu ra | Người phụ trách |
| --- | --- |
| Generator tất định, property test 1.000 seed cho cả ba tầng mặc định, CI | @n4tuh |
| Combat, Inventory, 10 loại quái, Boss và điều kiện thắng | @duy-tranvan, @Des19305 |
| Boss có cơ chế riêng | @duy-tranvan |
| Replay theo seed và input theo tick | @Des19305 |
| Lưu và nạp run record | @n4tuh |
| Benchmark 3 kích thước và bảng kết quả ([`benchmark.md`](benchmark.md)) | @n4tuh |
| Bản build exe/web | @presence17 |
| Issue template có seed | @duy-tranvan |
| README, cách chạy, bảng phân công | @n4tuh |
| Smoke test E2E trên bản cuối | @presence17 |
