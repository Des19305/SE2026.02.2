# Game Design Decisions — Procedural Dungeon

> **Project:** GAME-2D-02 — Procedural Dungeon  
> **Issue:** #38 — Game design: roguelike 2D chơi theo phòng  
> **Purpose:** Lưu lại các quyết định thiết kế ban đầu để làm cơ sở thảo luận và thống nhất với toàn nhóm.

---

# Step 1 — Gameplay Direction

## 1.1. Gameplay Overview

- Game thuộc thể loại **2D top-down room-based roguelike**.
- Gameplay xoay quanh vòng lặp:
  1. Bắt đầu tại Start Room.
  2. Khám phá dungeon.
  3. Đi vào Combat Room.
  4. Khóa cửa và tiêu diệt toàn bộ quái.
  5. Mở khóa cửa sau khi hoàn thành encounter.
  6. Thu thập vật phẩm và nâng cấp sức mạnh.
  7. Đối đầu Boss ở cuối dungeon.
- Thời lượng mục tiêu: **5–10 phút cho một lượt chơi (one-floor run)**.

## 1.2. Dungeon Generation

- Giữ nguyên thuật toán **BSP Dungeon Generator** hiện tại.
- Không viết lại generator chỉ để hỗ trợ room-based gameplay.
- Room gameplay logic được triển khai ở tầng runtime phía trên generator.
- Không thay đổi dữ liệu layout đã được generator tạo ra.
- Không sửa trực tiếp `dungeon["tiles"]` khi khóa hoặc mở cửa phòng.
- Bảo toàn tính deterministic của generator và `GENERATOR_VERSION`.

## 1.3. Player Movement & Attack

- Giữ nguyên cơ chế di chuyển theo grid hiện tại.
- Chuyển hướng tấn công chính sang **projectile attack 8 hướng**:
  - Up, Down, Left, Right.
  - Up-left, Up-right, Down-left, Down-right.
- Hướng tấn công được xử lý độc lập với hướng di chuyển.
- Chi tiết kỹ thuật về projectile, cooldown, collision và input sẽ được xác định ở bước Combat & Enemies.

## 1.4. Enemy Roster

MVP dự kiến có 4 loại quái:

| Enemy | Vai trò / Đặc điểm |
|---|---|
| Crawler | Truy đuổi Player và tấn công cận chiến |
| Spitter | Tấn công từ xa bằng projectile |
| Poison Slime | Gây damage over time (DoT) và làm chậm Player |
| Exploder | Tiếp cận Player, có thời gian telegraph trước khi phát nổ |

- Poison Slime thay thế Rusher trong danh sách enemy ban đầu.
- Exploder được bổ sung vào enemy roster.
- Chi tiết AI, chỉ số, phạm vi tấn công và hiệu ứng sẽ được xác định ở bước Combat & Enemies.

## 1.5. Boss Direction

- Boss chính: **Brood Mother**.
- MVP ưu tiên triển khai Phase 1 trước.
- Phase 2 được xem là phần mở rộng sau khi Phase 1 hoạt động ổn định.
- Chi tiết kỹ năng, telegraph, spawn enemy và điều kiện chuyển phase sẽ được xác định ở bước Boss Design.

## 1.6. Initial Combat Stat Baseline

Các chỉ số dưới đây là baseline để playtest, chưa phải giá trị cuối cùng:

| Stat | Giá trị ban đầu |
|---|---:|
| Player HP | 100 |
| Enemy HP | 15 |
| Player Base Damage | 8 |

- Các chỉ số có thể được điều chỉnh sau khi playtest.
- Mục tiêu ban đầu: một enemy thông thường cần khoảng 2 đòn đánh để bị tiêu diệt.

## 1.7. Replay Direction

- Chọn hướng **tick-based input replay** thay vì chỉ lưu seed.
- Seed vẫn được sử dụng để khởi tạo dungeon và layout.
- Replay cần ghi lại input theo simulation tick.
- Hướng này đòi hỏi simulation tick cố định và thứ tự cập nhật deterministic.
- Đây là quyết định thiết kế đang có khác biệt với đề xuất seed-only replay trong `architecture.md` §6.2 / FR-12 và nhận xét của Duy.
- Cần đưa ra thảo luận và thống nhất ở cấp nhóm trước khi triển khai.

---

# Step 2 — Room & Dungeon Design

## 2.1. Room Categories

Dungeon sử dụng 5 loại phòng:

| Room Type | Gameplay Purpose |
|---|---|
| Start Room | Phòng khởi đầu an toàn |
| Combat Room | Phòng chiến đấu thông thường |
| Treasure Room | Phòng chiến đấu có phần thưởng item |
| Workshop Room | Phòng ghép vũ khí |
| Boss Room | Phòng chiến đấu với Boss cuối dungeon |

### Start Room

- Là nơi Player bắt đầu lượt chơi.
- Không có enemy.
- Là khu vực an toàn để bắt đầu khám phá dungeon.

### Combat Room

- Chứa enemy thông thường.
- Khi Player đi vào một Combat Room chưa được clear, tất cả cửa của phòng sẽ bị khóa.
- Player phải tiêu diệt toàn bộ enemy thuộc encounter để mở lại cửa.

### Treasure Room

- Có enemy, không phải phòng thưởng an toàn.
- Số lượng Treasure Room có thể nhiều hơn một trong cùng dungeon.
- Player phải đánh bại toàn bộ enemy trong phòng mới được nhận item.
- Treasure Room tạo thêm thử thách và phần thưởng cho việc khám phá.

### Workshop Room

- Thay thế Shop Room trong MVP.
- Không phải nơi mua vật phẩm bằng coin.
- Là nơi Player kết hợp vũ khí để tạo ra vũ khí mới với đặc tính và cách chiến đấu khác biệt.
- Workshop có thể xuất hiện hoặc không tùy theo seed.
- Player không bắt buộc phải ghé Workshop để hoàn thành lượt chơi.
- Player chỉ cần sở hữu đủ vũ khí nguyên liệu trong Inventory là có thể ghép.
- Không yêu cầu các vũ khí nguyên liệu phải đang được trang bị (Equipped).
- Hai recipe fixed của MVP là **Long Sword** và **Gunblade**. Danh sách ingredients, output và quy tắc crafting chi tiết được quy định tại `# Step 5 — Items, Loot & Player Stats`, mục 5.8.

### Boss Room

- Là phòng chứa Boss cuối dungeon.
- Boss Room có cơ chế khóa cửa riêng.
- Khi Boss Fight bắt đầu, tất cả cửa của phòng bị khóa.
- Cửa chỉ mở lại sau khi Boss bị tiêu diệt.

## 2.2. Room Count & Placement

- Start Room và Boss Room lấy từ `start_cell` và `boss_cell` của dungeon generator.
- Treasure Room có thể có nhiều phòng.
- Workshop có thể xuất hiện hoặc không tùy theo seed.
- Treasure Room và Workshop được chọn từ các phòng còn lại, không trùng Start Room hoặc Boss Room.
- Ưu tiên đặt Treasure Room cách xa Start Room; nếu phù hợp, tránh đặt trực tiếp trên đường đi ngắn nhất tới Boss.
- Sử dụng RNG riêng cho việc phân loại và phân bổ room type.
- Không làm thay đổi kết quả layout BSP hiện tại.

## 2.3. Door Locking Rules

### Combat Room

- Khi Player đi vào Combat Room chưa được clear, khóa **tất cả cửa ra vào của phòng**.
- Không chỉ khóa cửa mà Player vừa đi qua.
- Các cửa được xử lý bằng runtime state.
- Không sửa trực tiếp `dungeon["tiles"]` hoặc dữ liệu generator.

### Room Clear Condition

- Combat Room được xem là cleared khi toàn bộ enemy thuộc encounter của phòng bị tiêu diệt.
- Không yêu cầu Player phải nhặt toàn bộ loot mới được mở cửa.
- Khi phòng cleared:
  - Cập nhật trạng thái phòng.
  - Mở lại tất cả cửa.
- Chỉ đếm enemy thuộc encounter tương ứng, không đếm toàn bộ enemy trong dungeon.

### Boss Room

- Khi Boss Fight bắt đầu, khóa tất cả cửa của Boss Room.
- Khi Boss bị tiêu diệt:
  - Mở lại tất cả cửa.
  - Kích hoạt điều kiện chiến thắng và kết thúc lượt chơi.

## 2.4. Deterministic Room Assignment

- Việc phân loại và phân bổ room type phải deterministic theo seed.
- Sử dụng RNG stream riêng cho room assignment (`rng_rooms`).
- Không sử dụng global `randf()`, `randi()` hoặc `randomize()` cho logic cần deterministic.
- Không để việc thêm room assignment làm thay đổi layout BSP đã có.
- Cần kiểm thử cùng seed cho kết quả phân loại phòng giống nhau.

---

# Step 3 — Combat & Enemy Design

**Trạng thái:** Working Agreement — Chưa được toàn đội phê duyệt  
**Phạm vi:** Quy tắc chiến đấu của Player, hành vi Enemy, projectile, spawn và difficulty scaling.

---

## 3.1. Player Combat — Quy tắc tấn công

### 3.1.1. Cơ chế tấn công

- Giữ lại cơ chế tấn công melee.
- Player sử dụng projectile attack khi trang bị vũ khí tầm xa.
- Player có chỉ số `Attack Speed (AS)`, quyết định số lần tấn công trong một giây.
- Player có thể nhấn giữ chuột trái để tự động tấn công theo Attack Speed.
- Hướng tấn công được xác định từ vị trí Player đến vị trí chuột hiện tại.
- Melee cũng sử dụng hướng chuột giống projectile.
- Khi Player không trang bị vũ khí, đòn đánh mặc định có vùng tấn công `1x1`, nằm ngay ô phía trước theo hướng Player đang quay mặt.

**Attack Speed:**

