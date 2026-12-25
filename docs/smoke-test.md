# Checklist chơi thử

Dùng cho [issue #37](https://github.com/Des19305/SE2026.02.2/issues/37). Người chơi thử làm từng bước trên bản dựng, không chạy từ Godot Editor. Test tự động không thay được phần này.

Kết quả ghi một trong ba giá trị: **Đạt**, **Trượt**, **Bị chặn**. Dòng chưa chơi để **Chưa chạy**.

## Thông tin lượt thử

| Mục | Giá trị |
|---|---|
| Người thử | |
| Ngày giờ | |
| Phiên bản hoặc commit | |
| Bản dựng | Windows hoặc Web |
| Máy và hệ điều hành | |
| Seed đã dùng | |

## Các bước

| Mã | Nội dung | Tiêu chí | Cách làm | Kết quả mong đợi | Kết quả |
|---|---|---|---|---|---|
| ST-01 | Mở game | AC-GEN-01 | Mở bản dựng khi đã tắt mạng. | Menu chính hiện ra, không báo lỗi. | Chưa chạy |
| ST-02 | Chơi với seed nhập tay | AC-SEED-01 | **Chơi mới** → nhập seed `42` → bắt đầu. Nhấn `Esc`. | Vào tầng 1. Menu tạm dừng ghi `Seed: 42`. | Chưa chạy |
| ST-03 | Seed sai | AC-SEED-01 | **Chơi mới** → nhập `12a`. | Báo seed chỉ được chứa chữ số, không vào trận. | Chưa chạy |
| ST-04 | Cùng seed cùng bản đồ | AC-GEN-03 | Chơi seed `42` hai lần, đi qua cùng các phòng, chụp minimap (phím `M`) mỗi lần. | Hai ảnh có cùng vị trí và hình dạng phòng. | Chưa chạy |
| ST-05 | Di chuyển và va chạm | AC-GAME-01 | Đi tám hướng, đẩy vào tường và cột đá. | Nhân vật đi mượt, không xuyên tường hay cột. | Chưa chạy |
| ST-06 | Cửa khóa | AC-GAME-01 | Vào một phòng có quái rồi thử quay ra. | Cửa đóng tới khi hạ hết hai đợt quái, sau đó mở. | Chưa chạy |
| ST-07 | Đánh và nhận sát thương | AC-GAME-02 | Đánh quái bằng cả Cung thủ và Chiến binh, rồi để quái đánh trúng. | Quái mất máu và chết. Máu người chơi giảm đúng lúc trúng đòn. | Chưa chạy |
| ST-08 | Các loại quái | AC-GAME-03 | Chơi qua ba tầng, ghi lại loại quái đã gặp. | Gặp ít nhất ba loại có cách đánh khác nhau rõ ràng. | Chưa chạy |
| ST-09 | Túi đồ và ô nhanh | AC-INV-01 | Nhặt bình máu, mở túi bằng `R`, đóng túi, bị thương rồi nhấn phím ô nhanh. | Số bình tăng khi nhặt, giảm một khi dùng, máu hồi lên. | Chưa chạy |
| ST-10 | Lên cấp và chọn lõi | AC-INV-01 | Nhặt đủ xu để lên cấp, chọn một thẻ. Mở rương bằng `F`. | Game dừng khi chọn. Lõi đã chọn có tác dụng ngay. | Chưa chạy |
| ST-11 | Boss và cầu thang | AC-GAME-04 | Hạ boss tầng 1 rồi bước lên cầu thang. | Boss đổi cách đánh khi còn nửa máu. Boss chết mới có cầu thang. Xuống tầng 2 vẫn giữ lõi và bình. | Chưa chạy |
| ST-12 | Thắng | AC-RUN-01 | Hạ boss tầng 3. | Màn kết quả ghi **Chiến thắng** cùng seed. Vào phòng boss mà chưa hạ boss thì không thắng. | Chưa chạy |
| ST-13 | Thua | AC-RUN-01 | Để nhân vật hết máu. | Màn kết quả ghi **Thất bại** cùng seed. | Chưa chạy |
| ST-14 | Xem phát lại | AC-SEED-02 | Ở màn kết quả, chọn **Xem phát lại**. | Diễn biến và kết quả giống lượt vừa chơi. Phím bấm không can thiệp được. | Chưa chạy |
| ST-15 | Chơi lại | AC-SEED-02 | Ở màn kết quả, chọn **Chơi lại**. | Lượt mới dùng đúng seed và nhân vật cũ. | Chưa chạy |
| ST-16 | Mở lại game | AC-SEED-01 | Đóng game khi đã có một lượt hoàn tất, rồi mở lại. | Game mở bình thường, cài đặt và ngôn ngữ được giữ. | Chưa chạy |
| ST-17 | Chơi tiếp | AC-SAVE-01 | Xuống tầng 2, về menu, đóng game, mở lại rồi chọn **Chơi tiếp**. | Vào lại tầng 2 với lõi, xu và bình như lúc mới xuống tầng. | Chưa chạy |
| ST-18 | Đổi ngôn ngữ | AC-LANG-01 | Đổi sang tiếng Anh trong Cài đặt, đóng game rồi mở lại. | Giao diện vẫn là tiếng Anh. | Chưa chạy |

## Khi có dòng Trượt

Mở issue theo [mẫu báo lỗi](../.github/ISSUE_TEMPLATE/bug_report.md) với seed, phiên bản và các bước đã làm, rồi ghi số issue vào cột kết quả.
