# ADR-002: Phát lại bằng tick cố định và input

- Trạng thái: Đang áp dụng, chốt điểm còn bỏ ngỏ trong [#38](https://github.com/Des19305/SE2026.02.2/issues/38)
- Quyết định: 10/12/2026 trong [#58](https://github.com/Des19305/SE2026.02.2/issues/58), ghép 12/12/2026 ở [#65](https://github.com/Des19305/SE2026.02.2/pull/65)
- Yêu cầu: FR-12, NFR-01
- Ghi lại ngày 25/12/2026 từ issue, PR và code đã có.

## Bối cảnh

Ở [#38](https://github.com/Des19305/SE2026.02.2/issues/38), bản đề xuất chọn phát lại theo tick, còn hai thành viên đề nghị chỉ phát lại bằng seed cho MVP. Lý do là code lúc đó chạy theo `delta` của từng khung hình, nên chuyển sang tick cố định là thay đổi lớn. Khi rà lại phần bắt buộc của đề, [#58](https://github.com/Des19305/SE2026.02.2/issues/58) ghi replay theo input là phần còn thiếu.

## Các cách đã cân nhắc

| Cách | Được | Mất |
|---|---|---|
| Chỉ lưu seed và config | Gần như có sẵn | Chỉ dựng lại bản đồ, không xem lại được trận đấu |
| **Seed, config và input theo tick (đã chọn)** | Dựng lại đúng diễn biến, bản ghi nhỏ | Mọi luật chơi phải chạy theo tick và tất định |

## Quyết định

Gameplay chạy 60 tick mỗi giây, không phụ thuộc tốc độ khung hình. Bản ghi lưu seed, config, phiên bản generator, phiên bản luật chơi và input theo tick. Phát lại là chạy một lượt mới rồi đưa input đã ghi vào đúng tick.

## Hệ quả

- Ngẫu nhiên ảnh hưởng trận đấu phải lấy từ seed. Hiệu ứng hình và tiếng dùng nguồn ngẫu nhiên riêng, không được đổi kết quả.
- Đổi luật chơi làm khác kết quả thì phải tăng `GAMEPLAY_VERSION`. Bản ghi khác phiên bản bị từ chối thay vì phát sai.
- Thao tác mới như lướt, mở rương hay chọn lõi phải được ghi vào bản ghi. Contract lướt và ngắm được chốt ở [#71](https://github.com/Des19305/SE2026.02.2/issues/71).
- Lỗi có thể tái hiện bằng bản ghi. Test so trạng thái giữa chừng và cuối trận nằm ở [`test_fixed_tick_replay.gd`](../../procedural-dungeon/tests/test_fixed_tick_replay.gd).
