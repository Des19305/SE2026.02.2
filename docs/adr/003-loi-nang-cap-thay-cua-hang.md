# ADR-003: Lõi nâng cấp thay cửa hàng và trang bị

- Trạng thái: Đang áp dụng cho lượt chơi mới
- Quyết định: 22/12/2026, [#163](https://github.com/Des19305/SE2026.02.2/issues/163), [#162](https://github.com/Des19305/SE2026.02.2/pull/162)
- Yêu cầu: FR-08 và mục tiêu mỗi lượt chơi một khác
- Ghi lại ngày 25/12/2026 từ issue, PR và code đã có.

## Bối cảnh

Trước đó lượt nào cũng có sẵn kỹ năng `Q` và `E`, đồ mua chủ yếu chỉ cộng chỉ số, và phải tới cửa hàng hoặc rương mới mạnh lên. Chiến binh cầm kiếm mà vẫn bắn tên như Cung thủ.

## Các cách đã cân nhắc

| Cách | Được | Mất |
|---|---|---|
| Giữ cửa hàng và trang bị | Không phải đổi gì | Các lượt giống nhau |
| Dùng lõi, bỏ hẳn `Q` và `E` | Gọn hơn | Bỏ phần kỹ năng đã làm xong |
| **Dùng lõi, `Q` và `E` mở bằng lõi (đã chọn)** | Giữ kỹ năng đã có, lên cấp mở được chiêu thật | Phụ thuộc phần kỹ năng ở [#154](https://github.com/Des19305/SE2026.02.2/pull/154) |

## Quyết định

Xu dùng để lên cấp. Mỗi lần lên cấp, game dừng và cho chọn một trong tối đa ba lõi lấy theo seed. Lượt mới tắt cửa hàng và trang bị bằng khóa config `merchants` và `equipment`. Mã cũ được giữ lại.

## Hệ quả

- Túi đồ vẫn còn để đáp ứng FR-08, nhưng lượt mới chỉ chứa bình.
- Config thiếu các khóa mới vẫn chạy luật cũ, nên phải giữ mã và test của cả hai luật.
- Lựa chọn lõi là một thao tác được ghi vào bản ghi, xem ADR-002.
- Cân bằng xu phải làm lại. Con số từng lõi nằm ở [`upgrade-cores-design.md`](../upgrade-cores-design.md).
