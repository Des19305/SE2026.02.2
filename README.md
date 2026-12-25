# Procedural Dungeon — SE2026.02.2

## 1. Giới thiệu

**GAME-2D-02** là đề tài roguelike 2D với dungeon được sinh thủ tục theo seed.
Cùng seed, cấu hình sinh map và phiên bản generator sẽ cho cùng bố cục dungeon.

- Generator kiểm tra tính hợp lệ của dungeon và thử lại theo một chuỗi seed tất định nếu lần sinh trước thất bại.
- Game mặc định dùng bố cục room-grid với sáu hình phòng sinh theo seed gồm chữ nhật, bát giác bậc thang, chữ L, T, Z và chữ thập. Các phòng thường rộng 11 hoặc 13 ô, cao 9 hoặc 11 ô, còn phòng Boss có khung 15×11 ô. Sương mù xám xanh trong mờ có mép chuyển mềm và trôi chậm. Sương tan trong 0,3 giây khi bước vào phòng mới, biến mất hoàn toàn ở phòng đã ghé, tường quanh phòng và hành lang đã đi qua, kể cả khi xem toàn tầng. Sương đặt lại khi sang tầng mới hoặc bắt đầu lượt chơi mới (kể cả replay). Quái, thanh máu, rương và vật phẩm ở phòng chưa khám phá bị ẩn cho tới khi người chơi bước vào.
- Camera bám giữa nhân vật, nhìn chếch mượt về phía chuột tối đa một ô khi ngắm tự do và tự điều chỉnh zoom theo kích thước phòng, có khoảng đệm để thấy hình dáng phòng và quái. Đầu mỗi tầng camera cho xem toàn tầng rồi zoom vào phòng xuất phát. Các đòn đánh có rung/giật theo hướng; lần đầu vào phòng boss mỗi tầng camera lia tới boss trong 1,8 giây (bấm phím hoặc chuột để bỏ qua), còn khi hạ boss có hiệu ứng zoom gần và chậm 0,7 giây. Các hiệu ứng không thay đổi nội dung fixed tick hoặc replay.
- Cốt truyện: bạn bị nhốt trong một hầm ngục sống, mỗi lần gục ngã nó xếp lại mọi căn phòng. Muốn thoát phải hạ ba kẻ canh giữ và phá Trái Tim Hầm Ngục ở tầng 3. Lần chơi đầu có đoạn mở đầu ngắn, mục tiêu hiện tại luôn nằm dưới bảng máu, và mỗi gợi ý cách chơi chỉ hiện một lần (nhớ trong `user://runs/story.cfg`). Phần này chỉ là chữ, không ảnh hưởng seed hay replay.
- Trong Settings, tùy chọn **Giảm rung lắc** giảm mạnh rung/giật, tắt nhìn chếch và cảnh chậm khi hạ boss, đồng thời giữ sương mù đứng yên. Thiết lập được lưu cùng Auto-Aim trong `user://settings.cfg`.
- Người chơi di chuyển mượt theo tám hướng, tự ngắm quái gần nhất trong tầm nhìn để bắn tên, quản lý bình trong túi đồ và dùng nhanh qua bốn ô hotbar.
- Có mười loại quái thường và ba Boss, chia theo tầng (xem [`docs/floor-roster.md`](docs/floor-roster.md)):

  | Tầng | Giao diện | Quái thường | Boss (máu trong trận) |
  |---|---|---|---|
  | 1 | Hầm ngục | `Crawler`, `Spitter`, `Rusher`, `Poison Slime`, `Exploder` | Brood Mother (1200) |
  | 2 | Hầm mộ | `Crypt Guard` (cận chiến, đập đất AoE), `Bone Archer` (bắn đơn/quạt 3 tên), `Grave Witch` (lời nguyền làm chậm + sát thương theo thời gian) cùng 40% quái tầng 1; quái Hầm mộ có 30% tỉ lệ hồi sinh 1 lần | The Crypt Warden (1625) |
  | 3 | Vực sâu địa ngục | `Fire Imp` (bắn xa, gây cháy), `Lava Orc` (cận chiến, chết để lại vũng dung nham), `Exploder` | Chúa Tể Địa Ngục (3500) |

