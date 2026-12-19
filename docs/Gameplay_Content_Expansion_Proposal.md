# GAMEPLAY CONTENT & PROGRESSION EXPANSION

**Project:** Procedural Dungeon SE2026.02.2  
**Loại tài liệu:** Gameplay Proposal  
**Phạm vi:** Content Expansion trên cấu trúc 3 Floor hiện có. Không bổ sung Player Skills; bảo toàn Replay hiện có.

> Đề xuất Core hiện tại tập trung vào reward rebalance và một nhóm equipment nhỏ; enemy/boss mới cho Floor 2–3 và Trading Room được tách thành task/giai đoạn riêng. Các chỉ số, giá và tỷ lệ trong tài liệu là đề xuất để thảo luận/playtest, không phải quyết định đã được phê duyệt hoặc balance cuối cùng.

---

## 1. Mục tiêu và phạm vi

Tài liệu đề xuất một gói mở rộng gameplay nhằm tăng độ đa dạng nội dung trong một run, tạo thêm lựa chọn trang bị và thiết lập vòng lặp sử dụng Coin. Mục tiêu không đơn thuần là tăng độ khó bằng cách tăng HP hoặc damage, mà là tạo ra những kiểu tương tác và quyết định chiến đấu khác nhau.

### 1.1. Phạm vi được yêu cầu

- Giữ nguyên cấu trúc **3 Floor hiện có**. Không thêm Floor mới; làm cho Floor 2 và Floor 3 có enemy roster và boss riêng, khác với Floor 1 và khác nhau giữa hai Floor.
- Tên và chủ đề của Floor hiện tại chưa được nhóm thống nhất; tạm thời giữ nguyên content và để việc đặt tên/chốt chủ đề ở trạng thái cần thảo luận.
- Chuẩn hóa Bow thành weapon tương ứng với arrow attack hiện tại. Starter Sword là đề xuất có điều kiện, chỉ đưa vào Core sau khi combat owner xác nhận behavior và slot compatibility.
- Mở rộng equipment thuộc bốn slot: **Helmet, Armor, Boots và Accessories**. Mỗi item cần có chỉ số và/hoặc hiệu ứng riêng.
- Điều chỉnh reward roll bổ sung từ Chest/Room theo bảng tỷ lệ đề xuất; giữ nguyên Coin reward cơ bản 1–3 Coin khi clear Enemy Room.
- Trading Room được giữ làm task/giai đoạn riêng, không nằm trong Core hiện tại; Sell và buff potion chỉ triển khai sau khi xác nhận economy, Inventory và Replay dependencies.
- Không bổ sung Player Skills. Không xây dựng lại Replay; mọi thay đổi gameplay phải tương thích với Replay đang hoạt động.

### 1.2. Ngoài phạm vi

- Không thiết kế active skill, skill tree hoặc hệ thống năng lượng cho Player.
- Không triển khai Endless Mode, Daily Challenge, Achievement, Curse/Blessing hoặc meta-progression.
- Không yêu cầu làm lại toàn bộ dungeon generation; chỉ bổ sung room type và content cần thiết theo kiến trúc hiện tại.
- Không tự ý thay đổi API/module contract đã thống nhất. Các thay đổi cần được trao đổi với owner liên quan trước khi implementation.

### 1.3. Phân loại phạm vi implementation

Để tránh mặc định rằng mọi ý tưởng trong proposal đều có thể triển khai ngay, các hạng mục được chia thành ba nhóm:

- **Core:** Điều chỉnh drop rate theo từng nguồn và bổ sung một nhóm equipment nhỏ, ưu tiên item sử dụng stat đã được hệ thống hiện tại hỗ trợ (Max HP và attack-related stats). Giữ nguyên hành vi combat và economy cơ bản đang hoạt động.
- **Extension Scope / task triển khai riêng:** Enemy/boss mới cho Floor 2 và Floor 3; Trading Room; các thay đổi cần mở rộng hệ thống hoặc có dependency lớn. Các hạng mục này cần được estimate, review và giao thành task riêng, không mặc định nằm trong Core của đợt này.
- **Future Consideration:** Dual-wield thực sự, Critical, Elemental Damage, Knockback, Stagger, Revive và Dodge Trigger. Chưa cam kết triển khai trong đợt này.