- `1.00 AS` tương đương 1 lần tấn công mỗi giây.
- `1.50 AS` tương đương 1.5 lần tấn công mỗi giây, tức 3 lần trong 2 giây.
- Attack Speed cơ bản của Player: `1.00 AS`.
- Mỗi vũ khí có thể cung cấp Equipment Modifier cho AS.
- Khi tháo vũ khí, Equipment Modifier tương ứng được gỡ khỏi Final Stats.
- Cách tính AS dùng flat và percentage Modifier theo công thức Modifier chung tại `# Step 5 — Items, Loot & Player Stats`, mục 5.2.3.

### 3.1.2. Melee Weapon Range

Phạm vi melee có thể lớn hơn `1x1`, tùy thuộc vào loại vũ khí.

| Vũ khí | Vùng tấn công |
|---|---|
| Không trang bị vũ khí | `1x1`, ngay phía trước Player |
| Sword | 3 ô liền kề theo chiều ngang, tạo thành vùng `3x1` ngay phía trước Player |
| Axe | Vùng tấn công giống Sword, cộng thêm 2 ô ở hai bên Player; chỉ loại trừ 3 ô phía sau Player |

Các loại vũ khí melee khác có thể có phạm vi tấn công riêng.

### 3.1.3. Projectile

- Kích thước projectile: `1x1`.
- Không giới hạn khoảng cách bay.
- Tốc độ projectile được cấu hình riêng theo từng loại projectile, bao gồm cả projectile của Enemy.
- Projectile của Enemy ban đầu được định hướng có tốc độ chậm hơn projectile của Player.

Ba loại projectile được sử dụng:

| Loại | Tốc độ | Hành vi |
|---|---|---|
| Normal | Tốc độ cơ bản | Biến mất khi trúng mục tiêu hoặc chạm tường |
| Ricochet | Tốc độ cơ bản | Nảy sau hai lần chạm tường đầu tiên; biến mất khi trúng Enemy hoặc chạm tường lần thứ ba |
| Piercing | Nhanh hơn Normal và Ricochet 50% | Xuyên qua và gây sát thương lên mọi Enemy trên đường bay; chỉ biến mất khi chạm tường |

### 3.1.4. Projectile Collision và Damage

- Projectile có nguồn từ Player gây sát thương lên Enemy.
- Projectile có nguồn từ Enemy gây sát thương lên Player.
- Projectile Normal và Piercing biến mất ngay khi chạm tường.
- Projectile Ricochet được phép nảy hai lần; biến mất khi chạm tường lần thứ ba.
- Projectile Normal không thể xuyên qua nhiều Enemy; biến mất sau khi trúng mục tiêu đầu tiên.
- Projectile Piercing có thể xuyên qua và gây sát thương lên tất cả Enemy trên đường bay.
- Hiện tại chưa có Enemy nào sử dụng Ricochet.
- Nếu sau này Enemy sử dụng Ricochet, projectile đó vẫn gây sát thương lên Player.
- Cửa đang bị khóa trong quá trình giao tranh được tính như tường đối với projectile.

### 3.1.5. Ricochet — Quy tắc phản xạ

Sử dụng quy tắc phản xạ vật lý theo pháp tuyến của bề mặt tường:

- Chạm tường ngang: đảo chiều thành phần vận tốc theo trục Y.
- Chạm tường dọc: đảo chiều thành phần vận tốc theo trục X.
- Chạm góc tường: đảo cả hai thành phần vận tốc.
- Giữ nguyên tốc độ tổng thể sau mỗi lần nảy.
- Mỗi lần va chạm với một bề mặt tường chỉ được tính là một lần nảy.
- Tránh tính nhiều lần nảy do projectile vẫn nằm trong vùng va chạm của cùng một bề mặt.

Ví dụ:

- Đạn bay Đông Bắc, chạm tường phía Bắc → chuyển sang Đông Nam.
- Đạn bay Đông Bắc, chạm tường phía Đông → chuyển sang Tây Bắc.
- Đạn bay Đông Bắc, chạm góc Đông Bắc → chuyển sang Tây Nam.

---

## 3.2. Crawler — Melee Enemy

- Crawler là Enemy cận chiến.
- Crawler di chuyển để tiếp cận Player.
- Nếu có tường hoặc chướng ngại vật chặn đường đến Player, Crawler tìm đường đi vòng qua chướng ngại vật.
- Crawler tấn công bằng melee.
- Vùng tấn công có kích thước `1x1`, nằm ngay ô phía trước theo hướng Crawler đang quay mặt.
- Crawler dừng di chuyển trong lúc tấn công.
- Attack Speed của Crawler được quản lý độc lập với Player.
- Attack Speed ban đầu của Crawler: `1.00 AS`.

---

## 3.3. Spitter — Ranged Enemy

- Spitter là Enemy tấn công tầm xa.
- Spitter di chuyển để giữ Player trong tầm bắn.
- Tầm bắn là vùng hình vuông `5x5`.
- Nếu Player nằm ngoài tầm bắn, Spitter tiếp tục di chuyển để tiếp cận.
- Spitter chỉ bắn khi Player nằm trong tầm bắn.
- Spitter đứng yên trong lúc thực hiện thao tác bắn.
- Spitter chỉ bắn theo 8 hướng.
- Hướng bắn được chọn là hướng gần nhất trong 8 hướng về phía Player.
- Không cần báo hiệu trước khi bắn.
- Spitter có Attack Speed riêng, độc lập với Player.
- Attack Speed ban đầu của Spitter: `0.50 AS`.

---

## 3.4. Poison Slime — DoT & Slow

### 3.4.1. Bãi độc

- Poison Slime tạo bãi độc có kích thước `3x3`.
- Bãi độc tồn tại trong `5 giây`.
- Player đứng trên bãi độc nhận `5 damage/giây`.
- Khi Player bước vào bãi độc, hiệu ứng độc được áp dụng và timer bắt đầu ngay lập tức.
- Sát thương đầu tiên chỉ xảy ra sau khi Player đứng trên bãi độc đủ 1 giây.
- Sau đó, cứ mỗi giây tiếp theo, Player nhận thêm `5 damage` nếu vẫn đứng trên bãi độc.

Ví dụ: Player đứng liên tục trên bãi độc trong 3 giây sẽ nhận tổng cộng 15 damage, tại các mốc giây thứ 1, 2 và 3.

### 3.4.2. Hiệu ứng Slow

- Player bị giảm `30%` tốc độ di chuyển khi đứng trên bãi độc.
- Hiệu ứng độc và Slow chỉ được áp dụng khi Player còn đứng trên bãi độc.
- Khi Player rời khỏi bãi độc, hiệu ứng độc và Slow được xóa ngay lập tức.
- Nếu Player quay lại bãi độc, timer bắt đầu lại từ đầu.

### 3.4.3. Stacking

- Hiệu ứng của cùng một bãi độc không được cộng dồn.
- Nếu Player đứng trên hai bãi độc chồng lên nhau, sát thương được tính độc lập từ cả hai bãi độc.
- Slow không cộng dồn. Dù đứng trên nhiều bãi độc, Player vẫn chỉ bị giảm tốc độ `30%`.

---

## 3.5. Exploder — Explosive Enemy

### 3.5.1. Hành vi

1. Exploder di chuyển để tiếp cận Player.
2. Khi di chuyển đến một ô ngay cạnh Player, không cần đứng đè lên vị trí Player:
   - Exploder dừng di chuyển.
   - Exploder nhấp nháy trong `1.5 giây`.
3. Sau khi kết thúc thời gian nhấp nháy, Exploder phát nổ.
4. Sau khi phát nổ, Exploder biến mất.

### 3.5.2. Explosion

- Vùng nổ có kích thước `3x3`.
- Vị trí Exploder là tâm của vùng nổ.
- Vụ nổ có thể gây sát thương xuyên tường.
- Damage được tính theo công thức:

`Damage = 5 + 25% × Player HP đã mất`

- Damage cuối cùng được làm tròn xuống bằng `floor`.
- Player có thể di chuyển ra khỏi vùng nổ trong thời gian cảnh báo `1.5 giây` để né vụ nổ.

---

## 3.6. Enemy Spawn & Difficulty Scaling

### 3.6.1. Số lượng Enemy theo kích thước phòng

Số lượng Enemy được quyết định theo diện tích phòng (`width × height`), không dựa trên số ô walkable.

| Diện tích phòng | Combat Room | Treasure Room |
|---|---:|---:|
| Dưới 36 ô | 1 | 2 |
| 36–49 ô | 2 | 3 |
| 50–75 ô | 3 | 4 |
| Trên 75 ô | 4 | 5 |

Quy tắc:

- Combat Room có từ 1–4 Enemy.
- Treasure Room có từ 2–5 Enemy.
- Treasure Room đông hơn Combat Room nhưng Enemy không có chỉ số mạnh hơn chỉ vì thuộc Treasure Room.
- Khoảng cách từ Start Room không ảnh hưởng đến số lượng Enemy.
- Chỉ kích thước phòng ảnh hưởng đến số lượng Enemy được spawn.

### 3.6.2. Tỷ lệ xuất hiện Enemy

Mỗi lượt chọn Enemy sử dụng tỷ lệ sau:

| Enemy | Tỷ lệ |
|---|---:|
| Crawler | 30% |
| Spitter | 30% |
| Poison Slime | 20% |
| Exploder | 20% |
| **Tổng** | **100%** |

- Loại Enemy trong phòng được chọn ngẫu nhiên theo tỷ lệ trên.
- Không bắt buộc mỗi phòng phải có đủ bốn loại Enemy.
- Cho phép một phòng chỉ có một loại Enemy, ví dụ toàn Crawler hoặc toàn Exploder.

### 3.6.3. Vị trí Spawn

- Vị trí spawn Enemy được chọn ngẫu nhiên.
- Không spawn Enemy tại vị trí Player.
- Không để nhiều Enemy spawn cùng một ô.
- Cố gắng giữ khoảng cách giữa các Enemy nếu diện tích phòng cho phép.

### 3.6.4. Difficulty Scaling cạnh Boss Room

Chỉ những phòng nằm ngay cạnh Boss Room mới được tăng chỉ số Enemy.

| Chỉ số | Phòng thường | Phòng cạnh Boss |
|---|---:|---:|
| Enemy HP | 100% | 125% |
| Enemy Damage | 100% | 125% |
| Số lượng Enemy | Theo kích thước phòng | Không thay đổi |