- Cả ba Boss có hai giai đoạn, sang giai đoạn 2 khi còn nửa máu. Chúa Tể Địa Ngục ở giai đoạn 1 lao tới và để lại vệt dung nham, sang giai đoạn 2 hóa thành pháo đài đứng yên giữa phòng, bắn cầu lửa gây cháy. Mỗi tầng sau, quái thường thêm 30% máu và 15% sát thương so với tầng 1.
- Bước vào phòng có quái thì cửa gỗ có ổ khóa đóng lại và rung khi người chơi cố đi qua. Hai đợt có 2–4 quái ở tầng 1, mỗi tầng sau thêm một con, điều chỉnh số lượng theo diện tích sàn và sinh cách người chơi ít nhất ba ô theo một trong hai trục. Bảng ở giữa phía trên hiển thị chân dung từng quái, số quái đã hạ và đợt hiện tại. Hạ hết quái thì cửa mở và hiện thông báo dọn sạch phòng.
- Phòng chiến đấu có vật cản: cột đá có viền đậm và bệ sáng màu đánh dấu ô chặn đường đi và đạn. Thùng gỗ chặn tương tự nhưng bắn vỡ được và có thể rơi đồ.
- Dọn xong phòng chiến đấu sẽ rơi 2–4 xu (luật cũ có cửa hàng: 1–3 xu), đôi khi có tim hồi máu hoặc bình máu (luật cũ có thêm mũ và giáp). Boss tầng 1 và 2 rơi thêm 15 xu (luật cũ: 10 xu). Xu nảy ra khi quái chết. Xu còn trên sàn phòng khi dọn xong tự bay cong về người chơi và được cộng ngay trong tick đó nếu người chơi còn sống; thanh kinh nghiệm đầy dần theo từng xu tới nơi. Tim và bình cần đi tới ô chứa đồ để nhặt.
- Lượt chơi mới dùng lõi nâng cấp thay cho cửa hàng và trang bị. Nhặt đủ 5, 7, 9, 11… xu từ sàn, dọn phòng và Boss để lên cấp. Game dừng và hiện tối đa 3 thẻ, chọn một bằng phím 1–3 hoặc chuột. Rương kho báu cho chọn thêm một lõi, không tính vào cấp. Kỹ năng `Q`, `E` và `C` mở qua lõi. Lõi, cấp và xu dư giữ qua tầng, rồi đặt lại khi bắt đầu lượt mới. Túi đồ chỉ còn chứa bình.
- Các mục về cửa hàng, mũ, giáp và rương vật phẩm bên dưới là luật cũ, chỉ còn dùng cho bản ghi và lượt lưu thiếu khóa `merchants`, `equipment`.
- (Luật cũ) Mỗi tầng có một phòng cửa hàng yên bình, đánh dấu xanh lam ngọc trên minimap sau khi khám phá. Đứng cạnh người bán và nhấn `F` để mua bốn loại hàng ở tầng 1 gồm bình máu (10 xu, tối đa 2), bình nổ hoặc bình chạy nhanh theo seed (11 hoặc 10 xu, tối đa 2), một trang bị (15–26 xu) và một phần thưởng chiến đấu (20–35 xu). Mỗi tầng sau tăng 3 xu cho mỗi món. Hàng được sinh theo seed của tầng và giữ nguyên giá, số lượng còn lại khi mở lại cửa hàng.
- (Luật cũ) Mở rương kho báu bằng `F` và chọn 1 trong 3 phần thưởng sinh theo seed. Khi bật lõi nâng cấp, bảy hiệu ứng chiến đấu tương ứng trong rương và cửa hàng tăng một cấp lõi, từ chối khi đủ cấp. Rương có thể cho vật phẩm, xu, hồi máu tức thời hoặc hiệu ứng chiến đấu giữ qua các tầng. Khi tắt hệ thống lõi, hiệu ứng cũ gồm bắn nhanh, tăng sát thương, xuyên thêm một quái, bắn thêm hai tia, nảy thêm một lần vào tường, gây độc (3 sát thương mỗi 30 tick, tối đa 3 lần, làm mới khi bắn trúng) hoặc hồi 10 HP khi dọn phòng chiến đấu.
- Khi bật `shop_rooms`, mỗi quái thường do người chơi giết có 75% cơ hội rơi xu, luật cũ có cửa hàng là 60% (1 xu cho Crawler/Spitter/Bone Archer, 1–2 xu cho Rusher/Poison Slime/Exploder/Crypt Guard), 8% rơi tim hồi 15 HP và 6% rơi bình máu, tối đa một món hồi máu mỗi con. Exploder tự nổ và lính do boss gọi không rơi đồ. Thùng gỗ vỡ có 15% cơ hội rơi bình máu, 6% rơi bình nổ và 6% rơi bình chạy nhanh, tối đa một bình mỗi thùng. Boss luôn rơi một bình máu. Bước lên ô có bình để nhặt vào túi. Nếu túi đầy, bình vẫn nằm trên sàn. Cùng seed và cùng thao tác sẽ cho cùng kết quả khi phát lại. Config thiếu `shop_rooms` hoặc đặt `false` giữ cơ chế cũ.
- Bình máu hồi 35 HP. Bình nổ (`explosive_flask`) bay theo hướng ngắm của tick, tối đa 6 ô, nổ khi chạm quái, Boss, vật cản hoặc hết tầm. Nổ gây 30 sát thương trong bán kính 1,5 ô, bị tường và vật cản chắn, phá được thùng và không làm người chơi mất máu. Bình chạy nhanh (`speed_flask`) tăng tốc độ di chuyển 40% trong 480 tick (8 giây), uống thêm sẽ đặt lại thời gian, hệ số nhân với làm chậm của độc. Hiệu ứng hết khi sang tầng hoặc khởi động lượt mới. Mỗi chồng chứa tối đa 3 bình.
- Trong lượt bật `shop_rooms`, nhặt hoặc mua bình sẽ tự gán vào ô hotbar trống đầu tiên nếu bình đó chưa được gán. Bấm ô để dùng ngay, hoặc chọn ô gán khi túi đang mở. Bình máu và bình chạy nhanh dùng trong túi sẽ có hiệu lực khi đóng túi. Bình nổ cần đóng túi trước khi ném.
- Giao diện trong trận ưu tiên hình thay cho chữ: bốn ô nhanh hiện hình bình, phím bấm và số lượng; túi đồ là các ô hình. Rê chuột hoặc chọn một món để xem tên và công dụng. Seed của lượt nằm trong menu tạm dừng.
- Có hiệu ứng âm thanh cho bắn, trúng, quái chết, cửa, nhặt đồ và kết quả, kèm phím tắt tiếng và chỉnh âm lượng.
- Minimap (phím `M`) hiện hình dáng và tỷ lệ thực của các phòng đã ghé cùng vị trí nhân vật.
- Một lượt có 3 tầng. Hạ Boss ở tầng 1 và 2 thì cầu thang hiện ở chỗ Boss đứng. Bước lên để xuống tầng sau, hồi một nửa máu và mang theo túi đồ, lõi, cấp và xu. Giới hạn số phòng tăng thêm một ở mỗi tầng sau. Hạ Boss tầng 3 để thắng lượt chơi. HUD hiện số tầng, ví dụ `2/3`.
- Mọi ngẫu nhiên (bố cục, loại phòng, quái, vật cản, phần thưởng, rương) đều lấy từ seed, nên cùng seed cho cùng các tầng và cùng phần thưởng. Tầng 1 dùng đúng seed của lượt, các tầng sau dùng seed phụ suy ra từ seed gốc (`SeedUtils.floor_seed`).
- Gameplay chạy theo tick cố định 60 Hz. Run record trong `user://runs/` lưu seed, cấu hình, phiên bản generator và luật chơi, cùng input di chuyển, tấn công và các thao tác chọn lõi, rương, mua đồ, túi đồ, trang bị, hotbar theo tick.
- Seed hiện trong menu tạm dừng và popup kết quả. Popup hiện kết quả thắng hoặc thua, cho xem lại lượt vừa chơi hoặc chơi lại cùng seed.