Trong tài liệu này, thuật ngữ chính thức cho phạm vi cốt lõi của đợt mở rộng hiện tại là **Core**.

Việc phân loại cụ thể từng special effect cần được xác nhận cùng owner của combat, stat, equipment và các module liên quan trước khi tách implementation task.

## 2. Định hướng thiết kế tổng thể

| Vấn đề hiện tại | Định hướng đề xuất | Kết quả mong muốn |
|---|---|---|
| Ba Floor hiện có dùng chung enemy/boss | Tạo roster và boss riêng cho Floor 2 và Floor 3; không tăng tổng số Floor | Người chơi nhận biết tiến trình qua enemy và cách chiến đấu |
| Reward ít, Health Potion xuất hiện nhiều | Chuyển trọng tâm reward sang Equipment; giữ potion ở vai trò hỗ trợ | Clear room tạo cảm giác tiến triển và có lựa chọn build |
| Player có arrow attack nhưng chưa có weapon item tương ứng | Đưa Bow thành weapon tương ứng với arrow attack; không giả định rằng hai weapon slots tạo ra dual-wield combat | Thống nhất weapon data với hành vi combat thực tế |
| Có Coin nhưng thiếu nơi tiêu | Trading Room hỗ trợ mua và bán item | Coin trở thành tài nguyên có mục đích sử dụng |
| Equipment ít, thiếu hiệu ứng riêng | Tăng roster theo slot, tạo trade-off giữa các item | Người chơi có lý do cân nhắc thay trang bị |

## 3. Enemy & Boss Expansion

Game hiện đã có **3 Floor**. Cả ba Floor hiện dùng chung roster gồm 5 loại enemy và một boss hai phase. Proposal này **không thêm Floor**: giữ cấu trúc và Floor 1 hiện tại, thay vào đó xây dựng roster/boss riêng cho Floor 2 (Cursed Crypt) và Floor 3 (Infernal Depths). Mỗi roster mới đề xuất có 5 enemy thường và một boss gồm đúng 2 phase.

**Nguyên tắc roster:** Enemy trong cùng một floor cần có vai trò khác nhau (melee, ranged, support, control, durable/disruptor). Không cần đưa tất cả vai trò vào mọi encounter; nên phối hợp khoảng 2–3 vai trò để tạo tình huống chiến đấu dễ đọc và có cách counter.

### 3.1. Floor 2 — Cursed Crypt

**Chủ đề:** Hầm mộ bị nguyền rủa, undead và phép thuật làm suy yếu. Nhịp chiến đấu tập trung vào kiểm soát vị trí và xử lý mục tiêu ưu tiên.

| Enemy | Vai trò | Đòn đánh / hiệu ứng | Cách counter |
|---|---|---|---|
| Crypt Guard | Melee / frontline | Tiến chậm, vung kiếm theo cung phía trước; có đòn nặng với thời gian wind-up dài hơn | Né ngang khi có telegraph; phản công trong recovery |
| Bone Archer | Ranged | Bắn một mũi tên; đôi lúc bắn loạt 3 mũi theo hình quạt | Áp sát hoặc dùng vật cản; tránh đứng lâu trên đường bắn |
| Grave Crawler | Fast melee / flanker | Di chuyển nhanh và lao một đoạn ngắn; damage mỗi đòn thấp nhưng gây áp lực vị trí | Giữ khoảng cách, đón đầu hoặc né sang bên; tránh để nhiều Crawler kẹp hai phía |
| Grave Witch | Support / control | Tạo vùng nguyền rủa làm chậm Player trong thời gian ngắn | Ưu tiên xử lý; vùng ảnh hưởng phải hiển thị rõ và có thời gian thoát |
| Revenant | Durable / disruptor | Ý tưởng enemy có cơ chế hồi sinh một lần khi gần hết HP | **Future Consideration**: không đưa vào Core; chỉ triển khai nếu nhóm thống nhất mở rộng hệ thống revive |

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

Player hiện có hai weapon equipment slots nhưng hai slot này chỉ đóng góp stat; chúng **không tạo thành hệ thống dual-wield combat**. Combat hiện tại thực hiện một kiểu tấn công và bắn một loại arrow. Bow chiếm/reserve cả hai weapon slots, vì vậy không thể trang bị hai Bow hoặc kết hợp Bow + Sword. Proposal không được mô tả các trường hợp đó như tính năng đang có.

