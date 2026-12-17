# GAMEPLAY CONTENT & PROGRESSION EXPANSION

**Project:** Procedural Dungeon SE2026.02.2  
**Loại tài liệu:** Gameplay Proposal  
**Phạm vi:** Content Expansion — không bao gồm Player Skills hoặc Replayability.

> Đề xuất mở rộng enemy, boss, weapon, equipment, chest reward và Trading Room. Các chỉ số, giá và tỷ lệ trong tài liệu là giá trị khởi điểm để playtest, không phải balance cuối cùng.

---

## 1. Mục tiêu và phạm vi

Tài liệu đề xuất một gói mở rộng gameplay nhằm tăng độ đa dạng nội dung trong một run, tạo thêm lựa chọn trang bị và thiết lập vòng lặp sử dụng Coin. Mục tiêu không đơn thuần là tăng độ khó bằng cách tăng HP hoặc damage, mà là tạo ra những kiểu tương tác và quyết định chiến đấu khác nhau.

### 1.1. Phạm vi được yêu cầu

- Giữ nguyên Floor hiện tại đã có đầy đủ enemy roster và boss 2 phase; bổ sung **2 Floor mới**, mỗi Floor có **4–5 enemy thường và 1 boss gồm 2 phase**.
- Tên và chủ đề của Floor hiện tại chưa được nhóm thống nhất; tạm thời giữ nguyên content và để việc đặt tên/chốt chủ đề ở trạng thái cần thảo luận.
- Bổ sung hai loại weapon: **Sword** và **Bow**. Player bắt đầu với một Starter Bow và một Starter Sword có chỉ số cơ bản thấp trong Inventory.
- Mở rộng equipment thuộc bốn slot: **Helmet, Armor, Boots và Accessories**. Mỗi item cần có chỉ số và/hoặc hiệu ứng riêng.
- Điều chỉnh chest reward khi clear room: giảm Health Potion, tăng Equipment.
- Tạo **Trading Room** để Player dùng Coin mua buff potion/equipment và bán item trong inventory lấy Coin.
- Tạm thời không bổ sung Player Skills và không triển khai Replayability.

### 1.2. Ngoài phạm vi

- Không thiết kế active skill, skill tree hoặc hệ thống năng lượng cho Player.
- Không triển khai Endless Mode, Daily Challenge, Achievement, Curse/Blessing hoặc meta-progression.
- Không yêu cầu làm lại toàn bộ dungeon generation; chỉ bổ sung room type và content cần thiết theo kiến trúc hiện tại.
- Không tự ý thay đổi API/module contract đã thống nhất. Các thay đổi cần được trao đổi với owner liên quan trước khi implementation.

### 1.3. Phân loại phạm vi implementation

Để tránh mặc định rằng mọi ý tưởng trong proposal đều có thể triển khai ngay, các hạng mục được chia thành ba nhóm:

- **Core Scope:** Các tính năng chính của đợt mở rộng, có thể triển khai dựa trên hệ thống hiện tại hoặc các thay đổi đã được nhóm thống nhất: hai Floor mới và roster/boss tương ứng, Bow/Sword cùng hai weapon slots hiện tại, equipment cơ bản, điều chỉnh chest reward và một Trading Room mỗi Floor.
- **Extension Scope:** Các tính năng cần mở rộng hoặc chỉnh sửa hệ thống hiện tại trước khi triển khai, ví dụ Critical, Elemental Damage, Knockback, Stagger, Revive, Dodge Trigger hoặc buff modifier/duration nếu project chưa hỗ trợ.
- **Future Consideration:** Các ý tưởng chưa được xác nhận về tính khả thi, effort hoặc mức độ cần thiết. Chưa cam kết triển khai trong đợt này; chỉ đưa vào scope sau khi nhóm thống nhất.

Việc phân loại cụ thể từng special effect cần được xác nhận cùng owner của combat, stat, equipment và các module liên quan trước khi tách implementation task.

## 2. Định hướng thiết kế tổng thể

| Vấn đề hiện tại | Định hướng đề xuất | Kết quả mong muốn |
|---|---|---|
| Các floor lặp lại enemy/boss | Mỗi floor chưa hoàn thiện có enemy roster và boss mang chủ đề riêng | Người chơi nhận biết floor qua enemy và cách chiến đấu |
| Reward ít, Health Potion xuất hiện nhiều | Chuyển trọng tâm reward sang Equipment; giữ potion ở vai trò hỗ trợ | Clear room tạo cảm giác tiến triển và có lựa chọn build |
| Player có arrow attack nhưng chưa có weapon item tương ứng | Cung cấp Starter Bow và Starter Sword chỉ số thấp trong Inventory; gắn arrow attack với Bow và giữ Unarmed Attack làm fallback khi cả hai weapon slots trống | Thống nhất combat với weapon equipment và dual-wield system |
| Có Coin nhưng thiếu nơi tiêu | Trading Room hỗ trợ mua và bán item | Coin trở thành tài nguyên có mục đích sử dụng |
| Equipment ít, thiếu hiệu ứng riêng | Tăng roster theo slot, tạo trade-off giữa các item | Người chơi có lý do cân nhắc thay trang bị |