## 2. Yêu cầu

- **Godot 4.7.2 Stable** bản thường, không dùng bản .NET. [Tải Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/)
- Các ví dụ PowerShell chạy từ thư mục gốc của repo và dùng lệnh `godot` có trong `PATH`.

## 3. Cách chạy game

### Trong Godot Editor

1. Mở Godot Project Manager và chọn **Import**.
2. Chọn tệp [`procedural-dungeon/project.godot`](procedural-dungeon/project.godot) rồi mở dự án.
3. Nhấn `F5` để mở menu chính và chọn **Chơi mới**.

### Từ PowerShell

```powershell
godot --path procedural-dungeon
```

### Nhân vật

Chọn trong màn **Chơi mới**. Chơi lại và phát lại giữ đúng nhân vật đã chọn.

| Nhân vật | Máu | Sát thương | Nhịp đánh | Lối chơi |
|---|---|---|---|---|
| Cung thủ | 100 | 10 | 0,35 giây | Bắn xa, lướt 2 ô để né. |
| Chiến binh | 160 | 18 | 0,45 giây | Chém 3 ô trước mặt, nhát thứ ba liên tiếp mạnh gấp rưỡi. Lướt 3 ô xuyên qua quái. |

### Điều khiển

| Phím | Thao tác |
| --- | --- |
| `W`, `A`, `S`, `D` hoặc các phím mũi tên | Di chuyển. Giữ hai hướng vuông góc để đi chéo. |
| `Space` hoặc chuột trái | Tấn công (`attack`): cung thủ bắn tên, chiến binh chém. |
| Chuột phải | Lướt né, không nhận sát thương trong lúc lướt. Chiến binh lướt xuyên qua quái và gây sát thương. |
| `R` | Mở hoặc đóng túi đồ. |
| `H` | Mở hoặc đóng bảng trợ giúp kỹ năng và vật phẩm. |
| `Q`, `E` | Bắn quạt (hồi 3 giây), mũi tên nổ (hồi 6 giây) sau khi mở lõi tương ứng. |
| `C` | Kỹ năng riêng sau khi mở lõi: cung thủ có Mưa tên (hồi 7 giây), chiến binh có Địa chấn (150% sát thương trong 2 ô quanh người, hồi 6 giây). |
| `1`–`3` hoặc chuột | Chọn một lõi khi lên cấp. |
| `F` | Mở rương khi đứng cạnh. Ở luật cũ còn mở cửa hàng, nhấn lại `F` hoặc `Esc` để đóng bảng mua đồ. |
| `1`–`4` | Trong lúc chơi, dùng vật phẩm từ hotbar. Ở luật cũ còn dùng để mua món tương ứng khi mở cửa hàng. Khi mở túi, bình máu và bình chạy nhanh chờ đến lúc đóng túi, bình nổ bị từ chối. Phím hotbar bị khóa khi mở rương, cửa hàng, hiện kết quả hoặc đang phát lại. |
| Chuột trái trên ô hotbar | Dùng bình trong lúc chơi hoặc chọn ô gán trong túi. Bấm ô không bắn tên. |
| Giữ `Tab` | Xem toàn tầng trong chế độ room-grid. Thả phím để trở về góc nhìn gần. |
| `M` | Bật hoặc tắt minimap (chế độ room-grid). Minimap chỉ hiện các phòng đã ghé và vị trí nhân vật. |
| `N` | Tắt hoặc bật âm thanh. |
| `-` / `=` | Giảm / tăng âm lượng (bước 10%). |