### 4.1. Hướng thiết kế tương thích với implementation hiện tại

| Tình huống | Định hướng |
|---|---|
| Bow | Là weapon gắn với hành vi bắn arrow hiện tại. Bow chiếm cả hai weapon slots theo quy tắc equipment hiện hành. |
| Sword | Có thể được bổ sung như item/equipment chỉ khi combat owner xác nhận được hành vi tấn công tương ứng và cách tích hợp không giả định dual-wield. |
| Hai weapon slots | Tiếp tục là hai slot theo contract hiện tại; không đồng nghĩa Player thực hiện hai đòn đánh hoặc dùng hai weapon cùng lúc. |
| Bow + Sword / hai Bow | Không hỗ trợ trong thiết kế Core hiện tại vì Bow reserve cả hai slot. |
| Không equip Bow | Player vẫn giữ hành vi bắn arrow mặc định hiện tại; không yêu cầu Starter Bow mới có thể tấn công. Không bổ sung cơ chế Unarmed Attack mới. |

**Nguyên tắc:** Không thay đổi cách combat đang chọn và thực hiện attack chỉ để khớp với ý tưởng dual-wield. Nếu nhóm muốn dual-wield thực sự hoặc cho phép Bow + Sword, đó là một thay đổi thiết kế/kiến trúc riêng, cần đánh giá API, input, combat flow và Replay trước khi đưa vào scope.

### 4.2. Weapon roster đề xuất

| Weapon | Trạng thái / phong cách | Chỉ số cần cân nhắc | Ghi chú |
|---|---|---|---|
| Starter Bow | Item Bow khởi đầu (nếu được cấp trong loadout) | Các attack stats đã được Core hỗ trợ | Không phải điều kiện để Player có thể tấn công; hành vi bắn arrow mặc định vẫn hoạt động khi chưa equip Bow. |
| Hunter Bow | Ranged nhanh | Damage/attack stats được hỗ trợ | Chỉ là biến thể Bow; không giả định có nhiều loại arrow cùng lúc. |
| Longbow | Ranged mạnh | Damage/attack stats được hỗ trợ | Không thêm xuyên mục tiêu nếu combat chưa hỗ trợ. |
| Starter Sword | Melee khởi đầu đề xuất | Chỉ số attack được Core hỗ trợ | Chưa có trong weapon table hiện tại; cần chốt behavior attack trước khi xem là Core. |
| Short Sword | Melee cân bằng | Damage/attack stats được hỗ trợ | Cần combat implementation riêng cho melee. |
| Heavy Sword | Melee chậm, mạnh | Damage/attack stats được hỗ trợ | Stagger là Future/Extension, không mặc định có sẵn. |

### 4.3. Chỉ số weapon

- **Damage / Attack stats:** Chỉ dùng các thuộc tính đã được Core equipment/combat hỗ trợ.
- **Attack Range / Projectile Speed:** Chỉ đưa vào nếu combat owner xác nhận có thuộc tính và đường xử lý tương ứng.
- **Critical Chance / Critical Damage:** Future Consideration hoặc Extension; không đưa vào Core mặc định.
- **Special Effect:** Không bắt buộc. Mỗi hiệu ứng cần có dependency và owner xác nhận trước khi implementation.

## 5. Equipment Expansion

Mục tiêu là mở rộng lựa chọn equipment nhưng phải bám theo stat contract thực tế. Core equipment hiện hỗ trợ Max Health và attack-related stats; Defense và Movement Speed chưa được Core equipment hỗ trợ. Boots trong Core chỉ dùng Max HP theo các giá trị đề xuất cần playtest. Vì vậy, item dùng Defense/Movement Speed không được xếp vào Core cho tới khi stat owner xác nhận và mở rộng contract.

### 5.1. Helmet

| Equipment | Chỉ số đề xuất | Hiệu ứng đặc biệt |
|---|---|---|
| Iron Helm | +20 Max HP (item hiện có) | Đã tồn tại; không tạo item trùng tên với stat khác |
| Scout Hood | +Max HP hoặc attack stat được hỗ trợ | Phương án Core; không dùng Movement Speed khi stat chưa hỗ trợ |
| Vampire Mask | Extension Scope | Heal-on-kill cần cơ chế combat/recovery chưa được xác nhận trong Core; hoãn triển khai |
| Warden Visor | +Max HP hoặc attack stat được hỗ trợ | Giảm damage projectile cần Defense/damage-type support; để Extension |