Công thức:

- `Scaled HP = Base HP × 1.25`
- `Scaled Damage = Base Damage × 1.25`

Việc tăng độ khó không làm tăng số lượng Enemy.

### 3.6.5. Enemy Projectile Appearance

- Tạm thời sử dụng màu đỏ cho projectile của tất cả Enemy để Player dễ nhận biết.

### 3.6.6. Deterministic Spawn

- Việc chọn loại Enemy và vị trí spawn cần sử dụng RNG riêng.
- RNG phải được khởi tạo dựa trên seed.
- Có thể sử dụng các RNG stream riêng cho việc chọn loại Enemy và vị trí spawn.
- Việc chọn Enemy và vị trí spawn phải tái lập được với cùng seed và config.
- Việc chọn Enemy và vị trí spawn không được làm thay đổi BSP layout hoặc kết quả phân loại phòng đã được xác định trước đó.
- Không sử dụng global `randf()`, `randi()` hoặc `randomize()` cho logic cần deterministic.

---

## 3.7. Room Combat State vs Player Combat State

Hai trạng thái này được quản lý độc lập.

### Room Combat State

- Quản lý trạng thái giao tranh của từng phòng.
- Khi Player vào một Combat Room chưa được clear, tất cả cửa ra vào của phòng bị khóa.
- Phòng chỉ được clear khi toàn bộ Enemy thuộc encounter của phòng bị tiêu diệt.
- Sau khi phòng được clear, các cửa được mở khóa.
- Không bắt buộc Player phải nhặt loot mới được mở khóa cửa.
- Treasure Room sử dụng quy tắc giao tranh tương tự: phải tiêu diệt toàn bộ Enemy mới nhận được phần thưởng.
- Trạng thái khóa cửa chỉ là trạng thái runtime, không được làm thay đổi `dungeon["tiles"]` hoặc dữ liệu generator.

### Player Combat State

- Quản lý việc Player hiện có đang trong trạng thái giao tranh hay không.
- Không đồng nhất Player Combat State với trạng thái khóa cửa của phòng.
- Player có thể tạm thời né giao tranh sau khi tiêu diệt một số Enemy để hồi máu hoặc thay đổi trang bị phù hợp, dù phòng chưa được clear.

### Nguyên tắc

- Phòng còn Enemy không đồng nghĩa Player luôn phải ở trong trạng thái combat.
- Room Combat State và Player Combat State không được dùng thay thế cho nhau.
- Việc quản lý trang bị trong combat phải dựa trên Player Combat State, không dựa trực tiếp vào trạng thái khóa cửa của phòng.

---

# Step 4 — Boss Design

**Boss:** Brood Mother  
**Phạm vi:** Phase 1  
**Trạng thái:** Working Agreement — Chưa được toàn đội phê duyệt

---

## 4.1. Boss Skills — Bộ kỹ năng

### 4.1.1. Skill 1 — Fan Ricochet Projectile

**Quyết định:** Giữ nguyên kỹ năng được đề xuất trong Issue #38, với các chi tiết sau:

- Boss bắn 3 projectile theo hình quạt về phía Player.
- Cả 3 projectile có cùng tốc độ và sát thương.
- Ba hướng bắn gồm:
  - Một hướng thẳng về phía Player.
  - Hai hướng chéo, mỗi hướng lệch 45° so với hướng thẳng.
- Hướng bắn được xác định dựa trên vị trí hiện tại của Player.
- Cả 3 projectile đều thuộc loại Ricochet.
- Projectile được phép nảy sau hai lần chạm tường đầu tiên.
- Projectile biến mất khi chạm tường lần thứ ba.
- Khi projectile chạm Player và gây sát thương, projectile biến mất ngay lập tức.
- Mỗi projectile gây `15 damage`.

### 4.1.2. Skill 2 — Jump Attack

**Quyết định:** Giữ nguyên kỹ năng được đề xuất trong Issue #38 và bổ sung các quy tắc:

1. Khi bắt đầu Jump Attack, Boss lấy vị trí hiện tại của Player làm vị trí đáp xuống mục tiêu.
2. Vị trí mục tiêu được giữ nguyên trong suốt thời gian Boss nhảy, không cập nhật theo hướng di chuyển tiếp theo của Player.
3. Vùng đáp xuống có kích thước `3x3`, lấy vị trí Boss đáp xuống làm tâm.
4. Vùng đáp xuống phải được báo hiệu trước `1.5 giây`.
5. Trong thời gian nhảy:
   - Boss biến mất khỏi màn hình.
   - Player không thể gây sát thương lên Boss.
6. Player có thể di chuyển ra khỏi vùng nguy hiểm để né đòn.
7. Khi Boss tiếp đất, tạo một vụ nổ có vùng ảnh hưởng `3x3`.
8. Vụ nổ gây sát thương lên Player theo công thức:

`Jump Damage = floor(5 + 25% × Player Current HP)`

Trong đó, Current HP được tính tại thời điểm vụ nổ xảy ra. Kết quả sát thương được làm tròn xuống số nguyên gần nhất.

**Quy tắc vị trí đáp xuống:**

- Vị trí mục tiêu được lấy từ vị trí hiện tại của Player tại thời điểm Boss bắt đầu Jump Attack.
- Boss không được chọn vị trí đáp xuống là tường.
- Tường chặn đường di chuyển của Boss.
- Vị trí đáp xuống phải là vị trí hợp lệ, không phải ô tường.
- Nếu không tìm được vị trí đáp xuống hợp lệ:
  - Boss đáp xuống vị trí trung tâm phòng.
  - Sau khi đáp xuống, Boss bắt đầu lại Attack Sequence từ đầu.
  - Attack Sequence tiếp theo vẫn gồm 2 lần Skill 1 và 1 lần Skill 2.

---

## 4.2. Attack Sequence — Thứ tự và tần suất kỹ năng

Boss sử dụng chu kỳ tấn công cố định:

`Fan Projectile → Fan Projectile → Jump Attack → Repeat`

Chi tiết:

- Skill 1 được sử dụng hai lần liên tiếp.
- Sau đó Boss sử dụng Skill 2 một lần.
- Sau khi hoàn thành Skill 2, Boss quay lại Skill 1.
- Chu kỳ tiếp tục lặp lại trong suốt trận đấu.
- Boss không thay đổi kỹ năng dựa trên khoảng cách giữa Boss và Player.

**Attack Delay:**

- Sau mỗi lần sử dụng Fan Projectile, Boss nghỉ `1.5 giây` trước khi bắt đầu đợt tấn công tiếp theo.
- Sau khi thực hiện Jump Attack và tiếp đất, Boss nghỉ `2 giây` trước khi bắt đầu tấn công tiếp.

Chu kỳ cụ thể:

`Fan Projectile → nghỉ 1.5s → Fan Projectile → nghỉ 1.5s → Jump Attack → tiếp đất → nghỉ 2s → lặp lại`

Nếu Jump Attack không tìm được vị trí đáp xuống hợp lệ, áp dụng quy tắc xử lý tại mục 4.1.2 và bắt đầu lại Attack Sequence.

---

## 4.3. Boss Stats — Chỉ số

| Chỉ số | Giá trị |
|---|---:|
| Boss Max HP | 180 HP |
| Fan Projectile Damage | 15 damage / projectile |
| Jump Attack Damage | `floor(5 + 25% × Player Current HP)` |
| Jump Warning Time | 1.5 giây |
| Delay sau mỗi lần Fan Projectile | 1.5 giây |
| Delay sau khi Jump Attack tiếp đất | 2 giây |

**Baseline tham chiếu:**

| Chỉ số | Giá trị |
|---|---:|
| Player HP | 100 |
| Player Base Damage | 8 |
| Enemy HP thông thường | 15 |
| Boss HP | 180 |

Boss sử dụng bộ chỉ số riêng.

Không áp dụng hệ số tăng HP/Damage `1.25` dành cho Enemy ở các phòng nằm cạnh Boss Room lên chính Boss.

---

## 4.4. Dodge & Interaction — Né đòn và tương tác

### 4.4.1. Fan Projectile

- Player có thể né projectile bằng cách di chuyển.
- Projectile có nguồn từ Boss gây sát thương lên Player.
- Projectile sử dụng quy tắc Ricochet:
  - Hai lần chạm tường đầu tiên: nảy.
  - Lần chạm tường thứ ba: biến mất.
  - Khi chạm Player và gây sát thương: biến mất ngay lập tức.
- Tường chặn projectile.

### 4.4.2. Jump Attack

- Player có thể né Jump Attack bằng cách rời khỏi vùng đáp xuống `3x3`.
- Vị trí mục tiêu được lấy từ vị trí hiện tại của Player khi Boss bắt đầu nhảy và được giữ nguyên trong suốt thời gian cảnh báo `1.5 giây`.
- Boss biến mất trong lúc nhảy và không thể bị Player gây sát thương.
- Boss không thể chọn ô tường làm vị trí đáp xuống.
- Nếu không tìm được vị trí đáp xuống hợp lệ, Boss đáp xuống vị trí trung tâm phòng và bắt đầu lại Attack Sequence.
- Khi tiếp đất, Boss tạo vụ nổ `3x3` gây sát thương theo công thức đã thống nhất. Sát thương được làm tròn xuống bằng `floor()`.

### 4.4.3. Boss Vulnerability

- Khi Boss đang bắn projectile, Boss vẫn có thể nhận sát thương từ Player.
- Khi Boss đang nhảy và biến mất, Boss không thể nhận sát thương.
- Khoảng nghỉ sau các đợt tấn công là cơ hội để Player vừa di chuyển né tránh vừa tiếp tục tấn công.
- Không có trạng thái bất tử bổ sung ngoài thời gian Boss biến mất trong Jump Attack.

---

## 4.5. Victory & Rewards — Điều kiện thắng và phần thưởng

### 4.5.1. Điều kiện thắng

Khi Boss HP giảm về `0`:

1. Boss bị đánh bại.
2. Boss ngừng tấn công và không còn gây sát thương.
3. Tất cả cửa Boss Room được mở khóa.
4. Run kết thúc với trạng thái `Victory`.
5. Hiển thị màn hình kết quả run.