Bấm nhả nhanh phím di chuyển vẫn được nhận ở tick kế tiếp. Có thể bấm sớm phím lướt và phím chém của Chiến binh tối đa 8 tick mô phỏng (khoảng 133 ms). Bộ đệm sống qua khựng hình, ưu tiên lướt khi hai thao tác cùng sẵn sàng và được xóa khi tạm dừng, mở giao diện, mất tiêu điểm, chuyển phòng/tầng, chết hoặc bắt đầu lượt mới. Bước đi thường nội suy theo nhịp tick thực tế, camera bám theo hình nhân vật.

### Seed và cấu hình mặc định

Khi mở trực tiếp scene, `main.gd` dùng seed `42` và `Main.DEFAULT_RUN_CONFIG`. Lượt chơi mới từ menu bổ sung `Main.NEW_RUN_OPTIONS` vào cấu hình này. API `start_run_with_seed()` nhận seed cụ thể hoặc tạo seed ngẫu nhiên và có tham số `enable_upgrade_cores` để bật hệ thống lõi.

| Tham số | Giá trị |
| --- | --- |
| `layout` | `room_grid` |
| `grid_cols`, `grid_rows` | `5`, `5` |
| `room_width`, `room_height` | `13`, `9` ô (giá trị bắt buộc khi bật `variable_room_shapes`; khung phòng Boss thật là 15 × 11) |
| `variable_room_shapes` | `true` (ngẫu nhiên hình dạng và kích thước phòng theo seed) |
| `shop_rooms` | `true` (kinh tế dùng xu, đồ rơi của quái, và phòng cửa hàng nếu `merchants` bật) |
| `upgrade_cores` | `true` ở lượt mới từ menu (thiếu khóa hoặc `false` giữ Q/E và phần thưởng cũ) |
| `merchants` | `false` ở lượt mới từ menu: phòng cửa hàng thành phòng chiến đấu (thiếu khóa là `true`) |
| `equipment` | `false` ở lượt mới từ menu: không rơi mũ giáp, rương cho lõi (thiếu khóa là `true`) |
| `min_rooms`, `max_rooms` | `7`, `9` ở tầng 1, `8`, `10` ở tầng 2, `9`, `11` ở tầng 3 |
| `min_boss_distance` | `3` bước trên đồ thị phòng |
| `corridor_length`, `corridor_width` | `2`, `3` ô |
| `floors` | `3` |