## 3. Enemy & Boss Expansion

Theo quyết định hiện tại, game có **3 Floor**: giữ nguyên Floor hiện tại đã có đầy đủ enemy và boss 2 phase, đồng thời bổ sung **2 Floor mới**. Mỗi Floor mới được đề xuất có **5 enemy thường và 1 boss gồm đúng 2 phase**. Tên và chủ đề của Floor hiện tại chưa được nhóm thống nhất; không tự ý đổi tên hoặc thiết kế lại roster hiện có.

**Nguyên tắc roster:** Enemy trong cùng một floor cần có vai trò khác nhau (melee, ranged, support, control, durable/disruptor). Không cần đưa tất cả vai trò vào mọi encounter; nên phối hợp khoảng 2–3 vai trò để tạo tình huống chiến đấu dễ đọc và có cách counter.

### 3.1. Floor 2 — Cursed Crypt

**Chủ đề:** Hầm mộ bị nguyền rủa, undead và phép thuật làm suy yếu. Nhịp chiến đấu tập trung vào kiểm soát vị trí và xử lý mục tiêu ưu tiên.

| Enemy | Vai trò | Đòn đánh / hiệu ứng | Cách counter |
|---|---|---|---|
| Crypt Guard | Melee / frontline | Tiến chậm, vung kiếm theo cung phía trước; có đòn nặng với thời gian wind-up dài hơn | Né ngang khi có telegraph; phản công trong recovery |
| Bone Archer | Ranged | Bắn một mũi tên; đôi lúc bắn loạt 3 mũi theo hình quạt | Áp sát hoặc dùng vật cản; tránh đứng lâu trên đường bắn |
| Grave Crawler | Fast melee / flanker | Di chuyển nhanh và lao một đoạn ngắn; damage mỗi đòn thấp nhưng gây áp lực vị trí | Giữ khoảng cách, đón đầu hoặc né sang bên; tránh để nhiều Crawler kẹp hai phía |
| Grave Witch | Support / control | Tạo vùng nguyền rủa làm chậm Player trong thời gian ngắn | Ưu tiên xử lý; vùng ảnh hưởng phải hiển thị rõ và có thời gian thoát |
| Revenant | Durable / disruptor | Khi gần hết HP, kích hoạt một lần hồi sinh với lượng HP thấp | Nhận biết dấu hiệu hồi sinh và đánh bại lần thứ hai; không cho phép kích hoạt lặp vô hạn |

#### Boss — The Crypt Warden (2 phases)

| Phase | Hành vi | Cửa sổ phản công / yêu cầu công bằng |
|---|---|---|
| Phase 1 — Warden | Đánh cận chiến bằng đại kiếm; có cú chém ngang và cú đập tạo vùng nguy hiểm phía trước | Đòn mạnh phải có telegraph rõ. Sau cú đập, boss cần recovery đủ lâu để Player phản công |
| Phase 2 — Cursed Warden | Cường hóa vũ khí; gọi các đợt gai hoặc linh hồn xuất hiện tại vị trí đã báo trước | Không gọi add đồng thời với đòn diện rộng không có khoảng né. Giới hạn số add tồn tại cùng lúc |

**Reward gợi ý:** Coin và một equipment reward có giá trị kỳ vọng cao hơn reward của room thường. Có thể cho Player chọn giữa Equipment và buff potion nếu reward-choice flow phù hợp với hệ thống hiện tại. Đây là đề xuất, cần cân bằng theo economy thực tế.

### 3.2. Floor 3 — Infernal Depths

**Chủ đề:** Pháo đài dung nham, quỷ và sinh vật bùng nổ. Nhịp chiến đấu tập trung vào né vùng nguy hiểm, xử lý enemy áp sát và tận dụng khoảng trống.

| Enemy | Vai trò | Đòn đánh / hiệu ứng | Cách counter |
|---|---|---|---|
| Hell Hound | Fast melee | Chạy vòng cung rồi lao thẳng vào Player; có khoảng dừng ngắn trước khi lao | Né sang bên khi enemy bắt đầu lao; tránh để nhiều con đồng thời khóa hướng |
| Ember Adept | Ranged / area denial | Bắn quả cầu lửa chậm hoặc đánh dấu một vùng nổ sau thời gian báo trước | Di chuyển khỏi vùng đánh dấu; áp sát khi Adept đang recovery |
| Ash Brute | Tank / heavy melee | Đập đất tạo sóng theo đường thẳng; di chuyển chậm và có recovery dài | Tránh đường sóng; phản công trong recovery |
| Magma Slug | Hazard / zone control | Để lại vệt dung nham tồn tại trong thời gian ngắn trên mặt đất | Không đứng trong vùng nguy hiểm; không để vệt dung nham khóa toàn bộ lối đi |
| Imp Bomber | Disruptor | Tiếp cận rồi phát nổ sau tín hiệu âm thanh/animation rõ ràng | Phải có đủ thời gian né; vụ nổ không được gây damage ngay khi enemy vừa xuất hiện |