### 5.2. Armor

| Equipment | Chỉ số đề xuất | Hiệu ứng đặc biệt |
|---|---|---|
| Leather Armor | +Max HP | Phương án Core; Defense là Extension nếu stat chưa được hỗ trợ |
| Knight Armor | +Max HP hoặc attack stat được hỗ trợ | Defense và Movement Speed cần mở rộng stat system trước |
| Ember Armor | Chưa chốt stat Core | Elemental Damage/Resistance là Future Consideration hoặc Extension |
| Thorn Armor | +Max HP | Phản damage cần combat trigger; để Extension/Future |

### 5.3. Boots

| Equipment | Chỉ số đề xuất | Hiệu ứng đặc biệt |
|---|---|---|
| Traveler Boots | +10 Max HP (đề xuất ban đầu) | Dùng stat hiện có; giá trị cần playtest |
| Iron Boots | +15 Max HP (đề xuất ban đầu) | Dùng stat hiện có; giá trị cần playtest |
| Frost Boots | +20 Max HP (đề xuất ban đầu) | Dùng stat hiện có; giá trị cần playtest |
| Swiftstep Boots | Chưa đưa vào Core | Movement Speed/Dodge Trigger cần mở rộng stat/combat; để Extension hoặc Future |

### 5.4. Accessories

| Equipment | Chỉ số đề xuất | Hiệu ứng đặc biệt |
|---|---|---|
| Power Ring | +Attack Damage | Không có; lựa chọn tăng damage đơn giản |
| Lucky Charm | Extension Scope | Coin Gain cần modifier riêng chưa được xác nhận trong Core; hoãn triển khai |
| Warrior Pendant | +Max HP | Defense tạm thời/cooldown cần hệ thống modifier và trigger; để Extension |
| Hunter's Mark | Chưa có stat Core phù hợp được xác nhận | Critical là Future Consideration/Extension |
| Phoenix Charm | Không tăng chỉ số lớn | Revive là Future Consideration; không đưa vào Core |

### 5.5. Rarity và nguyên tắc thiết kế item

| Rarity | Vai trò đề xuất | Nguyên tắc |
|---|---|---|
| Common | Trang bị nền tảng | Chủ yếu tăng 1–2 chỉ số, ít hoặc không có special effect |
| Uncommon | Lựa chọn có trade-off | Chỉ số tốt hơn hoặc có một hiệu ứng nhỏ |
| Rare | Build-defining ở mức vừa | Hiệu ứng dễ hiểu, kích hoạt ổn định |
| Epic | Trang bị hiếm | Hiệu ứng mạnh hơn hoặc kết hợp hai thuộc tính; tỷ lệ xuất hiện thấp |

**Khuyến nghị:** Chưa cần thêm Legendary nếu số lượng item và economy hiện tại còn ít. Trước tiên tạo đủ Common/Uncommon/Rare có công dụng rõ ràng, sau đó mới cân bằng rarity cao.

**Lưu ý phụ thuộc hệ thống:** Các hiệu ứng liên quan đến critical, elemental damage, knockback, stagger, revive, cooldown hoặc trigger né tránh chỉ nên đưa vào implementation nếu hệ thống hiện tại hỗ trợ hoặc được owner thống nhất mở rộng. Không nên ngầm coi các cơ chế này đã tồn tại.

## 6. Reward & Drop Distribution

Reward cần tạo cảm giác clear room có giá trị nhưng không khiến Player nhận quá nhiều item đến mức Inventory đầy liên tục. Giữ nguyên khoản thưởng cơ bản **1–3 Coin khi clear Enemy Room**; việc điều chỉnh bảng dưới đây không được làm giảm khoản Coin này.

Bảng tỷ lệ dưới đây chỉ áp dụng cho **một reward roll bổ sung từ Chest/Room**, không thay thế Coin reward cơ bản và không áp dụng cho enemy drop hoặc boss reward. Enemy drop, chest/room reward và boss reward phải được theo dõi như các nguồn riêng biệt.

### 6.1. Phân bổ reward roll bổ sung đề xuất