Khi hạ Boss tầng cuối hoặc khi nhân vật chết, popup hiện seed và lý do kết thúc lượt chơi.
**Xem phát lại** tạo một lượt từ seed và cấu hình đã lưu, rồi phát lại thao tác theo tick. Record phải có phiên bản luật chơi và phiên bản generator khớp với bản hiện tại. Khi thiếu `variable_room_shapes` hoặc giá trị là `false`, game dùng đúng kích thước, hình dạng và cách đặt vật thể cũ. Bản ghi cũ có `corridor_length: 4` vẫn tái tạo hành lang dài 4 ô. Khi thiếu `shop_rooms` hoặc giá trị là `false`, game giữ các loại phòng, mức rơi 1–3 xu/phòng, phần thưởng boss và thao tác gán hotbar cũ. Generator room-grid ở phiên bản 2, BSP ở phiên bản 1. Số phiên bản luật chơi hiện tại là `GAMEPLAY_VERSION` trong [`run_manager.gd`](procedural-dungeon/scripts/run_management/run_manager.gd). Từ phiên bản 12: cùng seed thì cùng số lượng và loại quái, đợt 1 của mỗi phòng xuất hiện ở cùng vị trí dù vào từ cửa nào, và mỗi con quái, mỗi thùng luôn rơi cùng một món dù bị hạ theo thứ tự nào. Quái đợt 2 và quái con của boss chỉ dời chỗ khi người chơi đứng quá gần hoặc ô đó đang bị chiếm. Bản ghi và lượt chơi dở của phiên bản luật chơi cũ không phát lại hoặc chơi tiếp được. `last_run.json` giữ lượt hoàn tất gần nhất sau khi mở lại game.
**Chơi lại** bắt đầu lượt mới với đúng seed vừa chơi. Muốn seed mới, về menu, chọn **Chơi mới** và để trống ô seed.

## 4. Cách chạy test

Chạy hai bước headless như trong [workflow CI](.github/workflows/ci.yml).
Lệnh đầu nhập tài nguyên và kiểm tra dự án. Lệnh sau chạy bộ test tự động.

```powershell
Push-Location procedural-dungeon
godot --headless --editor --path . --quit
godot --headless --path . -s res://tests/run_tests.gd
Pop-Location
```

`run_tests.gd` tự tìm các tệp `test_*.gd` và trả mã thoát `1` nếu có test thất bại.
GitHub Actions chạy hai bước trên cho mỗi push, pull request và khi kích hoạt workflow thủ công.