#### Boss — Infernal Overlord (2 phases)

| Phase | Hành vi | Cửa sổ phản công / yêu cầu công bằng |
|---|---|---|
| Phase 1 — Overlord | Combo cận chiến 2–3 nhát, phóng projectile lửa và đập đất tạo vùng nổ có báo trước | Không lặp combo liên tục mà không có recovery; projectile cần có tốc độ và hitbox dễ đọc |
| Phase 2 — Molten Core | Tạo các vùng dung nham luân phiên; bổ sung một đòn lao hoặc nổ vòng ngoài | Luôn giữ ít nhất một lối di chuyển an toàn; vùng nguy hiểm không được phủ kín arena quá lâu |

**Reward gợi ý:** Coin nhiều hơn boss của floor trước và một equipment có chất lượng cao hơn reward room thường. Không đảm bảo Legendary khi rarity và economy chưa được cân bằng.

### 3.3. Quy tắc AI và độ công bằng

- Mỗi đòn gây damage lớn phải có telegraph bằng animation, âm thanh, vùng đánh dấu hoặc kết hợp các tín hiệu này.
- Tách rõ ba trạng thái: **Wind-up → Attack → Recovery**. Recovery là cửa sổ phản công, không chỉ là thời gian chờ ngẫu nhiên.
- Không để tất cả enemy trong room tung đòn nguy hiểm cùng thời điểm. Có thể giới hạn số enemy được quyền thực hiện đòn tấn công tại một thời điểm.
- Projectile cần có tốc độ, kích thước và thời gian bay cho phép Player phản ứng; tránh projectile xuất hiện sát Player mà không có cảnh báo.
- Hitbox phải khớp hợp lý với hình ảnh/animation; không gây damage sau khi animation tấn công đã kết thúc.
- Boss phase transition cần có tín hiệu rõ và không gây damage ngoài dự kiến trong lúc chuyển phase.
- Ưu tiên tăng độ khó bằng phối hợp vai trò, vị trí và attack pattern trước khi tăng mạnh HP/damage.

## 4. Weapon Expansion — Sword và Bow

Đòn đánh cơ bản hiện tại bắn mũi tên nhưng Player chưa có weapon item tương ứng. Player sẽ bắt đầu với một Starter Bow và một Starter Sword chỉ số thấp trong Inventory. Hành vi bắn tên được gắn với Bow để thống nhất combat và equipment.

### 4.1. Quyết định thiết kế đề xuất

| Tình huống | Đề xuất |
|---|---|
| Player bắt đầu run | Player có sẵn một **Starter Bow** và một **Starter Sword** chỉ số cơ bản thấp trong Inventory. Không bắt buộc tự động trang bị; Player có thể trang bị vào hai weapon slots qua Equipment flow hiện tại. |
| Không có weapon | Player vẫn có thể thực hiện đòn đánh thường bằng tay không (**Unarmed Attack**), tương tự cơ chế đánh thường trong Soul Knight. Đây là phương án tấn công mặc định khi cả hai weapon slot đều trống. |
| Unarmed Attack | Là đòn đánh cơ bản, không cần weapon item. Có damage, attack speed và attack range riêng để cân bằng. Đòn đánh phải có animation, hitbox và feedback rõ ràng; không được sử dụng hành vi bắn arrow khi Player không trang bị Bow. |
| Bow | Weapon tầm xa, sử dụng arrow projectile. Các biến thể có thể khác nhau về damage, attack speed, projectile speed hoặc hiệu ứng riêng. |
| Sword | Weapon cận chiến; tấn công theo hướng Player đang đối mặt, có tầm đánh ngắn và hitbox rõ. |
| Dual-wield | Giữ nguyên cơ chế dual-wield hiện tại. Player có **2 weapon equipment slots** và có thể trang bị, sử dụng hai weapon cùng lúc. Không thay thế cơ chế này bằng mô hình chỉ có một active weapon. |
| Weapon slot trống | Nếu một slot không có weapon, slot còn lại vẫn hoạt động bình thường. Nếu cả hai slot đều trống, Player sử dụng Unarmed Attack. |
| Đổi weapon | Tận dụng Inventory/Equipment flow hiện có để trang bị hoặc thay đổi weapon trong hai slot. Không tạo thêm hệ thống đổi weapon riêng nếu hệ thống hiện tại đã đáp ứng được. |