Bảng dưới đây dùng **một reward roll bổ sung từ Chest/Room**, với kết quả thuộc đúng một nhóm, làm đơn vị tính. Các tỷ lệ tổng bằng 100%. Bảng này không thay thế Coin reward cơ bản 1–3 Coin từ Enemy Room.

| Nhóm reward | Tỷ lệ khởi điểm | Ghi chú |
|---|---:|---|
| Coin | 50% | Coin bổ sung từ reward roll; cộng thêm, không thay thế Coin clear-room cơ bản |
| Equipment | 25% | Chia trọng số giữa weapon và các equipment slot |
| Buff / Consumable | 20% | Chỉ dùng buff/consumable đã có hoặc được xác nhận hỗ trợ; không tự tạo hệ thống buff mới |
| Health Potion | 5% | Giữ nguồn hồi phục ở tỷ lệ thấp |
| **Tổng** | **100%** | Baseline để playtest, không phải balance cuối |

Nếu Chest/Room hiện tại có nhiều reward slot hoặc dùng nhiều bước random độc lập, cần quy đổi bảng theo logic hiện tại. Tỷ lệ enemy drop và boss reward phải được điều chỉnh/đánh giá riêng; không được hiểu bảng này là drop table dùng chung cho enemy, chest và boss.

### 6.2. Quy tắc reward

- Không để Health Potion là reward mặc định thường xuyên; chỉ xuất hiện với tần suất thấp hơn hoặc trong một số room phù hợp.
- Tăng cơ hội nhận Equipment nhưng tránh rơi liên tục item cùng slot hoặc item yếu hơn rõ rệt so với trang bị đang dùng.
- Có thể ưu tiên slot Player chưa có item hoặc item có chỉ số thấp, nhưng không đảm bảo Player luôn nhận được nâng cấp.
- Boss reward cần có giá trị kỳ vọng cao hơn chest của room thường.
- Coin reward cơ bản 1–3 Coin khi clear Enemy Room phải được giữ nguyên; reward roll bổ sung từ Chest/Room được cộng thêm theo bảng tỷ lệ ở mục 6.1.
- Theo dõi riêng số lần roll và kết quả theo từng nguồn (enemy, chest/room, boss), số item nhận/bỏ, lượng potion tiêu thụ và Coin tích lũy qua nhiều run.

## 7. Trading Room

Trading Room nhằm tạo Coin sink, nhưng giá phải được cân đối với nguồn thu thực tế. Theo review code hiện tại, enemy room cho khoảng 1–3 Coin; ước tính khoảng 36 Coin cho cả run ba Floor nếu clear toàn bộ, chưa tính barrel/chest. Vì vậy, mức giá Common Equipment 50 Coin trở lên trong bản cũ chưa khả thi với nguồn thu này.

**Phạm vi đề xuất theo giai đoạn:** ưu tiên một shop đơn giản, stock xác định theo seed và giao dịch Buy-only nếu thời gian hạn chế. Sell flow, buff có duration và shop phức tạp chỉ đưa vào sau khi xác nhận dependency với Inventory, buff system và Replay. Không bắt buộc một Trading Room mỗi Floor nếu dungeon placement hiện tại không bảo đảm điều kiện này; trước hết đánh giá phương án đổi type của một room hiện có để giữ tương thích seed map.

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
| Equipment | Common Equipment | **Chưa chốt** | Phải thấp hơn hoặc phù hợp với Coin mà Player có thể tích lũy trước shop; không giữ mặc định mức 50–70 Coin |
| Equipment | Uncommon Equipment | **Chưa chốt** | Chỉ chốt sau khi playtest economy |
| Equipment | Rare Equipment | **Chưa chốt** | Stock hạn chế; chỉ chốt sau khi playtest economy |
| Buff Potion | Attack Potion | **Chưa chốt** | Cần buff modifier/duration system và giá phù hợp với nguồn Coin |
| Buff Potion | Defense/Speed/Critical Potion | **Chưa chốt** | Defense, Movement Speed, Critical và duration có dependency; không mặc định thuộc Core |