### 4.5.2. Run Result Statistics

Danh sách thống kê bắt buộc hoặc bổ sung trên Result Screen được quy định theo Must/Should/Could classification tại `# Step 6 — Replay, UI và phạm vi MVP`, mục 6.6.2–6.7.3. Step 4 không đặt một danh sách thống kê riêng có mức độ bắt buộc khác.

### 4.5.3. Boss Rewards

Sau khi đánh bại Boss, Player nhận:

- `1` phần thưởng cố định.
- `2` phần thưởng ngẫu nhiên.

Phần thưởng được trao sau khi Boss bị đánh bại và run đạt trạng thái Victory.

**Quy tắc lựa chọn phần thưởng:**

- Quy tắc phần thưởng cố định, random reward pool, xử lý trùng Item ID và Reward Storage được quy định tại `# Step 5 — Items, Loot & Player Stats`, mục 5.6.

---

## 4.6. Phase Scope — Phạm vi triển khai

### Phase 1

Triển khai:

- Brood Mother với hai kỹ năng Fan Ricochet Projectile và Jump Attack.
- Chu kỳ sử dụng kỹ năng cố định.
- Boss HP và damage.
- Quy tắc chọn vị trí đáp xuống, xử lý khi không tìm được vị trí hợp lệ.
- Quy tắc né đòn, va chạm và thời gian Boss không thể nhận sát thương.
- Điều kiện Boss bị đánh bại.
- Mở khóa Boss Room và kết thúc run.
- Màn hình kết quả run.
- Hệ thống phần thưởng sau khi đánh bại Boss theo các quy tắc đã thống nhất tại `# Step 5 — Items, Loot & Player Stats`, mục 5.6.

### Phase 2

- Chỉ ghi nhận là hướng mở rộng trong tương lai.
- Chưa thiết kế chi tiết kỹ năng hoặc hành vi Phase 2.
- Không đưa Phase 2 vào phạm vi triển khai ban đầu.

---

**Status:** Working Agreement — Các quyết định thiết kế đã được thống nhất trong quá trình thảo luận giữa người dùng và ChatGPT. Chưa được toàn đội phê duyệt.

---

# Step 5 — Items, Loot & Player Stats

> **Trạng thái:** Working Agreement giữa Team Lead và ChatGPT. Chưa được toàn đội phê duyệt.

---

## 5.1. Pickup System

### 5.1.1. Health Pickup

- Health Pickup được đưa vào MVP.
- Tỷ lệ xuất hiện Health Pickup tại mỗi vị trí Loot được quy định tại mục 5.5.3.
- Khi Player nhặt Health Pickup:
  - Nếu `Current HP` thấp hơn `Max HP`, hồi thêm 10 HP.
  - `Current HP` không được vượt quá `Max HP`.
  - Nếu Player đang đầy HP, Pickup vẫn được thu thập và biến mất, nhưng không làm thay đổi HP.

**Ví dụ:**

| Current HP | Max HP | HP sau khi nhặt |
|---:|---:|---:|
| 50 | 100 | 60 |
| 95 | 100 | 100 |
| 100 | 100 | 100 |

### 5.1.2. Coin Pickup

- Không đưa Coin Pickup vào MVP.
- Hệ thống tiền tệ được loại khỏi MVP theo quy tắc Workshop tại mục 5.8.

### 5.1.3. Bomb Pickup

- Không đưa Bomb Pickup vào MVP.

---

## 5.2. Stat Modifier System

### 5.2.1. Các chỉ số được hỗ trợ Modifier

| Stat | Viết tắt | Ý nghĩa | Ví dụ Modifier |
|---|---|---|---|
| Max HP | HP | Giới hạn HP tối đa | +20 HP |
| Attack Damage | AD | Sát thương tấn công | +2 AD |
| Attack Speed | AS | Tốc độ tấn công | +1.5 AS |
| Movement Speed | MS | Tốc độ di chuyển | +15% MS |
| Crit Rate | CR | Tỷ lệ tung ra đòn chí mạng | +10 điểm phần trăm CR |
| Crit Damage Multiplier | CDM | Hệ số nhân sát thương chí mạng | +20 điểm phần trăm CDM |
| Crit Damage | CD | Sát thương gây ra khi tung đòn chí mạng | Được tính từ CDM và AD |

**Attack Range không nằm trong danh sách Modifier thông thường.**

- Attack Range phụ thuộc vào loại vũ khí đang trang bị.
- Các vũ khí có hình dạng và phạm vi tấn công khác nhau, ví dụ Sword và Axe.
- Vì vậy, không áp dụng một Modifier chung kiểu `+1 Range` ở thời điểm hiện tại.
- Nếu muốn mở rộng Attack Range trong tương lai, cần thiết kế cơ chế riêng có xét đến loại vũ khí.

### 5.2.2. Quy ước đơn vị

**Attack Speed (AS)**

- AS biểu thị số lần tấn công mỗi giây.
- `1.00 AS` tương đương 1 lần tấn công/giây.
- `1.50 AS` tương đương 1.5 lần tấn công/giây.

**Movement Speed (MS)**

- MS biểu thị số tile/cell Player di chuyển được trong một giây.
- `1.00 MS` tương đương 1 tile/giây.
- `1.50 MS` tương đương 1.5 tile/giây.

**Attack Damage (AD)**

- AD biểu thị lượng sát thương cơ bản của đòn tấn công.
- Base Attack Damage hiện tại là 8.

**Crit Rate (CR)**

- CR biểu thị xác suất một đòn tấn công trở thành đòn chí mạng.
- Đơn vị tính là phần trăm (%).
- Final CR không được vượt quá 100%.

**Crit Damage Multiplier (CDM)**

- CDM biểu thị hệ số nhân sát thương của đòn chí mạng so với AD.
- Đơn vị tính là phần trăm (%).
- Final CDM không được thấp hơn 125%.

**Crit Damage (CD)**

- CD biểu thị lượng sát thương gây ra khi đòn tấn công chí mạng.
- CD được tính dựa trên Final CDM và Final AD.

### 5.2.3. Công thức Modifier chung

Áp dụng cho bốn chỉ số: **AD, AS, MS và HP**.

`Calculated Stat = (Base Stat + Stat Flat Modifier) × (100% + Stat Percentage Modifier)`

Trong đó:

- `Base Stat`: chỉ số cơ bản.
- `Stat Flat Modifier`: tổng Flat Modifier của chỉ số tương ứng.
- `Stat Percentage Modifier`: tổng Percentage Modifier của chỉ số tương ứng.

Quy tắc cộng Percentage Modifier:

- Cộng tất cả Percentage Modifier của cùng một chỉ số trước.
- Sau đó áp dụng tổng phần trăm một lần lên giá trị sau Flat Modifier.
- Ví dụ: +10% và +20% được tính thành +30%, không nhân lần lượt hai lần.

**Quy tắc giới hạn chỉ số:**

Final AD, AS, MS và Max HP không được thấp hơn Base Stat tương ứng.

`Final Stat = max(Base Stat, Calculated Stat)`

Công thức này áp dụng thống nhất cho Modifier đến từ Equipment và Consumables.

**Ví dụ:**

| Stat | Base Stat | Flat Modifier | Percentage Modifier | Calculated Stat | Final Stat |
|---|---:|---:|---:|---:|---:|
| AD | 8 | +3 | 0% | 11 | 11 |
| AS | 1 | +1.5 | -15% | 2.125 | 2.125 |
| MS | 1.5 | +0.5 | 0% | 2.00 | 2.00 |
| HP | 100 | +20 | +5% | 126 | 126 |

Nếu một Modifier âm khiến Calculated Stat thấp hơn Base Stat, Final Stat được giới hạn về Base Stat.

### 5.2.4. Quy tắc Critical Stats

Các chỉ số CR, CDM và CD không sử dụng Percentage Modifier theo công thức chung ở mục 5.2.3.

**Crit Rate (CR)**

`Final CR = Base CR + Crit Rate Modifier`

- CR Modifier được cộng theo điểm phần trăm.
- CR không thể vượt quá 100%.
- Nếu kết quả vượt quá 100%, giới hạn Final CR về 100%.

**Crit Damage Multiplier (CDM)**

`Final CDM = Base CDM + CDM Modifier`

- CDM Modifier được cộng theo điểm phần trăm.
- Final CDM không được thấp hơn 125%.
- Không có Percentage Modifier cho CDM.

**Crit Damage (CD)**

`Final CD = Final AD × Final CDM`

- CD được tính từ Final CDM và Final AD.
- Không có Modifier trực tiếp cho CD trong quy tắc hiện tại.

### 5.2.5. Quy tắc HP

Player có ba chỉ số HP riêng biệt:

| Chỉ số | Ý nghĩa |
|---|---|
| `Base HP` | HP cơ bản của Player, mặc định là 100 |
| `Max HP` | Giới hạn HP cuối cùng sau khi áp dụng Modifier |
| `Current HP` | Lượng HP hiện tại của Player |

Công thức:

`Max HP = max(Base HP, (Base HP + HP Flat Modifier) × (100% + HP Percentage Modifier))`

**Khi Max HP tăng:**

- `Current HP` không tự động tăng.
- Việc tăng Max HP không được xem là hành động hồi máu.
- Quy tắc này áp dụng cho Modifier từ Equipment và Consumables.

Ví dụ:

| Trạng thái | Base HP | Max HP | Current HP |
|---|---:|---:|---:|
| Ban đầu | 100 | 100 | 70 |
| Equip item +20 HP | 100 | 120 | 70 |
| Equip thêm item +5% HP | 100 | 126 | 70 |

**Khi Max HP giảm:**

- Nếu `Current HP` vượt quá `Max HP` mới, giới hạn `Current HP` về `Max HP` mới.
- Nếu `Current HP` không vượt quá `Max HP` mới, giữ nguyên `Current HP`.

Ví dụ:

| Trạng thái | Base HP | Max HP | Current HP |
|---|---:|---:|---:|
| Trước khi Unequip | 100 | 120 | 110 |
| Sau khi Unequip item +20 HP | 100 | 100 | 100 |