**Nguyên tắc combat:**

- Unarmed Attack vẫn là phương án fallback khi cả hai weapon slots trống; đây không phải weapon item cần nhặt hoặc trang bị. Việc Player bắt đầu với Starter Bow và Starter Sword trong Inventory không loại bỏ fallback này.
- Khi Player trang bị Bow hoặc Sword, đòn đánh tương ứng phải sử dụng đúng weapon và hành vi combat của weapon đó.
- Hai weapon slot phải hoạt động theo cơ chế dual-wield hiện tại. Cần giữ đúng cách game đang xác định thứ tự, input và hành vi tấn công của từng slot.
- Không tự ý thay đổi cơ chế dual-wield hoặc cách điều khiển combat hiện tại trong quá trình bổ sung weapon mới.

**Điểm cần xác nhận:** Cần đối chiếu implementation dual-wield hiện tại để xác định cách Unarmed Attack được kích hoạt khi một hoặc cả hai weapon slot trống, đồng thời bảo đảm không làm thay đổi input và combat flow đang hoạt động.

### 4.2. Weapon roster đề xuất

| Weapon | Phong cách | Chỉ số cần cân nhắc | Đặc điểm |
|---|---|---|---|
| Starter Bow | Ranged cân bằng | Damage, Attack Speed, Projectile Speed | Bắn tên cơ bản; dễ sử dụng, không có hiệu ứng phức tạp |
| Hunter Bow | Ranged nhanh | Damage vừa, Attack Speed cao | Bắn nhanh; phù hợp gây damage ổn định lên một mục tiêu |
| Longbow | Ranged mạnh | Damage cao, Attack Speed thấp | Tầm/độ chính xác tốt; khả năng xuyên mục tiêu chỉ thêm nếu combat hỗ trợ |
| Short Sword | Melee cân bằng | Damage, Attack Speed, Attack Range | Đòn chém nhanh theo cung nhỏ |
| Heavy Sword | Melee chậm, mạnh | Damage cao, Attack Speed thấp, Attack Range | Đòn đánh nặng; hiệu ứng stagger chỉ áp dụng nếu combat hiện tại hỗ trợ |

### 4.3. Chỉ số chung của weapon

- **Damage:** sát thương cơ bản mỗi đòn.
- **Attack Speed:** tốc độ thực hiện đòn đánh hoặc thời gian giữa hai đòn.
- **Attack Range:** tầm đánh, đặc biệt quan trọng với Sword.
- **Projectile Speed:** tốc độ mũi tên đối với Bow.
- **Critical Chance / Critical Damage:** chỉ sử dụng nếu combat/stat system hiện tại hỗ trợ ổn định.
- **Special Effect:** hiệu ứng riêng của một số weapon; không bắt buộc mọi weapon đều có hiệu ứng.

## 5. Equipment Expansion

Mục tiêu là tăng số lượng item có thể xuất hiện trong chest/reward và Trading Room. Mỗi slot cần có nhiều lựa chọn với trade-off rõ ràng; không nên để tất cả item chỉ là phiên bản tăng chỉ số của item trước.

### 5.1. Helmet

| Equipment | Chỉ số đề xuất | Hiệu ứng đặc biệt |
|---|---|---|
| Iron Helm | +Defense | Không có; lựa chọn phòng thủ cơ bản |
| Scout Hood | +Movement Speed nhỏ | Cơ động hơn nhưng Defense thấp hơn |
| Vampire Mask | +Max HP nhỏ | Hồi một lượng HP nhỏ khi tiêu diệt enemy; cần giới hạn để tránh snowball |
| Warden Visor | +Defense | Giảm nhẹ damage nhận từ projectile |

### 5.2. Armor

| Equipment | Chỉ số đề xuất | Hiệu ứng đặc biệt |
|---|---|---|
| Leather Armor | +HP nhỏ, +Defense nhỏ | Trang bị cân bằng đầu game |
| Knight Armor | +Defense lớn, giảm Movement Speed nhẹ | Phù hợp build chống chịu |
| Ember Armor | +Defense | Giảm nhẹ damage từ lửa nếu game phân loại damage theo nguyên tố |
| Thorn Armor | +HP | Phản lại một lượng damage nhỏ khi bị enemy melee đánh trúng |

### 5.3. Boots

| Equipment | Chỉ số đề xuất | Hiệu ứng đặc biệt |
|---|---|---|
| Traveler Boots | +Movement Speed | Lựa chọn cơ bản cho khả năng cơ động |
| Iron Boots | +Defense | Giảm knockback nếu game hiện có cơ chế knockback |
| Frost Boots | +Movement Speed | Có cơ hội nhỏ làm chậm enemy melee khi tiếp xúc; cần giới hạn tần suất |
| Swiftstep Boots | +Movement Speed | Sau một điều kiện di chuyển/né xác định, nhận buff tốc độ ngắn; chỉ triển khai nếu có trigger phù hợp |