**Lưu ý về buff potion:** Đây là consumable dùng trong run, không phải Player Skills. Buff duration/modifier là Extension nếu hệ thống hiện tại chưa hỗ trợ. Khi triển khai, phải dùng tick/time model tương thích Replay; không dùng countdown phụ thuộc frame hoặc thời gian thực không được ghi nhận. Thời lượng và giá chỉ được chốt sau khi owner xác nhận contract và có kết quả playtest.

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
- Trading Room nên được tạo bằng cách đổi type của một room hiện có nếu phù hợp, nhằm giữ nguyên seed map. Chỉ yêu cầu số lượng cố định mỗi Floor sau khi dungeon generation owner xác nhận placement không phá vỡ map/seed compatibility.

## 8. Kết nối các hệ thống thành gameplay loop

| Bước | Trải nghiệm đề xuất | Hệ thống liên quan |
|---|---|---|
| 1. Clear room | Đánh bại đội hình enemy có vai trò phối hợp | Enemy roster, AI, combat |
| 2. Receive reward | Nhận Coin và có cơ hội nhận Equipment | Chest reward, drop distribution |
| 3. Improve build | So sánh item mới với equipment đang dùng; giữ, trang bị hoặc để dành bán | Weapon, Equipment, Inventory |
| 4. Visit Trading Room | Nếu map có Trading Room, dùng Coin mua món phù hợp; Sell chỉ có nếu được triển khai trong task riêng | Trading Room, Economy |
| 5. Face floor boss | Đối đầu boss có hai phase và pattern riêng | Boss design, boss reward |
| 6. Continue | Bước sang floor có roster và theme khác | Floor content progression |

Vòng lặp này liên kết content, reward và economy: enemy tạo thử thách; reward cung cấp item/Coin; equipment tác động lên chỉ số và cách chiến đấu; Trading Room biến item dư thành Coin và Coin thành lựa chọn chuẩn bị.

## 9. Replay Compatibility & Determinism

Replay hiện là tính năng đang hoạt động và phải tiếp tục hoạt động sau gameplay expansion. Đây là yêu cầu tương thích/bảo toàn, không phải đề xuất xây dựng Replayability mới.

- Mọi thao tác mua/bán (nếu Sell được triển khai) phải được ghi nhận như action trong replay log; replay phải tái tạo đúng thay đổi Coin và Inventory.
- Buff có duration phải tick theo mô hình thời gian/tick được Replay hỗ trợ; không dựa vào timer không deterministic.
- Shop inventory/stock phải được tạo từ run seed hoặc được lưu/ghi nhận theo cơ chế replay hiện có; cùng seed và cùng action sequence phải cho cùng kết quả.
- Các thay đổi ảnh hưởng đến dữ liệu replay phải được đánh giá cùng Run Management owner. Khi thay đổi replay/gameplay data format hoặc semantics, tăng `GAMEPLAY_VERSION` theo contract hiện hành.
- Không được merge shop, buff hoặc reward randomization nếu làm replay của cùng run cho kết quả khác.

## 10. Thứ tự triển khai đề xuất

| Giai đoạn | Công việc | Lý do / đầu ra |
|---|---|---|
| 1. Audit current systems | Xác nhận stat/equipment, enemy drop, chest/room reward, Coin reward cơ bản và Replay contract | Không xây dựng trên giả định sai về implementation |
| 2. Core — Reward | Điều chỉnh reward roll bổ sung từ Chest/Room theo tỷ lệ 50/25/20/5; giữ nguyên 1–3 Coin khi clear Enemy Room | Cải thiện phân phối reward mà không làm giảm Coin cơ bản |
| 3. Core — Equipment | Bổ sung một nhóm equipment nhỏ dùng Max HP/attack stats đã hỗ trợ; Lucky Charm và Vampire Mask để Extension | Mở rộng lựa chọn build mà không tự ý thay stat contract |
| 4. Verification & balance | Chạy nhiều seed/run; kiểm tra drop theo từng nguồn, Coin, Inventory và Replay | Xác nhận tỷ lệ và chỉ số bằng dữ liệu thực tế |
| 5. Separate follow-up tasks | Enemy/boss mới cho Floor 2–3, Trading Room và các cơ chế cần mở rộng hệ thống | Estimate/review riêng, tránh mặc định nằm trong Core hiện tại |

Thứ tự trên là đề xuất phụ thuộc. Trước khi chia task implementation, cần đối chiếu API/module contract và owner hiện tại để xác định dependency, tránh tự giả định thay đổi kiến trúc.

## 11. Tiêu chí đánh giá sau triển khai

