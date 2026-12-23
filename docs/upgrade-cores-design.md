# Lõi nâng cấp khi lên cấp

Ngày chốt: 22/12/2026. Lấy ý từ Vampire Survivors: mỗi lượt chơi ra một kiểu nhân vật khác nhau.

## Mục tiêu

- Nhặt đủ xu thì lên cấp, game dừng, hiện 3 lõi ngẫu nhiên, người chơi chọn đúng 1.
- Đầu lượt chỉ có đánh thường và lướt. Kỹ năng Q, E và C phải mở bằng lõi.
- Cùng seed và cùng thao tác thì ra cùng 3 lõi. Xem lại và Chơi tiếp cho đúng kết quả cũ.

Không làm ở bản này: tiến hóa vũ khí, đổi lại lựa chọn, loại bỏ lõi, giữ lõi giữa các lượt.

## Các cách đã cân nhắc

| Cách | Được | Mất |
|---|---|---|
| **Biến Q và E thành lõi (đã chọn)** | Giữ phần đã làm ở #154 và #157, lên cấp mở được kỹ năng thật | Phụ thuộc #154 |
| Bỏ hẳn Q và E | Gọn, giống Vampire Survivors hơn | Bỏ phần việc đã xong |

## Luật lên cấp

- Bắt đầu ở cấp 1. Từ cấp `n` lên cấp `n + 1` cần `5 + 2 × (n − 1)` xu: 5, 7, 9, 11...
- Tính xu nhặt trên sàn, xu tự bay về khi dọn phòng và xu Boss. Lượt mới không có cửa hàng nên xu chỉ dùng để lên cấp.
- Một lượt trung bình có khoảng 110 xu, tương ứng khoảng 8 lần lên cấp.
- Đủ nhiều cấp cùng lúc thì chọn lần lượt. Chết hoặc thắng lượt thì không hiện nữa.

## Danh sách lõi

| ID | Tên | Nhân vật | Cấp tối đa | Mỗi cấp |
|---|---|---|---:|---|
| `vitality` | Sinh lực | Cả hai | 5 | +20 máu tối đa và hồi 20 máu |
| `power` | Sức mạnh | Cả hai | 5 | +15% sát thương |
| `haste` | Nhanh tay | Cả hai | 5 | +10% tốc độ đánh |
| `swiftness` | Nhanh chân | Cả hai | 3 | +8% tốc độ chạy |
| `respite` | Hồi phục | Cả hai | 3 | Hồi 10 / 15 / 20 máu sau mỗi phòng |
| `focus` | Tập trung | Cả hai, khi đã có kỹ năng chủ động | 3 | −10% thời gian hồi kỹ năng |
| `poison` | Tẩm độc | Cả hai | 3 | Độc 3 / 5 / 7 sát thương mỗi 0,5 giây |
| `multishot` | Thêm tia | Cung thủ | 2 | 3 tia, rồi 5 tia |
| `pierce` | Tên xuyên | Cung thủ | 3 | Xuyên thêm 1 quái |
| `ricochet` | Tên nảy | Cung thủ | 3 | Nảy tường thêm 1 lần |
| `wide_slash` | Chém rộng | Chiến binh | 2 | Chém 5 ô, rồi cả 8 ô quanh người |
| `dash_slash` | Lướt chém | Chiến binh | 3 | +40% sát thương lướt |
| `fan_shot` | Bắn quạt (Q) | Cả hai | 3 | Mở Q, mỗi cấp sau +25% sát thương |
| `explosive_arrow` | Mũi tên nổ (E) | Cả hai | 3 | Mở E, mỗi cấp sau +25% sát thương |
| `arrow_rain` | Mưa tên (C) | Cung thủ | 3 | Gọi mưa tên 3 / 4 / 5 đợt, hồi 7 giây |
| `earthshatter` | Địa chấn (C) | Chiến binh | 3 | Gây sát thương quanh người, mỗi cấp sau +25% |

`multishot` tăng 2 tia mỗi cấp vì số tia chẵn không có tia nào bay thẳng vào chỗ đang ngắm.

## Luật ra 3 lõi

1. Chỉ xét lõi hợp nhân vật và chưa đủ cấp.
2. Có 40% khả năng thẻ đầu là lõi đang có mà chưa đủ cấp.
3. Các thẻ còn lại chọn đều, không trùng.
4. Luôn có ít nhất một lõi đòn đánh hoặc kỹ năng (từ `poison` trở xuống trong bảng) nếu còn.
5. Thiếu lõi thì thêm một thẻ dự phòng hồi 30 máu.

## Rương, cửa hàng và trang bị

Chốt ngày 22/12/2026: lượt mới bỏ cửa hàng, mũ, giáp và bùa, vì lõi đã thay phần nâng chỉ số.

- Phòng cửa hàng thành phòng chiến đấu.
- Rương kho báu cho chọn 1 trong 3 lõi, cùng màn chọn như khi lên cấp, không tính vào cấp.
- Túi đồ và 4 ô phím nhanh giữ lại, chỉ chứa bình máu, bình nổ và bình chạy nhanh. Yêu cầu FR-08 vẫn cần túi đồ.
- Bản ghi và lượt lưu cũ giữ luật cũ. Trong các lượt đó, phần thưởng trùng với lõi tăng lõi 1 cấp theo bảng `UpgradeCores.OFFER_CORES`.

## Bật và tắt

`Main.NEW_RUN_OPTIONS` đặt `upgrade_cores: true`, `merchants: false`, `equipment: false` cho lượt mới. Lượt thiếu khóa giữ luật cũ: Q và E dùng được ngay, có cửa hàng và trang bị.

## Thêm lõi mới

Lõi riêng của một nhân vật cũng làm theo cách này. Ví dụ với ID `my_core`:

1. `scripts/progression/upgrade_cores.gd`: thêm ID vào **cuối** `CORE_IDS` và một dòng vào `CORES`:
   `"my_core": {"max_level": 3, "character": "warrior", "attack": true}`.
   `character` là `ranger`, `warrior` hoặc `""` cho cả hai. Nhân vật khác sẽ không bao giờ gặp lõi này.
2. `scripts/localization/translations.gd`: thêm `core.my_core.name` và `core.my_core.description` ở cả `vi` và `en`. Mô tả có số thay đổi theo cấp thì thêm một nhánh trong `UpgradeCores.describe()`.
3. `scripts/ui/hud_icons.gd`: thêm hình vào `GRIDS` và một dòng vào `CORE_SYMBOLS`.
4. Tác dụng: đọc `player.get_core_level("my_core")` ở chỗ tính chỉ số hoặc ra đòn. Hàm trả về 0 khi chưa có lõi.
5. Hiệu ứng hình: `scripts/visuals/`. Âm thanh: thêm tên vào `NAMES` trong `scripts/audio/sfx_library.gd` rồi gọi `sound_manager.play("tên")`.

Kỹ năng bấm phím còn cần khai báo trong `scripts/combat/active_skills.gd` với **cùng ID** với lõi, khi đó kỹ năng tự khóa tới lúc chọn lõi. Phím Q và E đang dùng chung cho cả hai nhân vật; kỹ năng riêng dùng phím khác và chỉ mở cho đúng nhân vật.

Quy tắc bắt buộc: thời gian tính bằng tick, ngẫu nhiên có ảnh hưởng tới trận đấu phải lấy từ seed, hiệu ứng hình và âm thanh không được làm thay đổi trận đấu. `tests/test_core_chest.gd` báo ngay nếu lõi mới thiếu tên, hình hoặc sai nhân vật.