### 5.4. Accessories

| Equipment | Chỉ số đề xuất | Hiệu ứng đặc biệt |
|---|---|---|
| Power Ring | +Attack Damage | Không có; lựa chọn tăng damage đơn giản |
| Lucky Charm | +Coin Gain nhỏ | Tăng nhẹ Coin nhận được; không tự động tăng tỷ lệ item hiếm |
| Warrior Pendant | +Max HP | Khi HP thấp, nhận Defense tạm thời với cooldown nội bộ |
| Hunter's Mark | +Critical Chance nhỏ | Có thể tăng damage lên mục tiêu còn đầy HP nếu combat hỗ trợ trạng thái này |
| Phoenix Charm | Không tăng chỉ số lớn | Một lần mỗi run, tránh bị hạ gục và giữ lại lượng HP nhỏ; chỉ triển khai nếu hệ thống revive hỗ trợ |

### 5.5. Rarity và nguyên tắc thiết kế item

| Rarity | Vai trò đề xuất | Nguyên tắc |
|---|---|---|
| Common | Trang bị nền tảng | Chủ yếu tăng 1–2 chỉ số, ít hoặc không có special effect |
| Uncommon | Lựa chọn có trade-off | Chỉ số tốt hơn hoặc có một hiệu ứng nhỏ |
| Rare | Build-defining ở mức vừa | Hiệu ứng dễ hiểu, kích hoạt ổn định |
| Epic | Trang bị hiếm | Hiệu ứng mạnh hơn hoặc kết hợp hai thuộc tính; tỷ lệ xuất hiện thấp |

**Khuyến nghị:** Chưa cần thêm Legendary nếu số lượng item và economy hiện tại còn ít. Trước tiên tạo đủ Common/Uncommon/Rare có công dụng rõ ràng, sau đó mới cân bằng rarity cao.

**Lưu ý phụ thuộc hệ thống:** Các hiệu ứng liên quan đến critical, elemental damage, knockback, stagger, revive, cooldown hoặc trigger né tránh chỉ nên đưa vào implementation nếu hệ thống hiện tại hỗ trợ hoặc được owner thống nhất mở rộng. Không nên ngầm coi các cơ chế này đã tồn tại.

## 6. Chest Reward & Drop Distribution

Reward cần tạo cảm giác clear room có giá trị nhưng không khiến Player nhận quá nhiều item đến mức Inventory đầy liên tục. Đề xuất giảm Health Potion và chuyển trọng tâm sang Equipment.

### 6.1. Phân bổ reward đề xuất ban đầu

Bảng dưới đây dùng **một reward roll có kết quả thuộc đúng một nhóm** làm đơn vị tính. Các tỷ lệ được chọn để tổng bằng 100%.

| Nhóm reward | Tỷ lệ khởi điểm | Ghi chú |
|---|---:|---|
| Equipment | 50% | Nhóm ưu tiên; cần chia trọng số giữa weapon và các equipment slot |
| Coin | 25% | Duy trì nguồn Coin để sử dụng tại Trading Room |
| Buff / Consumable khác | 20% | Bao gồm buff potion và utility item nếu hệ thống có |
| Health Potion | 5% | Giảm đáng kể nhưng không loại bỏ hoàn toàn nguồn hồi phục |
| **Tổng** | **100%** | Baseline để playtest, không phải balance cuối |

Nếu chest hiện tại có nhiều reward slot hoặc dùng nhiều bước random độc lập, cần quy đổi bảng này theo cách reward system đang hoạt động; không áp dụng trực tiếp các tỷ lệ trên như xác suất cho từng item mà chưa kiểm tra logic hiện tại.

### 6.2. Quy tắc reward

- Không để Health Potion là reward mặc định thường xuyên; chỉ xuất hiện với tần suất thấp hơn hoặc trong một số room phù hợp.
- Tăng cơ hội nhận Equipment nhưng tránh rơi liên tục item cùng slot hoặc item yếu hơn rõ rệt so với trang bị đang dùng.
- Có thể ưu tiên slot Player chưa có item hoặc item có chỉ số thấp, nhưng không đảm bảo Player luôn nhận được nâng cấp.
- Boss reward cần có giá trị kỳ vọng cao hơn chest của room thường.
- Có thể kết hợp một phần reward chắc chắn (ví dụ Coin) với một phần reward ngẫu nhiên (Equipment/Consumable).
- Theo dõi số item nhận được, số item bị bỏ, lượng potion tiêu thụ và lượng Coin tích lũy qua nhiều run để điều chỉnh.

## 7. Trading Room