- Game vẫn có đúng 3 Floor; Floor 2 và Floor 3 có enemy roster riêng và boss riêng gồm đúng hai phase, không dùng chung toàn bộ roster/boss với Floor 1 hoặc với nhau.
- Mỗi đòn tấn công nguy hiểm của enemy/boss có tín hiệu báo trước và cửa sổ phản công hợp lý.
- Bow/weapon data không làm thay đổi quy tắc hiện tại: Bow reserve cả hai weapon slots và combat không được giả định dual-wield.
- Không mô tả Bow + Sword hoặc hai Bow là tình huống được hỗ trợ. Starter Sword chỉ được xem xét trong task riêng sau khi combat owner xác nhận behavior và acceptance criteria riêng.
- Khi chưa equip Bow, Player vẫn tấn công bằng hành vi bắn arrow mặc định hiện tại; Starter Bow không phải điều kiện bắt buộc để tấn công.
- Equipment Core chỉ sử dụng stat hiện được hỗ trợ (Max HP và attack-related stats); Defense/Movement Speed và special effects phụ thuộc hệ thống phải được tách thành Extension và có owner xác nhận.
- Reward roll bổ sung từ Chest/Room dùng tỷ lệ đề xuất 50% Coin / 25% Equipment / 20% Buff hoặc Consumable / 5% Health Potion; khoản Coin cơ bản 1–3 Coin khi clear Enemy Room được giữ nguyên. Đánh giá kết quả qua nhiều run.
- Nếu Trading Room được triển khai trong task riêng, shop stock phải deterministic theo seed; Buy/Sell (nếu có) cập nhật Coin và Inventory nguyên tử, xử lý đúng cả thành công và thất bại. Không bắt buộc đúng một Trading Room mỗi Floor trước khi dungeon generation owner xác nhận placement.
- Nếu buff duration được triển khai, thời gian phải tương thích Replay/tick model và UI hiển thị trạng thái hiệu lực; không dùng timer không deterministic.
- Nếu Sell được triển khai, giá bán thấp hơn giá mua tương ứng và không thể kiếm Coin bằng vòng lặp mua-bán.
- Replay hiện có tái tạo đúng shop stock, giao dịch, Coin, Inventory, reward và buff state cho cùng seed/action sequence; tăng `GAMEPLAY_VERSION` khi thay đổi semantics/data cần thiết.
- Không bổ sung Player Skills hoặc xây dựng lại Replay; phải bảo toàn Replay hiện có.

## 12. Quyết định hiện tại, đề xuất và điểm cần xác nhận

Bảng này phân biệt trạng thái implementation với đề xuất thiết kế. Nội dung chưa được nhóm xác nhận không được gọi là “đã thống nhất”.