### 5.2.6. Ví dụ tổng hợp Modifier từ Equipment

**Base Stats của Player trong ví dụ:**

| Stat | Giá trị |
|---|---:|
| AD | 8.00 |
| AS | 1.00 |
| MS | 1.50 |
| HP | 100 |
| CR | 5% |
| CDM | 150% |

Các giá trị trên là dữ liệu minh họa cho phép tính, chưa mặc định là toàn bộ Base Stats chính thức của MVP.

**Equipment đang trang bị:**

| Equipment | Modifier |
|---|---|
| Kiếm | +3 AD, +1.5 AS, +10 điểm phần trăm CR |
| Giáp | +20 HP, +0.5 MS |
| Nhẫn | +5% HP, +20 điểm phần trăm CDM, -15% AS |

**Kết quả Final Stats:**

| Stat | Phép tính | Final |
|---|---|---:|
| AD | (8 + 3) × 100% | 11 |
| AS | (1 + 1.5) × (100% - 15%) | 2.125 |
| MS | (1.5 + 0.5) × 100% | 2.00 |
| HP | (100 + 20) × (100% + 5%) | 126 |
| CR | 5% + 10% | 15% |
| CDM | 150% + 20% | 170% |
| CD | 170% × 11 | 18.7 |

### 5.2.7. Modifier Lifecycle

- Equipment Modifier được áp dụng khi Equipment được trang bị.
- Khi Equipment bị tháo hoặc thay thế, Modifier tương ứng phải được gỡ khỏi kết quả tính toán.
- Consumable Modifier chỉ có hiệu lực trong thời gian Buff tương ứng.
- Khi Buff hết hạn, Modifier tương ứng phải được gỡ.
- Việc thêm hoặc gỡ Modifier phải cập nhật lại Final Stats.
- Modifier không được cộng dồn lặp lại do cập nhật trang bị, nhận tín hiệu hoặc tính toán lại Stats.

**Quy tắc New Run:**

- Modifier và hiệu ứng tạm thời phải được xử lý theo vòng đời của Run.
- Thứ tự reset được thiết kế là:
  1. Dừng Combat và các timed effect đang chạy.
  2. Xóa active Consumable effect.
  3. Reset trạng thái Equipment của Run trước.
  4. Xóa toàn bộ Modifier trong Stat Manager.
  5. Reset Player HP và các trạng thái khác thuộc Run.
  6. Khởi tạo starting Equipment, nếu có.
  7. Tính lại Final Stats.
- Thứ tự reset này đã được thiết kế chốt ở Step 5.
- Việc ánh xạ thứ tự reset này vào implementation vẫn là phụ thuộc kỹ thuật cần đối chiếu với thiết kế Run Management và `docs/architecture.md`.

### 5.2.8. Stat Manager Architecture

Phương án kiến trúc được chọn ở mức thiết kế: **B — sử dụng Stat Manager riêng để quản lý Modifier và tính toán Final Stats.**

Phân chia trách nhiệm đề xuất:

| Thành phần | Trách nhiệm |
|---|---|
| Equipment Manager | Sở hữu và cung cấp Equipment Modifier |
| Consumable System | Sở hữu và quản lý temporary effect cùng duration của Consumable |
| Stat Manager | Tổng hợp Modifier và tính toán Final Stats |
| Player / Combat | Đọc Final Stats và không tự áp dụng Modifier |

API đề xuất:

- `get_base_stats()`
- `get_final_stats()`
- `add_modifier(source_id, modifier)`
- `remove_modifier(source_id)`
- `clear_all_modifiers()`
- `recalculate_stats()`

Nguyên tắc:

- Stat Manager là nơi tập trung tính toán Final Stats.
- Equipment Manager sở hữu Equipment Modifier.
- Consumable System sở hữu temporary effect và duration.
- Player / Combat đọc Final Stats và không tự áp dụng Modifier.
- Modifier phải có định danh hoặc cơ chế quản lý tương đương để tránh thêm/gỡ trùng lặp.
- API trên là API đề xuất cho design Option B; phạm vi gameplay và responsibility đã được thiết kế chốt, nhưng API và reset lifecycle vẫn cần xác nhận kỹ thuật trước implementation.
- Việc xác nhận compatibility với `docs/architecture.md` §7.6 và quy trình thay đổi API tại §7.7 là phụ thuộc kỹ thuật, không làm thay đổi gameplay design đã được chấp thuận.
- Không thay đổi `docs/architecture.md` để ép buộc một compatibility.
- Tương thích kiến trúc: chưa xác nhận chính thức. `docs/architecture.md` §7.6 không định nghĩa Stat Manager hiện có nên không xác nhận thêm là tương thích và cũng không xác nhận là có xung đột trực tiếp; quyền trách nhiệm và shared API vẫn phải được team xác nhận trước khi implementation.

---

## 5.3. Consumable System

### 5.3.1. Quy tắc chung

- MVP sử dụng bốn loại Consumable dạng Potion.
- Consumables được sử dụng thông qua Hotbar.
- Hotbar có đúng 4 slot, tương ứng phím 1–4.
- Player có thể sử dụng Consumable cả trong và ngoài Combat.
- Mỗi Potion có hiệu ứng riêng.
- Không thể sử dụng Potion cùng loại khi Buff tương ứng vẫn còn hiệu lực.
- Buff cùng loại không được cộng dồn và không được làm mới thời gian bằng cách sử dụng lại Potion.
- Khi Buff hết hạn, Modifier tương ứng được gỡ khỏi Stat Manager.
- Các hiệu ứng có thời hạn được quản lý bởi Consumable System, không yêu cầu xây dựng một hệ thống thời hạn chung cho mọi loại Modifier.

### 5.3.2. Health-Regen Potion

- Hồi HP theo thời gian.
- Lượng HP mất được xác định tại thời điểm sử dụng Potion.
- Mỗi giây, hồi 10% lượng HP đã mất tại thời điểm kích hoạt.
- Thời gian hiệu lực: 5 giây.
- Tổng lượng hồi lý thuyết là 50% lượng HP đã mất tại thời điểm kích hoạt, nếu không có thay đổi HP khác trong thời gian hiệu lực.
- HP hồi được không vượt quá Max HP.

**Ví dụ:**

Player có Max HP 100 và Current HP 50 khi sử dụng:

- HP đã mất tại thời điểm kích hoạt: 50.
- Mỗi giây hồi: 5 HP.
- Thời gian hiệu lực: 5 giây.
- Tổng lượng hồi lý thuyết: 25 HP.

### 5.3.3. Strength Potion

- Tăng Attack Damage: **+25% AD**.
- Tăng Max HP: **+20% Max HP**.
- Thời gian hiệu lực: **20 giây**.
- Modifier được gỡ khi hết thời gian hiệu lực.
- Việc tăng Max HP không tự động hồi Current HP.

### 5.3.4. Swift Potion

- Tăng Movement Speed: **+30% MS**.
- Tăng Attack Speed: **+25% AS**.
- Thời gian hiệu lực: **20 giây**.
- Modifier được gỡ khi hết thời gian hiệu lực.

### 5.3.5. Wrath Potion

- Tăng Crit Rate: **+20 điểm phần trăm CR**.
- Tăng Crit Damage Multiplier: **+25 điểm phần trăm CDM**.
- Thời gian hiệu lực: **20 giây**.
- Modifier được gỡ khi hết thời gian hiệu lực.
- Final CR vẫn không vượt quá 100%.
- Final CDM vẫn không thấp hơn 125%.

---

## 5.4. Boss Reward Equipment

### 5.4.1. Broodfang Spear

- Broodfang Spear là Equipment đặc biệt được nhận cố định sau khi đánh bại Boss.
- Đây là vũ khí có hiệu ứng tích lũy độc riêng, gọi là **Brood Poison**.

**Thông số Equipment:**

| Thuộc tính | Giá trị |
|---|---:|
| Attack Speed Modifier | +30% AS |
| Brood Poison Activation Chance | 40% mỗi đòn đánh |
| Brood Poison Damage | 4 × số stack / giây |
| Brood Poison Duration | 3 giây |
| Maximum Stack | 15 stack / kẻ thù |

### 5.4.2. Brood Poison — Debuff

- Mỗi đòn đánh của Player có 40% cơ hội áp dụng Brood Poison lên kẻ thù.
- Mỗi lần kích hoạt thành công, thêm 1 stack Brood Poison.
- Mỗi stack gây 4 damage/giây.
- Mỗi kẻ thù có thể tích lũy tối đa 15 stack.
- Stack được quản lý riêng trên từng kẻ thù.

Công thức sát thương:

`Brood Poison DPS = 4 × Current Stack Count`

**Ví dụ:**

| Stack | Poison DPS |
|---:|---:|
| 1 | 4 |
| 5 | 20 |
| 10 | 40 |
| 15 | 60 |

### 5.4.3. Quy tắc Stack và Refresh

- Khi kích hoạt thành công và mục tiêu chưa đạt giới hạn 15 stack, thêm 1 stack mới.
- Khi có stack mới được áp dụng, thời gian tồn tại của các stack Brood Poison trên mục tiêu được làm mới về 3 giây.
- Khi mục tiêu đã đạt 15 stack:
  - Không thêm stack vượt quá giới hạn.
  - Nếu kích hoạt Brood Poison thành công, giữ nguyên 15 stack.
  - Làm mới thời gian tồn tại của debuff về 3 giây.
- Khi hết thời gian hiệu lực, Brood Poison trên mục tiêu được gỡ bỏ.

**Ví dụ:** Mục tiêu đang có 15 stack. Một đòn đánh tiếp theo kích hoạt Brood Poison thành công. Mục tiêu vẫn giữ 15 stack, tiếp tục chịu 60 damage/giây và thời gian tồn tại được làm mới về 3 giây.

---

## 5.5. Loot System

### 5.5.1. Thời điểm xuất hiện Loot

- Loot được tạo ra sau khi phòng được Clear.
- Loot không xuất hiện trước khi điều kiện Clear phòng được đáp ứng.
- Treasure Room cũng chỉ tạo Loot sau khi tất cả kẻ thù trong phòng bị tiêu diệt.