Trading Room giải quyết việc Coin chưa có sink rõ ràng. Room này cho phép Player mua buff potion/equipment và bán item trong Inventory để đổi lấy Coin.

### 7.1. Luồng tương tác

1. Player đi vào Trading Room và tương tác với Merchant.
2. Merchant hiển thị hai khu vực hoặc tab: **Buy** và **Sell**.
3. **Buy:** hiển thị item, mô tả, rarity, chỉ số/hiệu ứng và giá mua.
4. **Sell:** hiển thị item trong Inventory, giá bán và yêu cầu xác nhận trước giao dịch.
5. Khi mua, hệ thống kiểm tra đủ Coin và khả năng chứa item; chỉ trừ Coin khi giao dịch hoàn tất thành công.
6. Khi bán, hệ thống chỉ cộng Coin khi item hợp lệ và thao tác hoàn tất. Không cho bán item đang equipped; Player cần unequip trước.

### 7.2. Danh mục hàng hóa và giá mua tham khảo

| Nhóm | Item mẫu | Giá mua tham khảo | Ghi chú |
|---|---|---:|---|
| Buff Potion | Attack Potion | 35 Coin | Tăng Attack Damage trong **10 giây** |
| Buff Potion | Defense Potion | 30 Coin | Giảm damage nhận vào trong **12 giây** |
| Buff Potion | Speed Potion | 30 Coin | Tăng Movement Speed trong **8 giây** |
| Buff Potion | Critical Potion | 40 Coin | Tăng Critical Chance trong **8 giây**, chỉ triển khai nếu stat này được hỗ trợ |
| Equipment | Common Equipment | 50–70 Coin | Giá tùy slot và chỉ số |
| Equipment | Uncommon Equipment | 80–110 Coin | Có thể có một hiệu ứng nhỏ |
| Equipment | Rare Equipment | 130–180 Coin | Stock hạn chế; không nhất thiết luôn xuất hiện |

**Lưu ý về buff potion:** Đây là consumable dùng trong run, không phải Player Skills. Thời lượng trong bảng là giá trị khởi điểm để playtest. Khi sử dụng, UI cần hiển thị icon buff và thời gian còn lại. Đề xuất không cộng dồn vô hạn cùng một loại buff; sử dụng lại cùng potion sẽ làm mới thời gian hiệu lực. Nếu project chưa có buff modifier/duration system, phần này thuộc Extension Scope và cần được đánh giá trước khi implementation. Không nên để mỗi potion tự dùng một quy tắc thời lượng khác nhau.

### 7.3. Quy tắc bán item

| Loại item | Giá bán đề xuất | Quy tắc |
|---|---:|---|
| Common | 20–30% giá mua tham chiếu | Giá thấp, hỗ trợ dọn Inventory |
| Uncommon | 30–35% giá mua tham chiếu | Giá bán tăng theo rarity |
| Rare | 35–40% giá mua tham chiếu | Không bán gần bằng giá mua để tránh vòng lặp mua-bán |
| Consumable | 10–20% giá mua | Giá thấp để tránh farm Coin bằng potion |
| Item đang equipped | Không cho bán | Yêu cầu unequip trước khi bán |

Giá bán thực tế cần được làm tròn theo đơn vị Coin mà game đang sử dụng. Với mọi item, **giá bán phải thấp hơn giá mua tương ứng**.

### 7.4. Quy tắc chống exploit và UX

- Giá mua luôn cao hơn giá bán của cùng item để tránh mua rồi bán lại kiếm lời.
- Không cho mua nếu không đủ Coin; hiển thị rõ số Coin còn thiếu.
- Không trừ Coin hoặc xóa item nếu giao dịch thất bại.
- Hiển thị tên, rarity, stat, effect và giá trước khi xác nhận.
- Có bước xác nhận khi bán item Rare trở lên.
- Nếu shop stock được random, tránh refresh miễn phí liên tục để reroll vô hạn. Cơ chế refresh là tùy chọn, không thuộc scope bắt buộc.
- Mỗi Floor phải có **đúng một Trading Room**; Trading Room không được trùng với Boss Room. Cần kiểm tra khả năng placement và xử lý trường hợp dungeon generation không thể đặt room theo cấu trúc hiện tại.

## 8. Kết nối các hệ thống thành gameplay loop

| Bước | Trải nghiệm đề xuất | Hệ thống liên quan |
|---|---|---|
| 1. Clear room | Đánh bại đội hình enemy có vai trò phối hợp | Enemy roster, AI, combat |
| 2. Receive reward | Nhận Coin và có cơ hội nhận Equipment | Chest reward, drop distribution |
| 3. Improve build | So sánh item mới với equipment đang dùng; giữ, trang bị hoặc để dành bán | Weapon, Equipment, Inventory |
| 4. Visit Trading Room | Mỗi Floor có một Trading Room; dùng Coin mua món còn thiếu/buff cho encounter tiếp theo và bán item dư | Trading Room, Economy |
| 5. Face floor boss | Đối đầu boss có hai phase và pattern riêng | Boss design, boss reward |
| 6. Continue | Bước sang floor có roster và theme khác | Floor content progression |