- [`test_dungeon_generator.gd`](procedural-dungeon/tests/test_dungeon_generator.gd) kiểm tra BSP với 200 seed cho cấu hình chuẩn, 100 seed cho cấu hình debug nhỏ và có test riêng về tính tất định.
- Property test chạy 1.000 seed trên cả ba tầng mặc định. Kiểm tra tính liên thông, hình phòng, hành lang, bố cục phòng, vật cản, bẫy, vị trí dành cho rương và khoảng cách sinh quái. Test replay có ghi và phát lại một trận chiến. [`test_room_grid_generator.gd`](procedural-dungeon/tests/test_room_grid_generator.gd)
- [`test_room_status.gd`](procedural-dungeon/tests/test_room_status.gd) kiểm tra cửa khóa theo từng lối đi (kể cả BSP), thông báo khi đẩy vào cửa, bộ đếm và chân dung quái qua hai đợt, bố cục HUD ở màn hình nhỏ và khi phát lại.
- [`test_shop.gd`](procedural-dungeon/tests/test_shop.gd) kiểm tra cửa hàng trên 1.000 seed, cân bằng đồ rơi trên 200 seed × 3 tầng với hai đợt quái thực tế, tỉ lệ rơi, hút xu, điều kiện mua, giữ hàng, phím tắt, font tiếng Việt, sang tầng, va chạm và phạm vi bình nổ, 480 tick tăng tốc, tự gán và click hotbar, replay chiến đấu, nhặt đồ, mua đồ và dùng cả ba loại bình từ bản ghi trên đĩa. Số liệu thu và giá trong [tài liệu sinh dungeon](docs/dungeon-generation.md#shop-economy-issue-132).

## 5. Benchmark

Benchmark có ba kích thước cho mỗi generator. Mỗi mẫu room-grid sinh ba tầng, trong đó preset nhỏ dùng `Main.DEFAULT_RUN_CONFIG`. Mỗi mẫu BSP sinh một tầng.

```powershell
godot --headless --audio-driver Dummy --path procedural-dungeon -s res://tests/benchmark_dungeon_generation.gd '--' '--generator=all' '--seeds=1000'
```

Kết quả room-grid trên Godot 4.7.2 headless, Windows, Intel Core i5-11400H. Cả ba preset đều sinh và kiểm tra đủ 1.000 lượt. Thời gian tính cho cả ba tầng của một lượt.

| Kích thước | Ô mỗi tầng | TB (ms) | P95 (ms) | Mức tăng bộ nhớ TB (KB) |
| --- | --- | ---: | ---: | ---: |
| Nhỏ (mặc định) | 77–85 × 65–73 | 8,281 | 10,092 | 204,230 |
| Vừa | 107–119 × 91–103 | 11,017 | 14,537 | 351,054 |
| Lớn | 152–170 × 130–148 | 26,973 | 43,809 | 732,803 |

CI chạy benchmark với 200 seed mỗi preset và đính kèm artifact `dungeon-generation-benchmark`. Xem bảng đầy đủ, định nghĩa chỉ số và tùy chọn dòng lệnh trong tài liệu benchmark. [`docs/benchmark.md`](docs/benchmark.md)

## 6. Tài liệu

| Tệp | Nội dung |
| --- | --- |
| [`docs/dungeon-generation.md`](docs/dungeon-generation.md) | Thuật toán sinh map BSP và room-grid, cấu hình, kiểm tra tính hợp lệ và cơ chế thử lại. |
| [`docs/architecture.md`](docs/architecture.md) | Kiến trúc, trách nhiệm và giao diện của các mô-đun. |
| [`docs/requirements.md`](docs/requirements.md) | Yêu cầu chức năng, yêu cầu phi chức năng và ràng buộc của đề tài. |
| [`docs/mvp-scope.md`](docs/mvp-scope.md) | Phạm vi MVP và mức ưu tiên của các hạng mục. |
| [`docs/acceptance-criteria.md`](docs/acceptance-criteria.md) | Tiêu chí nghiệm thu cho gameplay, tái tạo dungeon và kiểm thử. |
| [`docs/smoke-test.md`](docs/smoke-test.md) | Checklist chơi thử bằng tay trên bản dựng. |
| [`docs/traceability.md`](docs/traceability.md) | Bảng truy vết từ yêu cầu tới issue, PR và test. |
| [`docs/adr/`](docs/adr/README.md) | Các quyết định kiến trúc lớn, cách đã cân nhắc và hệ quả. |
| [`docs/workflow.md`](docs/workflow.md) | Phân công, quy trình làm việc với branch, pull request và CI. |
| [`docs/reading-guide.md`](docs/reading-guide.md) | Hướng dẫn đọc tài liệu theo vai trò trong nhóm. |
| [`docs/enemy_actor_contract.md`](docs/enemy_actor_contract.md) | Giao diện khởi tạo, nhận sát thương, phát tín hiệu và dọn đối tượng quái. |
| [`docs/equipment_contract_decisions.md`](docs/equipment_contract_decisions.md) | Quy ước về ô trang bị, chuyển vật phẩm và hiệu ứng lên chỉ số. |
| [`docs/benchmark.md`](docs/benchmark.md) | Cách đo và kết quả benchmark thời gian/bộ nhớ ở 3 kích thước. |
| [`docs/floor-roster.md`](docs/floor-roster.md) | Quái, boss và giao diện của từng tầng, cách thêm mới. |
| [`docs/upgrade-cores-design.md`](docs/upgrade-cores-design.md) | Thiết kế lõi nâng cấp, cấp độ và kỹ năng riêng của hai nhân vật. |
| [`docs/team-assignment.md`](docs/team-assignment.md) | Bảng phân công và người chịu trách nhiệm từng đầu ra của đề. |

## 7. Cấu trúc thư mục

```text
.
├── .github/workflows/     # Cấu hình GitHub Actions
├── docs/                  # Tài liệu dự án
└── procedural-dungeon/    # Dự án Godot
    ├── project.godot      # Cấu hình và scene khởi động
    ├── main.gd            # Khởi tạo và điều phối lượt chơi
    ├── scenes/            # Map, nhân vật, quái và giao diện
    ├── scripts/           # Generation, rooms, combat, inventory, loot, audio và run management
    └── tests/             # Test runner và các bộ test
```

## 8. Báo lỗi

Mỗi báo cáo lỗi trên GitHub Issues cần có đủ các mục sau.

1. **Seed** hiển thị trong menu tạm dừng (`Esc`) hoặc popup kết quả.
2. **Commit hoặc phiên bản game** gặp lỗi. Dùng `git rev-parse --short HEAD` nếu chạy từ mã nguồn.
3. **Cấu hình sinh dungeon**, gồm `layout` và thông số áp dụng. Có thể lấy trường `config` từ `user://runs/last_run.json` nếu đó là lượt gặp lỗi.
4. **Các bước tái hiện**, gồm các thao tác dẫn tới lỗi.
5. **Kết quả mong đợi** và **kết quả thực tế**.

Khi tạo issue mới, chọn mẫu **Bug Report / Báo lỗi** ([`.github/ISSUE_TEMPLATE/bug_report.md`](.github/ISSUE_TEMPLATE/bug_report.md)); mẫu đã có sẵn các mục trên. Ví dụ đầy đủ: [issue #77](https://github.com/Des19305/SE2026.02.2/issues/77).

## 9. Bảng phân công

Bản trong thư mục tài liệu: [`docs/team-assignment.md`](docs/team-assignment.md). Phân công theo [quy trình nhóm](docs/workflow.md) và [đầu việc giai đoạn cuối trong issue #58](https://github.com/Des19305/SE2026.02.2/issues/58).

| Thành viên | Mảng phụ trách | Đầu việc giai đoạn cuối |
| --- | --- | --- |
| Hiển Long (@Des19305) | Trưởng nhóm, điều phối kiến trúc, tích hợp, CI và review. Phụ trách Inventory Manager, Equipment Manager và giao diện túi đồ/trang bị. | Hành vi cốt lõi của quái, màn kết quả thắng/thua (#36), tick cố định và replay theo input. |
| Văn Duy (@duy-tranvan) | Player, chỉ số, di chuyển, va chạm, Combat và Boss. | Giai đoạn 2 và thanh máu Boss, rương Treasure Room (đã xong), mẫu báo lỗi (đã xong), sửa ngắm bắn (#77). |
| Chí Kiên (@presence17) | Kiểm thử và phát hành theo phân công giai đoạn cuối. | Hiệu ứng và đạn địch, cân bằng quái, smoke test E2E (#37), bản build Windows/Web và GitHub Release. |
| Thanh Hùng (@n4tuh) | Dungeon generator, Room/Map, kiểm tra khả năng tái tạo theo seed và Run Management Backend. | Room-grid 3 tầng với hành lang có tường, API seed, replay từ record lưu đĩa, property test 1.000 seed và benchmark 3 kích thước. Sprite DungeonTileset II, fog-of-war, minimap, camera, âm thanh, vật cản, phần thưởng phòng, mũ/giáp và rương chọn 1 trong 3. |

## 10. Giấy phép tài nguyên

- **DungeonTileset II v1.7** của **0x72 (Robert)** dùng giấy phép **CC0 1.0 Universal**. [Trang tài nguyên](https://0x72.itch.io/dungeontileset-ii)
- Map tiles, room props, Ranger, projectile, enemy và boss sử dụng bộ sprite này.
- Sprite sheet nằm tại `procedural-dungeon/assets/dungeontileset_ii/` (kèm `LICENSE.txt`).
- Khi thiếu tài nguyên đồ họa, game dùng hình khối đơn giản để hiển thị. Test và CI hỗ trợ cả trường hợp có và không có sprite.
- **Phông chữ giao diện (VT323)**: phông chữ pixel **VT323** (`Copyright 2011, The VT323 Project Authors (peter.hull@oikoi.com)`) tải từ [Google Fonts](https://fonts.google.com/specimen/VT323), phát hành theo giấy phép **SIL Open Font License 1.1**. Tệp phông và toàn văn giấy phép nằm tại `procedural-dungeon/assets/fonts/VT323-Regular.ttf` và `procedural-dungeon/assets/fonts/OFL.txt`.
- **Âm thanh**: mọi hiệu ứng âm thanh hiện được tổng hợp bằng code trong `procedural-dungeon/scripts/audio/sfx_library.gd` (sóng vuông, tam giác, răng cưa, sin và nhiễu), không dùng file của bên thứ ba nên không cần ghi nguồn. Có 3 biến thể bước chân tổng hợp luân phiên; dash và xuống cầu thang cũng có hiệu ứng riêng. Các hiệu ứng âm thanh chỉ là đầu ra, không dùng seed/RNG gameplay. Đặt file `procedural-dungeon/assets/audio/<tên>.ogg` hoặc `.wav` (tên trong `SfxLibrary.NAMES`, ví dụ `shoot`, `hit`, `coin`, `footstep_1`, `dash`, `stairs`) để thay tiếng tổng hợp; khi đó ghi nguồn và giấy phép của file vào mục này.
- **Nhạc nền**: có 2 vòng lặp, `explore` (nhịp chậm, cung La thứ) phát ở các phòng thường và `boss` (nhịp nhanh, có trống) phát khi vào phòng boss chưa hạ; đổi bài thì chuyển mượt (crossfade 1,5 giây), hạ boss thì về nhạc thường, kết thúc lượt thì nhạc tắt dần. Cả hai bài cũng tổng hợp bằng code trong `procedural-dungeon/scripts/audio/music_library.gd` nên không cần ghi nguồn. Phím N (tắt tiếng) và `-`/`=` (âm lượng) áp dụng cho cả nhạc. Muốn dùng nhạc thật thì đặt `procedural-dungeon/assets/audio/music_explore.ogg` hoặc `music_boss.ogg` (game tự cho lặp lại) và ghi nguồn, giấy phép vào mục này. Nhạc chỉ là đầu ra, không đụng tới trạng thái chơi nên không ảnh hưởng replay.

## Builds and releases

CI (`.github/workflows/ci.yml`) exports **Windows** and **Web** builds using the presets in `procedural-dungeon/export_presets.cfg`; each push uploads them as workflow artifacts.
Pushing a tag that starts with `v` publishes both zips to a GitHub Release:

```
git tag v0.1.0
git push origin v0.1.0
```