### 5.5.2. Loot khi Inventory đầy

- Nếu Inventory đầy, Loot vẫn nằm trên mặt đất.
- Player có thể quay lại nhặt sau khi đã giải phóng chỗ trống trong Inventory.
- Loot trên mặt đất tồn tại đến khi được nhặt hoặc Run kết thúc.

### 5.5.3. Loot Position và Loot Pool

- Combat Room có 2 Loot Position.
- Treasure Room có 3 Loot Position.
- Mỗi vị trí Loot thực hiện roll độc lập:
  - 40% Health Pickup.
  - 30% Equipment.
  - 30% Consumable.
- Equipment Pool của Room Loot dùng MVP Equipment Pool đang tồn tại.
- Consumable Pool của Room Loot gồm bốn Potion: Health-Regen, Strength, Swift và Wrath.
- Broodfang Spear không được đưa vào Room Loot.
- Trong từng category, phần tử được chọn đều nhau; không có rarity tier.
- Placement và lựa chọn Loot phải xác định hoàn toàn từ Run Seed.

---

## 5.6. Boss Reward Distribution

- Sau khi Boss bị đánh bại và Run chuyển sang Victory, Player nhận tổng cộng 3 phần thưởng.
- Một phần thưởng là Equipment cố định: **Broodfang Spear**.
- Hai phần thưởng còn lại được chọn ngẫu nhiên từ MVP Equipment và bốn Potion: Health-Regen, Strength, Swift và Wrath.
- Hai phần thưởng ngẫu nhiên phải có Item ID khác nhau.
- Broodfang Spear không được đưa vào random reward pool.
- Nếu pool không còn đủ hai Item ID riêng biệt thì cho phép phần thưởng trùng nhau thay vì bỏ bớt phần thưởng.
- Broodfang Spear là phần thưởng cố định, không được chọn lại như một random reward.

**Boss Reward Inventory:**

- Sử dụng một Reward Storage tạm riêng với Inventory thường.
- Giữ đủ cả ba phần thưởng ngay cả khi Inventory đầy.
- Khi Inventory có chỗ trống, Player được phép chuyển phần thưởng từ Reward Storage vào Inventory.
- Không tự động xóa hoặc thay thế item đang có trong Inventory.
- Reward Storage chỉ tồn tại trong kết quả của Run hiện tại.
- Phần thưởng không được chuyển vào Inventory không tự động bị loại bỏ trong khi Reward Storage vẫn còn hiệu lực.

---

## 5.7. Passive Items

- Passive Items không được đưa vào MVP.
- Không cần xây dựng Passive Item Pool trong phạm vi hiện tại.
- Không cần định nghĩa danh sách 6–8 Passive Items cho MVP.
- Stat Modifier System vẫn được thiết kế để Equipment và Consumables có thể cung cấp Modifier thông qua Stat Manager.
- Passive Items có thể được xem xét trong giai đoạn mở rộng sau MVP.

---

## 5.8. Shop và Workshop

- Shop không được đưa vào MVP.
- Workshop thay thế Shop trong thiết kế hiện tại.
- Workshop tập trung vào cơ chế crafting/combining Equipment.
- Workshop có thể xuất hiện hoặc không tùy theo Seed.
- Workshop không bắt buộc để hoàn thành Run.
- Player cần sở hữu các nguyên liệu trong Inventory để crafting; không bắt buộc phải trang bị các nguyên liệu đó.
- MVP có hai fixed crafting recipe.
- Nguyên liệu phải được sở hữu trong Inventory nhưng không cần được trang bị.
- Chỉ tiêu thụ nguyên liệu sau khi crafting thành công.
- Nếu nguyên liệu không đủ hoặc Inventory không thể chứa output, crafting thất bại và không tiêu thụ nguyên liệu.
- Không có currency, Shop, recipe-unlock progression hoặc rarity system trong MVP.
- Giao diện Workshop vẫn thuộc phạm vi cần được thiết kế riêng.

### 5.8.1. Long Sword Recipe

- Ingredients: 2 Sword.
- Output: 1 Long Sword.
- Concept: tầm tấn công dài hơn, sát thương và Crit tốt hơn, nhưng Attack Speed chậm hơn Sword.
- Exact weapon stats và detailed combat values thuộc Equipment Data và vẫn pending; tài liệu này không invent giá trị stat cụ thể.

### 5.8.2. Gunblade Recipe

- Ingredients: 1 Sword + 1 Gun.
- Output: 1 Gunblade.
- Concept: tấn công melee lên kẻ địch ở gần và tấn công projectile lên kẻ địch ở xa.
- Exact weapon stats và detailed combat values thuộc Equipment Data và vẫn pending; tài liệu này không invent giá trị stat cụ thể.

---

## 5.9. Remaining Decisions

Các nội dung dưới đây chưa được chốt đầy đủ và cần tiếp tục thảo luận trước khi chuyển sang triển khai:

### Stat Manager và Run Lifecycle
- Phạm vi gameplay của Option B đã được thiết kế chốt: responsibility split, proposed API và New Run reset order được retain như trong 5.2.
- Compatibility của API và lifecycle với `docs/architecture.md` §7.6 vẫn cần được xác nhận trước implementation.
- Quy trình thay đổi shared API theo `docs/architecture.md` §7.7 vẫn phải được tuân thủ.
- Đây là technical dependency, không phải unresolved Workshop hoặc gameplay-design decision.
- Cách định danh và tránh trùng lặp Modifier vẫn cần được hoàn thiện trong implementation design.

### Workshop
- Hai fixed recipe đã được chốt đầy đủ ở mức ingredients và output.
- Exact weapon stats và detailed combat values cho Long Sword và Gunblade vẫn thuộc Equipment Data và còn pending.
- Giao diện Workshop vẫn cần được thiết kế.
- Quy tắc tiêu thụ nguyên liệu và xử lý Inventory đã được thiết kế chốt ở Step 5.

**Nguyên tắc:** Các nội dung chưa chốt trong mục 5.9 không được tự động xem là yêu cầu triển khai. Trước khi triển khai, cần hoàn thiện quyết định thiết kế và đối chiếu với `docs/architecture.md` cùng các Issue liên quan.

---

# Step 6 — Replay, UI và phạm vi MVP

## 6.1. Input Replay System

### 6.1.1. Fixed Simulation Tick

- Gameplay Simulation sử dụng Fixed Simulation Tick với tần suất **60 ticks/second**.
- Input gameplay được xử lý và ghi nhận theo từng tick.
- Replay Playback phải sử dụng cùng Tick Rate và thứ tự xử lý gameplay như Run ban đầu.

### 6.1.2. Input Recording

- Hệ thống ghi lại các input gameplay của Player theo từng tick.
- Input được ghi nhận bao gồm:
  - Di chuyển 8 hướng.
  - Tấn công và hướng ngắm.
  - Sử dụng Hotbar bằng phím 1–4.
  - Các input gameplay khác có ảnh hưởng đến trạng thái Run.
- Không ghi trực tiếp vị trí Player, Enemy hoặc trạng thái chiến đấu để thay thế input ban đầu.
- Replay Data phải giữ được thứ tự và tick tương ứng của từng input.

### 6.1.3. Replay Playback và Determinism

- Replay Playback phát lại input theo đúng tick đã được ghi nhận.
- Cùng Seed, Config và Input Replay phải tạo ra kết quả gameplay tương đương.
- Random Number Generation (RNG) phải có khả năng tái lập trong quá trình Replay.
- Thứ tự cập nhật gameplay phải ổn định để tránh sai lệch giữa Run ban đầu và Replay.
- Replay Metadata cần lưu:
  - Seed.
  - Dungeon Config.
  - Simulation Tick Rate.
  - Replay Version.

### 6.1.4. Replay Storage

- Hệ thống tự động ghi Replay trong mỗi Run.
- MVP chỉ giữ Replay của Run gần nhất trong phiên chơi hiện tại.
- Không yêu cầu lưu trữ nhiều Replay vào ổ đĩa.
- Khi Run mới bắt đầu, Replay của Run trước không còn được giữ làm Replay hiện tại.

## 6.2. Replay Viewer

### 6.2.1. Phạm vi MVP

Replay Viewer cho phép Player xem lại Run vừa hoàn thành.

Các chức năng bắt buộc:

- **Play:** bắt đầu hoặc tiếp tục phát Replay.
- **Pause:** tạm dừng Replay.
- **Playback Speed:** hỗ trợ tốc độ 1x và 2x.
- **Exit:** thoát Replay Viewer và quay lại Result Screen.

### 6.2.2. Quy tắc hoạt động

- Khi Replay đang phát, Player không được điều khiển nhân vật.
- Replay Viewer sử dụng Input Replay đã ghi nhận, không tạo một Run mới.
- Replay Viewer và Replay Same Seed là hai chức năng riêng biệt:
  - Watch Replay: xem lại chính xác Run vừa hoàn thành.
  - Replay Same Seed: bắt đầu một Run mới bằng Seed của Run trước.

### 6.2.3. Ngoài phạm vi MVP

- Replay Timeline.
- Tua đến một tick bất kỳ.
- Tua ngược Replay.
- Playback Speed 4x.
- Lưu trữ nhiều Replay lâu dài.
- Import / Export Replay.

## 6.3. HUD — Heads-Up Display

### 6.3.1. Thông tin bắt buộc

HUD MVP phải hiển thị:

**HP**
- Hiển thị Current HP và Max HP.
- HP được biểu diễn bằng thanh máu và giá trị số.

**Hotbar**
- Hiển thị chính xác 4 Hotbar Slot, đánh số từ 1 đến 4.
- Hiển thị Item được gán trong từng Slot.
- Hiển thị số lượng Consumable còn lại.
- Thể hiện trạng thái Potion không thể sử dụng khi Buff cùng loại đang hoạt động.

**Minimap**
- Minimap luôn hiển thị trên HUD.
- Không yêu cầu phím bật/tắt Minimap trong MVP.

### 6.3.2. Thông tin không hiển thị trên HUD MVP