Vòng lặp này liên kết content, reward và economy: enemy tạo thử thách; reward cung cấp item/Coin; equipment tác động lên chỉ số và cách chiến đấu; Trading Room biến item dư thành Coin và Coin thành lựa chọn chuẩn bị.

## 9. Thứ tự triển khai đề xuất

| Giai đoạn | Công việc | Lý do / đầu ra |
|---|---|---|
| 1. Combat & content | Chốt thiết kế enemy/boss cho các floor còn thiếu; triển khai và kiểm tra telegraph, attack/recovery | Đảm bảo content mới chơi được và công bằng trước khi tăng số lượng |
| 2. Weapon foundation | Xác định weapon data/equip flow; gắn attack hiện tại với Bow; triển khai Sword | Giải quyết mâu thuẫn giữa arrow attack và weapon item |
| 3. Equipment pool | Thêm item theo slot, stat và effect; kiểm tra equip/unequip và stat application | Tăng lựa chọn build |
| 4. Reward rebalance | Điều chỉnh phân phối Health Potion, Equipment và Coin; kiểm tra chest/boss reward | Đưa item mới vào vòng lặp nhận thưởng |
| 5. Trading Room | Thêm Buy/Sell, giá, kiểm tra Inventory và Coin; bảo đảm mỗi Floor sinh đúng một Trading Room và không trùng Boss Room | Hoàn thiện Coin sink và xử lý item dư |
| 6. Balance pass | Chạy nhiều seed/run; ghi nhận drop, Coin, số item, thời lượng giao tranh và lỗi AI | Điều chỉnh xác suất/giá dựa trên kết quả thực tế |

Thứ tự trên là đề xuất phụ thuộc. Trước khi chia task implementation, cần đối chiếu API/module contract và owner hiện tại để xác định dependency, tránh tự giả định thay đổi kiến trúc.

## 10. Tiêu chí đánh giá sau triển khai

- Mỗi floor mới được bổ sung có 4–5 enemy thường với hành vi phân biệt và một boss gồm đúng hai phase.
- Mỗi đòn tấn công nguy hiểm của enemy/boss có tín hiệu báo trước và cửa sổ phản công hợp lý.
- Player bắt đầu với một Starter Bow và một Starter Sword chỉ số cơ bản thấp trong Inventory.
- Player có thể trang bị và sử dụng Bow, Sword trong hai weapon equipment slots theo cơ chế dual-wield hiện tại; có thể trang bị hai weapon cùng loại hoặc kết hợp Bow và Sword.
- Player có thể sử dụng **Unarmed Attack** khi cả hai weapon slots trống; đòn đánh tay không có animation, hitbox, damage và feedback rõ ràng.
- Khi một hoặc cả hai weapon slot trống, combat phải xử lý đúng trạng thái tương ứng; nếu cả hai slot đều trống, Player sử dụng Unarmed Attack thay vì tự động bắn tên.
- Equipment có item cho đủ Helmet, Armor, Boots và Accessories; stat/effect được áp dụng và hiển thị nhất quán.
- Chest reward có tỷ trọng Equipment cao hơn và Health Potion thấp hơn baseline hiện tại; đánh giá qua nhiều run.
- Mỗi Floor có đúng một Trading Room, không trùng Boss Room; Trading Room cho phép mua và bán, Coin và Inventory được cập nhật chính xác sau giao dịch thành công/thất bại.
- Buff Potion có thời lượng tính bằng giây, UI hiển thị hiệu ứng và thời gian còn lại; sử dụng lại cùng loại potion làm mới thời lượng thay vì cộng dồn vô hạn.
- Không thể kiếm Coin bằng cách mua rồi bán lại cùng item.
- Không bổ sung Player Skills hoặc Replayability feature trong phạm vi này.

## 11. Các quyết định đã thống nhất và điểm cần lưu ý trước implementation