| # | Nội dung | Trạng thái / định hướng | Việc cần xác nhận |
|---:|---|---|---|
| 1 | Số lượng Floor | **Hiện trạng:** game có 3 Floor. Proposal giữ nguyên cấu trúc này; tập trung làm roster/boss riêng cho Floor 2 và Floor 3. | Xác nhận chủ đề và roster cuối cùng với nhóm. |
| 2 | Weapon slots | **Hiện trạng:** hai slot chỉ đóng góp stat; không có dual-wield combat. Bow reserve cả hai slot; không thể Bow + Sword hoặc hai Bow. | Combat owner xác nhận behavior cần thiết nếu muốn thêm Sword hoặc thay đổi combat. |
| 3 | Starter Sword | **Chưa được định nghĩa đầy đủ:** chưa có trong weapon table hiện tại. | Chốt behavior melee, slot compatibility và input trước khi đưa vào Core. |
| 4 | Equipment stats | **Hiện trạng:** Core hỗ trợ Max HP và attack stats; Defense/Movement Speed chưa được Core equipment hỗ trợ. | Owner stat/equipment xác nhận extension contract và effort nếu muốn các stat này. |
| 5 | Iron Helm | **Hiện trạng:** item đã tồn tại với +20 Max HP. | Không tạo item trùng tên với stat/behavior khác; nếu đổi phải ghi migration/compatibility. |
| 6 | Economy | **Hiện trạng theo review:** enemy room cho khoảng 1–3 Coin; ước tính khoảng 36 Coin qua ba Floor nếu clear hết, chưa tính barrel/chest. Giá Common Equipment 50+ Coin chưa phù hợp làm baseline. | Đo tổng Coin thực tế từ mọi nguồn rồi mới chốt giá. |
| 7 | Drop distribution | **Đề xuất:** reward roll bổ sung từ Chest/Room là 50% Coin / 25% Equipment / 20% Buff hoặc Consumable / 5% Health Potion. Giữ nguyên 1–3 Coin khi clear Enemy Room. | Tách enemy, chest/room và boss drop; xác nhận sample size và cách roll trước khi chốt tỷ lệ. |
| 8 | Revenant / Revive | **Future Consideration:** revive chưa thuộc Core. | Chỉ triển khai sau khi nhóm đồng ý mở rộng hệ thống revive. |
| 9 | Buff duration | **Extension nếu chưa có tick/modifier system phù hợp.** | Owner xác nhận mô hình tick/time và cách ghi nhận trong Replay. |
| 10 | Epic price | **Chưa được định nghĩa trong bảng giá cũ.** | Chỉ chốt sau khi economy và shop scope được xác nhận. |
| 11 | Replay | **Hiện trạng:** Replay đang hoạt động và là yêu cầu phải bảo toàn, không phải feature mới trong proposal. | Giao dịch phải được log; shop stock seed-based; buff tick-based; tăng `GAMEPLAY_VERSION` khi cần. |
| 12 | Trading Room | **Đề xuất, chưa phải quyết định đã chốt:** có thể đổi type của room hiện có để giữ seed map. Phiên bản đầu có thể Buy-only. | Dungeon generation owner xác nhận placement; Run Management owner xác nhận replay behavior. |

### 12.1. Phân loại các Special Effects

| Nhóm | Hướng xử lý | Ví dụ tham khảo |
|---|---|---|
| Core Scope | Có thể triển khai nếu hệ thống hiện tại đã hỗ trợ trực tiếp. | Tăng Max HP và attack stats hiện được Core hỗ trợ. |
| Extension Scope | Cần đánh giá và mở rộng/sửa hệ thống trước khi làm. | Defense, Movement Speed, Critical, Elemental Damage, Knockback, Stagger, Cooldown, buff modifier/duration nếu chưa có. |
| Future Consideration | Chưa cam kết trong đợt này; chỉ đưa vào implementation sau khi nhóm xác nhận tính cần thiết, effort và dependency. | Dual-wield combat, Revive, Dodge Trigger và các hiệu ứng phức tạp khác. |

Việc phân loại trên là định hướng ban đầu, không khẳng định project hiện đã hỗ trợ các cơ chế được liệt kê. Owner của combat, stat, equipment và module liên quan cần xác nhận khả năng hỗ trợ, dependency và phạm vi thay đổi trước khi tạo implementation task.

## 13. Kết luận

Core của đợt mở rộng hiện tại tập trung vào hai phần: reward rebalance và một nhóm equipment nhỏ sử dụng stat sẵn có. Các hạng mục enemy/boss mới cho Floor 2–3, Trading Room và cơ chế cần mở rộng hệ thống được tách thành task/giai đoạn riêng. Không gọi phạm vi này là “Core MVP”; thuật ngữ sử dụng là **Core**.

Các hạng mục mở rộng dài hạn vẫn có thể được xem xét trên cấu trúc 3 Floor hiện có:

1. **Enemy/Boss content riêng theo floor:** tạo encounter có vai trò và pattern khác nhau, đồng thời bảo đảm telegraph và recovery công bằng.
2. **Weapon và Equipment:** tạo lựa chọn build thông qua Bow, Sword và equipment theo từng slot.
3. **Reward và Trading Room:** tạo vòng lặp kinh tế có ý nghĩa, trong đó Coin có nguồn nhận và nơi tiêu rõ ràng.

Không nên triển khai thêm item trước khi xác định weapon behavior và stat contract. Trading Room chỉ hữu ích khi Coin drop và giá được cân bằng. Mọi thay đổi randomization, giao dịch hoặc buff phải bảo toàn Replay, bao gồm seed-based stock, action logging, tick-based buff và `GAMEPLAY_VERSION` khi cần.

**Giới hạn phạm vi:** Không bổ sung Player Skills và không xây dựng lại Replay. Replay hiện có là compatibility requirement bắt buộc.