- Seed: chỉ hiển thị trong Result Screen.
- Coins: không sử dụng hệ thống tiền trong MVP.
- Bombs: không có Bomb Pickup trong MVP.
- Equipment đang trang bị: xem trong Inventory UI, không cần hiển thị riêng trên HUD.

## 6.4. Camera System

### 6.4.1. Camera Behavior

- Camera theo Room hiện tại của Player.
- Khi Player chuyển sang Room khác, Camera chuyển ngay lập tức sang Room mới.
- Camera không đóng khung toàn bộ Dungeon.
- Camera tập trung vào Room hiện tại thay vì hiển thị nhiều Room cùng lúc.

### 6.4.2. Ngoài phạm vi MVP

- Camera Transition Animation.
- Camera Shake.
- Camera Zoom động.
- Các hiệu ứng chuyển cảnh phức tạp.

## 6.5. Minimap System

### 6.5.1. Room Visibility

Minimap hiển thị vị trí của tất cả Room và các đường kết nối giữa chúng ngay từ đầu.

Các Room có ba trạng thái:

| Trạng thái | Quy tắc hiển thị |
|---|---|
| Unexplored | Hiển thị Room màu xám; không tiết lộ loại Room |
| Explored | Hiển thị Room đã khám phá và loại Room tương ứng |
| Cleared | Hiển thị dấu hiệu riêng để phân biệt Room đã Clear |

### 6.5.2. Minimap Elements

Minimap MVP phải hiển thị:

- Vị trí và hình dạng của các Room.
- Đường kết nối giữa các Room.
- Player Marker.
- Trạng thái Unexplored, Explored và Cleared.
- Loại Room sau khi Player khám phá Room đó.

Các loại Room được hiển thị sau khi khám phá:
- Start Room.
- Combat Room.
- Treasure Room.
- Workshop Room.
- Boss Room.

### 6.5.3. Visibility Rules

- Room chưa khám phá không tiết lộ loại Room.
- Room đã khám phá hiển thị loại Room tương ứng.
- Room đã Clear có dấu hiệu trực quan riêng.
- Không hiển thị vị trí Enemy hoặc Loot cụ thể trên Minimap.
- Minimap luôn hiển thị trong quá trình chơi.

## 6.6. Result Screen

### 6.6.1. Result Conditions

Result Screen xuất hiện trong cả hai trường hợp:

- **Victory:** Player đánh bại Boss và hoàn thành Run.
- **Game Over:** Player thất bại và Run kết thúc.

### 6.6.2. Result Information

Result Screen phải hiển thị:

| Thông tin | Mô tả |
|---|---|
| Run Status | Victory hoặc Game Over |
| Seed | Seed được sử dụng trong Run |
| Run Duration | Tổng thời gian Run |
| Rooms Cleared | Số Room đã Clear thành công |
| Items Collected | Danh sách Item và số lượng được nhặt trong Run; không bao gồm Starting Items |
| Boss Rewards | Danh sách phần thưởng nhận sau khi Boss bị đánh bại và Run đạt Victory, bao gồm phần thưởng còn giữ trong Reward Storage |

Quy tắc:
- Run Duration được tính từ khi Run bắt đầu đến khi Run kết thúc.
- Rooms Cleared chỉ tính các Room đã Clear thành công.
- Items Collected chỉ tính Item được nhặt trong Run và không bao gồm Starting Items.
- Boss Rewards được thống kê riêng theo quy tắc tại mục 5.6, không được cộng vào Items Collected.
- Item khởi đầu không được tính là Item Collected.

### 6.6.3. Additional Statistics

Các thống kê sau không bắt buộc trong MVP:

- Enemies Killed.
- Damage Dealt.
- Damage Received.

### 6.6.4. Result Actions

Result Screen phải cung cấp các hành động:

**Watch Replay**
- Mở Replay Viewer để xem lại Run vừa hoàn thành.
- Sử dụng Replay Data của Run hiện tại.

**Replay Same Seed**
- Bắt đầu một Run mới bằng Seed của Run vừa kết thúc.
- Đây là Run mới, không phải Replay Playback.

**New Seed**
- Tạo Seed mới và bắt đầu Run mới.

**Copy Seed**
- Sao chép Seed của Run vừa kết thúc vào Clipboard.

Cả bốn hành động đều khả dụng trong Result Screen của Victory và Game Over.

## 6.7. MVP Scope — Must / Should / Could

### 6.7.1. Must Have

Các chức năng bắt buộc phải hoàn thành trong MVP.

| Nhóm | Nội dung |
|---|---|
| Replay System | Fixed Simulation Tick 60 ticks/second |
| Replay System | Input Recording và Playback theo tick |
| Replay System | Deterministic Replay với Seed, Config và Input Replay |
| Replay System | Replay Metadata và Replay Version |
| Replay System | Chỉ giữ Replay của Run gần nhất trong phiên chơi |
| Replay Viewer | Play / Pause |
| Replay Viewer | Playback Speed 1x / 2x |
| Replay Viewer | Exit về Result Screen |
| HUD | HP / Max HP dạng thanh và giá trị số |
| HUD | Hotbar 4 Slot, phím 1–4 |
| HUD | Số lượng Consumable và trạng thái không thể sử dụng |
| Camera | Camera theo Room, chuyển tức thì |
| Minimap | Hiển thị vị trí tất cả Room và đường kết nối |
| Minimap | Ba trạng thái Unexplored, Explored, Cleared |
| Minimap | Player Marker |
| Minimap | Hiển thị loại Room sau khi khám phá |
| Result Screen | Xuất hiện khi Victory và Game Over |
| Result Screen | Run Status, Seed, Run Duration |
| Result Screen | Rooms Cleared, Items Collected và Boss Rewards |
| Result Actions | Watch Replay |
| Result Actions | Replay Same Seed |
| Result Actions | New Seed |
| Result Actions | Copy Seed |

### 6.7.2. Should Have

Các chức năng có giá trị bổ sung nhưng không phải điều kiện bắt buộc để hoàn thành MVP.

- Hiển thị Equipment đang trang bị trên HUD.
- Enemies Killed trong Result Screen.

### 6.7.3. Could Have

Các chức năng có thể xem xét sau MVP nếu còn thời gian và nguồn lực.

- Damage Dealt / Damage Received trong Result Screen.
- Replay Timeline.
- Tua đến một tick bất kỳ.
- Replay Playback Speed 4x.
- Lưu trữ nhiều Replay lâu dài.
- Import / Export Replay.
- Camera Transition Animation.

### 6.7.4. Excluded from MVP

Các nội dung không thuộc phạm vi MVP:

- Coins trên HUD.
- Bombs trên HUD.
- Hiển thị vị trí Enemy trên Minimap.
- Hiển thị vị trí Loot cụ thể trên Minimap.

## 6.8. Architecture Dependencies và Pending Technical Decisions

### 6.8.1. Input Replay Architecture

Thiết kế Input Replay theo tick và Replay Viewer cần được đối chiếu với kiến trúc hiện tại.

- `docs/architecture.md` §6.2 và FR-12 hiện có quy định Seed-only replay.
- Step 6 đề xuất Input Replay theo tick, bao gồm Input Recording, Playback và Replay Viewer.
- Đây là thay đổi so với replay contract hiện tại và cần được team thảo luận, phê duyệt trước khi implementation.
- Không tự ý thay đổi `docs/architecture.md` khi chưa có quyết định phê duyệt.

### 6.8.2. Technical Verification

Trước khi triển khai Input Replay và Replay Viewer, cần xác minh:

- Fixed Simulation Tick có tương thích với gameplay architecture hiện tại không.
- Input Recording và Playback có thể tái lập chính xác thứ tự input không.
- RNG và thứ tự cập nhật gameplay có bảo đảm Determinism không.
- Replay Data Contract và Replay Version được định nghĩa rõ ràng.
- Replay Viewer có thể sử dụng Replay Data mà không khởi tạo một Run mới.

### 6.8.3. Scope Principle

- Must Have là phạm vi bắt buộc của MVP.
- Should Have chỉ triển khai khi không ảnh hưởng tiến độ và độ ổn định của Must Have.
- Could Have không phải điều kiện hoàn thành MVP.
- Excluded from MVP không được tự ý đưa vào implementation.
- Không mở rộng tính năng ngoài phạm vi đã chốt nếu chưa có quyết định mới.

**Trạng thái Step 6:** Các quyết định về Replay, HUD, Camera, Minimap, Result Screen và MVP Scope đã được thống nhất ở mức thiết kế. Input Replay Architecture vẫn cần team phê duyệt và xác minh kỹ thuật trước khi implementation.

---

# Current Decisions Summary