| # | Nội dung | Quyết định hiện tại | Ghi chú / việc cần làm |
|---:|---|---|---|
| 1 | Số lượng Floor và roster | Giữ nguyên Floor hiện tại; bổ sung 2 Floor mới. Mỗi Floor mới có 4–5 enemy thường và 1 boss gồm 2 phase. | Floor hiện tại chưa có tên/chủ đề được nhóm thống nhất. Giữ nguyên content hiện có; nhóm sẽ thảo luận tên và chủ đề sau. Hai chủ đề Cursed Crypt và Infernal Depths là đề xuất cho Floor 2 và Floor 3. |
| 2 | Weapon khởi đầu | Player bắt đầu với một Starter Bow và một Starter Sword chỉ số cơ bản thấp trong Inventory. | Không bắt buộc tự động trang bị. Player có thể trang bị hai weapon vào hai slot hiện tại. Nếu cả hai slot trống, sử dụng Unarmed Attack; không tự động bắn tên khi không có Bow. |
| 3 | Dual-wield và weapon slots | Giữ nguyên 2 weapon equipment slots và cơ chế dual-wield hiện tại. Player có thể trang bị hai Bow, hai Sword hoặc kết hợp Bow và Sword. | Nếu một slot trống, slot còn lại vẫn hoạt động. Tận dụng Inventory/Equipment flow hiện tại, không tạo hệ thống đổi weapon riêng nếu không cần thiết. |
| 4 | Buff Potion duration | Potion có hiệu lực theo thời gian tính bằng giây. Giá trị khởi điểm: Attack 10 giây, Defense 12 giây, Speed 8 giây, Critical 8 giây. | UI hiển thị icon và thời gian còn lại. Dùng lại cùng loại potion làm mới thời lượng, không cộng dồn vô hạn. Các thời lượng là baseline để playtest. |
| 5 | Trading Room | Mỗi Floor có đúng một Trading Room; không đặt trùng với Boss Room. | Cần kiểm tra khả năng placement của dungeon generation và xác định cách xử lý nếu không thể tạo room theo cấu trúc hiện tại. |
| 6 | Bán Equipment đang equipped | Không cho bán item đang equipped; Player phải unequip trước. | UI cần thể hiện trạng thái equipped và lý do không thể bán. Giao dịch không được làm sai lệch Inventory/Equipment state. |
| 7 | Giá và drop rate | Các giá, xác suất và chỉ số trong proposal là baseline để playtest, chưa phải balance cuối cùng. | Nhóm sẽ cùng thảo luận và cân bằng sau khi có dữ liệu từ nhiều run, bao gồm Coin economy, tần suất drop, nâng cấp equipment và lượng potion tiêu thụ. |
| 8 | Special Effects cần mở rộng hệ thống | Giữ các ý tưởng trong proposal nhưng phân loại theo mức độ sẵn sàng; không mặc định tất cả đều triển khai ngay trong đợt này. | **Core Scope:** hiệu ứng dùng được với hệ thống hiện tại. **Extension Scope:** cần mở rộng/sửa combat, stat hoặc buff system và phải đánh giá dependency. **Future Consideration:** chưa cam kết triển khai, chờ nhóm đánh giá effort và mức độ cần thiết. |

### 11.1. Phân loại các Special Effects

| Nhóm | Hướng xử lý | Ví dụ tham khảo |
|---|---|---|
| Core Scope | Có thể triển khai nếu hệ thống hiện tại đã hỗ trợ trực tiếp. | Tăng Attack Damage, Max HP, Defense, Movement Speed. |
| Extension Scope | Giữ trong định hướng thiết kế nhưng cần đánh giá và có thể phải mở rộng/sửa hệ thống trước khi làm. | Critical, Elemental Damage, Knockback, Stagger, Cooldown, buff modifier/duration nếu chưa có. |
| Future Consideration | Chưa cam kết trong đợt này; chỉ đưa vào implementation sau khi nhóm xác nhận tính cần thiết, effort và dependency. | Revive, Dodge Trigger và các hiệu ứng phức tạp khác. |

Việc phân loại trên là định hướng ban đầu, không khẳng định project hiện đã hỗ trợ các cơ chế được liệt kê. Owner của combat, stat, equipment và module liên quan cần xác nhận khả năng hỗ trợ, dependency và phạm vi thay đổi trước khi tạo implementation task.

## 12. Kết luận

Gói mở rộng nên được xem là một deliverable liên kết gồm ba trụ cột:

1. **Enemy/Boss content riêng theo floor:** tạo encounter có vai trò và pattern khác nhau, đồng thời bảo đảm telegraph và recovery công bằng.
2. **Weapon và Equipment:** tạo lựa chọn build thông qua Bow, Sword và equipment theo từng slot.
3. **Reward và Trading Room:** tạo vòng lặp kinh tế có ý nghĩa, trong đó Coin có nguồn nhận và nơi tiêu rõ ràng.

Không nên triển khai thêm nhiều item trước khi xác định cách Bow/Sword hoạt động và cách equipment tác động lên Player Stats. Trading Room cũng chỉ hữu ích khi Coin drop, giá mua và giá bán được cân bằng cùng nhau. Các hiệu ứng cần mở rộng hệ thống phải được đánh giá dependency và phân loại Core Scope, Extension Scope hoặc Future Consideration trước khi giao implementation.

**Giới hạn phạm vi:** Player Skills và Replayability được giữ ngoài phạm vi theo yêu cầu hiện tại.