| Design Area | Current Decision |
|---|---|
| Game Genre | 2D Top-down Room-based Roguelike |
| Run Duration | 5–10 minutes / one floor |
| Dungeon Generator | Preserve existing BSP; room logic runs separately without modifying generator layout |
| Player Movement | Grid-based |
| Main Attack | Melee retained; ranged weapons use 8-direction projectile attacks |
| Player Attack Direction | Determined by the direction from Player to current mouse position |
| Player Base Attack Speed | 1.00 AS |
| Equipment Attack Speed | Equipment modifiers use the common Stat Modifier formula; flat and percentage modifiers are aggregated separately |
| Melee Weapon Range | Unarmed: 1x1; Sword: 3x1; Axe: Sword area plus two side tiles |
| Projectile Types | Normal, Ricochet, Piercing |
| Projectile Speed | Piercing is 50% faster than Normal and Ricochet; individual projectile speeds are configurable |
| Enemy Roster | Crawler, Spitter, Poison Slime, Exploder |
| Crawler | Melee enemy; 1x1 attack area; Base Attack Speed: 1.00 AS |
| Spitter | Ranged enemy; 5x5 firing range; 8-direction attacks; Base Attack Speed: 0.50 AS |
| Poison Slime | Creates a 3x3 poison area lasting 5 seconds; deals 5 damage per second after the first full second; reduces movement speed by 30% |
| Exploder | Stops adjacent to Player, flashes for 1.5 seconds, then explodes in a 3x3 area |
| Boss | Brood Mother; Phase 1 is the initial implementation scope |
| Boss Max HP | 180 HP |
| Boss Skill 1 | Fan Ricochet Projectile: fires 3 projectiles toward Player; one travels directly toward Player and two travel at ±45°; each deals 15 damage |
| Boss Skill 1 Ricochet | Projectiles bounce on the first two wall contacts and disappear on the third; disappear immediately after hitting Player and dealing damage |
| Boss Skill 2 | Jump Attack: targets Player's current position when the Boss starts jumping; landing area is 3x3 and is telegraphed for 1.5 seconds |
| Boss Jump Behavior | Boss disappears and cannot be damaged during the jump; Player can dodge by leaving the landing area; walls block Boss movement and landing positions cannot be on walls |
| Boss Jump Fallback | If no valid landing position is found, Boss lands at the room center and restarts the Attack Sequence from the beginning |
| Boss Jump Damage | `floor(5 + 25% × Player Current HP)`, calculated when the explosion occurs and rounded down |
| Boss Attack Sequence | Fixed cycle: Fan Projectile → Fan Projectile → Jump Attack → Repeat |
| Boss Attack Delays | Waits 1.5 seconds after each Fan Projectile; waits 2 seconds after Jump Attack landing |
| Boss Vulnerability | Boss can be damaged while firing; cannot be damaged while jumping/invisible; no other invulnerability |
| Boss Victory | When Boss HP reaches 0, Boss stops attacking, Boss Room doors unlock, the run ends in Victory, and the result screen is shown |
| Run Result Statistics | Total damage dealt, total damage received, total enemies killed, and equipment equipped last before the run ended |
| Boss Rewards | 1 fixed Broodfang Spear and 2 random rewards; the random rewards use MVP Equipment and four Potions, must have different Item IDs when possible, and may duplicate only when fewer than 2 eligible distinct Item IDs exist |
| Boss Fixed Reward | Broodfang Spear — special Equipment with +30% AS and Brood Poison |
| Boss Random Reward Pool | MVP Equipment plus Health-Regen, Strength, Swift and Wrath Potions; Broodfang Spear is excluded |
| Boss Reward Inventory | Separate temporary Reward Storage retains all 3 rewards when Inventory is full; rewards transfer later when space is available without deleting or replacing existing items |
| Broodfang Spear | +30% AS; each attack has a 40% chance to apply 1 Brood Poison stack |
| Brood Poison | Each stack deals 4 damage per second; duration is 3 seconds; maximum 15 stacks per enemy |
| Brood Poison Stack Refresh | A successful application adds 1 stack if below 15; every successful application refreshes the duration of the debuff to 3 seconds, including when the target already has 15 stacks |
| Brood Poison Maximum Damage | 15 stacks deal 60 damage per second |
| Player HP Baseline | 100 |
| Enemy HP Baseline | 15 |
| Player Base Damage | 8 |
| Enemy Spawn Count | Based on room area; Combat Rooms: 1–4, Treasure Rooms: 2–5 |
| Enemy Composition | Crawler 30%, Spitter 30%, Poison Slime 20%, Exploder 20% |
| Enemy Spawn | Deterministic selection and positions using seed-based RNG |
| Boss-adjacent Difficulty | Enemy HP and Damage ×1.25; enemy count unchanged |
| Replay | Tick-based input replay |
| Room Types | Start, Combat, Treasure, Workshop, Boss |
| Treasure Room | Multiple possible; contains enemies and rewards; reward becomes available after all encounter enemies are defeated |
| Shop | Excluded from MVP |
| Workshop | Replaces Shop; optional appearance determined by seed; focuses on weapon crafting |
| Combat Room Doors | Lock all entrances until the room encounter is cleared |
| Treasure Room Doors | Use the same encounter-clear rule as Combat Rooms |
| Boss Room Doors | Lock all entrances during Boss Fight; unlock after Boss is defeated |
| Room Combat State | Tracks room encounter and door-lock status |
| Player Combat State | Independently tracks whether Player is actively in combat; equipment restrictions depend on this state |
| Health Pickup | Included in MVP; probability and collection behavior are defined by Step 5 §5.1.1 and §5.5.3 |
| Health Pickup Effect | Restores 10 HP, capped at Max HP; collected even when Player is already at full HP |
| Coin Pickup | Excluded from MVP; no currency system |
| Bomb Pickup | Excluded from MVP |
| Stat Modifier Stats | Max HP, AD, AS, MS, CR and CDM; CD is derived from Final AD and Final CDM |
| Stat Modifier Formula | `Calculated Stat = (Base Stat + Total Flat Modifier) × (1 + Total Percentage Modifier)` for AD, AS, MS and HP |
| Percentage Modifier Aggregation | Add all percentage modifiers for the same stat first, then apply the total once |
| Stat Lower Bounds | Final AD, AS, MS and Max HP cannot fall below their corresponding Base Stats |
| Crit Rate | `Final CR = Base CR + CR Modifier`; capped at 100% |
| Crit Damage Multiplier | `Final CDM = Base CDM + CDM Modifier`; minimum 125% |
| Crit Damage | `Final CD = Final AD × Final CDM` |
| HP Modifier Behavior | Increasing Max HP does not automatically heal; decreasing Max HP clamps Current HP if necessary |
| Attack Range Modifier | No generic Attack Range Modifier; range and attack shape are weapon-specific |
| Stat Manager | A separate Stat Manager aggregates modifier sources and calculates Final Stats; Equipment Manager owns Equipment modifiers, Consumable System owns temporary effects/durations, and Player/Combat reads Final Stats |
| Equipment Modifier Lifecycle | Active while equipped; removed when unequipped or replaced |
| Consumable Modifier Lifecycle | Active for the corresponding Buff duration; removed when the effect expires |
| Consumables | Four Potion types: Health-Regen, Strength, Swift and Wrath |
| Consumable Usage | Used through the 4-slot Hotbar with keys 1–4; usable both inside and outside Combat |
| Consumable Same-type Restriction | Cannot use a Potion while a Buff of the same type is still active; same-type effects do not stack or refresh |
| Health-Regen Potion | Restores 10% of the HP missing at activation each second for 5 seconds; theoretical total is 50% of the initially missing HP |
| Strength Potion | +25% AD and +20% Max HP for 20 seconds |
| Swift Potion | +30% MS and +25% AS for 20 seconds |
| Wrath Potion | +20 percentage points CR and +25 percentage points CDM for 20 seconds |
| Passive Items | Excluded from MVP; no Passive Item Pool required |
| Loot Timing | Loot appears after the room is cleared; Treasure Room rewards also become available after all encounter enemies are defeated |
| Loot When Inventory Is Full | Loot remains on the ground and can be collected later |
| Loot Lifetime | Loot remains until collected or the Run ends |
| Loot Distribution | Combat Rooms have 2 Loot positions; Treasure Rooms have 3; each independently rolls 40% Health Pickup, 30% Equipment, 30% Consumable using the Run Seed |
| Loot Item Pools | Room Loot uses the MVP Equipment Pool and Health-Regen, Strength, Swift, Wrath Potions; selection is uniform within each category and Broodfang Spear is excluded |
| Workshop Crafting | Optional; 2 fixed recipes — 2 Sword -> 1 Long Sword, or 1 Sword + 1 Gun -> 1 Gunblade; ingredients must be in Inventory but need not be equipped; consume only after success |
| Workshop Weapon Values | Exact Long Sword and Gunblade weapon stats and combat values remain pending in Equipment Data |
| New Run Modifier Reset | Approved Step 5 order: stop combat/timed effects, clear active Consumables, reset previous-run Equipment, clear Stat Manager modifiers, reset Run state/HP, initialize starting Equipment, recalculate Final Stats |
| Stat Manager API | Approved Option B responsibility split with proposed API get_base_stats, get_final_stats, add_modifier, remove_modifier, clear_all_modifiers, recalculate_stats; implementation compatibility requires architecture §7.6 verification and §7.7 change process |

**Status:** Working Agreement — decisions made during design discussions between the user and ChatGPT. Not yet approved by the full team.

**Pending Team Discussion:**
- Exact weapon stats and detailed combat values for Long Sword and Gunblade in Equipment Data.
- Workshop UI and interaction flow.
- Technical verification of the proposed Stat Manager API and lifecycle/reset compatibility with `docs/architecture.md` §7.6 and the shared-API change process in §7.7.
- Modifier source identifiers and duplicate-update handling in the Stat Manager implementation design.

**Architecture Note:** The Tick-based input replay decision still requires team discussion because it conflicts with the existing `docs/architecture.md` §6.2 / FR-12 contract. The approved Option B gameplay design and proposed Stat Manager API/lifecycle are technical dependencies for implementation; compatibility must be verified against `docs/architecture.md` §7.6, and no direct Stat Manager contract is established there. This document does not claim compatibility or a conflict, does not modify `docs/architecture.md`, and treats any shared API or responsibility change as subject to the change-control requirements in §7.7.

---

# Pending Design Steps

| Step | Topic | Status |
|---|---|---|
| 1 | Gameplay Direction | Working Agreement |
| 2 | Room & Dungeon Design | Working Agreement |
| 3 | Combat & Enemies | Working Agreement |
| 4 | Boss Design | Working Agreement |
| 5 | Items, Loot & Player Stats | Working Agreement |
| 6 | Replay, UI & MVP Scope | Working Agreement |

## Important Notes

1. Các quyết định trong tài liệu này là working agreement giữa Team Lead và ChatGPT, chưa đại diện cho sự phê duyệt của toàn nhóm.
2. Những nội dung có ghi baseline hoặc đề xuất vẫn có thể được điều chỉnh sau khi thảo luận và playtest.
3. Tick-based input replay cần được đối chiếu với `docs/architecture.md` và FR-12 trước khi chốt implementation.
4. Workshop là hướng thiết kế mới thay thế Shop. Hai recipe MVP đã được chốt; exact weapon stats và Replay Architecture vẫn là technical/Equipment Data dependencies cần tiếp tục thảo luận.
5. Chưa cập nhật Issue #38. Sau khi hoàn tất cả 6 bước, sẽ tổng hợp thành một proposal để nhóm review và phê duyệt.