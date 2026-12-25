# Quái, boss và giao diện theo tầng

Tất cả nằm trong một bảng: `procedural-dungeon/scripts/progression/floor_roster.gd`.

- `DEFAULT` là luật chung, giống hệt game trước khi có bảng.
- `FLOORS` chỉ ghi những gì khác ở từng tầng. Khóa nào không ghi thì lấy từ `DEFAULT`.

| Khóa | Ý nghĩa |
|---|---|
| `enemies` | Các loại quái ra trong phòng, chọn đều theo seed |
| `minions` | Lính boss gọi ở giai đoạn 2 |
| `boss` | Script của boss |
| `boss_max_hp` | Máu gốc của boss. Tầng 2 tự cộng 30%, tầng 3 cộng 60% |
| `boss_name` | Khóa dịch cho tên boss, để trống thì hiện "BOSS" |
| `theme` | Giao diện: `default`, `crypt` (tầng 2) hoặc `infernal` (tầng 3) |
| `floor_name` | Khóa dịch cho tên tầng |

## Thêm quái cho tầng 2

1. `scenes/enemies/enemy.gd`: thêm loại mới vào **cuối** `enum Archetype`, một dòng trong `ARCHETYPE_STATS`, một nhánh trong `step_ai()` và một nhánh trong `get_archetype_frames()`.
2. `scripts/audio/sfx_library.gd`: khai báo hiệu ứng âm thanh mới trong `NAMES` và `synthesize()`.
3. `scripts/audio/sound_manager.gd`: thêm tiếng chết vào **cuối** `ENEMY_DEATH_SOUNDS`, đúng thứ tự của enum.
4. `scripts/loot/room_reward.gd`: quái khó hơn thì thêm vào danh sách rơi 1–2 xu trong `enemy_reward()`. Không thêm thì rơi 1 xu.
5. `floor_roster.gd`: thêm `enemies` vào dòng của tầng 2. Hiện tầng 2 dùng bảng trọng số 25 mục gồm ba quái Hầm mộ riêng (`Crypt Guard` 20%, `Bone Archer` 20%, `Grave Witch` 20%, có 30% tỉ lệ hồi sinh 1 lần) và 40% quái tầng 1 (`Crawler`, `Spitter`, `Rusher`, `Poison Slime`, `Exploder`, mỗi loại 2/25):

```gdscript
2: {
	"boss": CryptWardenScript,
	"boss_max_hp": CryptWardenScript.WARDEN_BASE_HP,
	"boss_name": "boss.crypt_warden",
	"theme": "crypt",
	"floor_name": "floor.crypt",
	"enemies": [
		# 5x CRYPT_GUARD, 5x BONE_ARCHER, 5x GRAVE_WITCH (60%)
		# 2x mỗi loại quái tầng 1: CRAWLER, SPITTER, RUSHER, POISON_SLIME, EXPLODER (40%)
	],
},
```

Quái ở tầng 2 tự được cộng 30% máu và 15% sát thương, nên chỉ số gốc phải tính cả phần này.

## Thêm boss cho tầng 2

1. Tạo tệp riêng, ví dụ `scenes/enemies/crypt_warden.gd`, bắt đầu bằng `extends Boss`. Không sửa `boss.gd` nếu không cần.
2. Thêm tên boss vào `translations.gd` ở cả `vi` và `en`.
3. `floor_roster.gd`: thêm ba khóa `boss`, `boss_max_hp`, `boss_name` vào dòng của tầng 2.

GDScript không cho lớp con khai báo lại hằng của lớp cha, nên máu gốc đặt ở `boss_max_hp`, không đặt lại `BOSS_MAX_HP`.

Boss tầng 3 làm y như vậy, thêm ba khóa đó vào dòng số 3. Dòng này đã có sẵn `theme` và `floor_name`.

Vì là lớp con của `Boss`, boss mới tự có thanh máu, nhạc, cầu thang khi chết và lính giai đoạn 2.

## Quy tắc

- Thứ tự trong `enemies` và `minions` quyết định seed ra quái nào. Thêm, bớt hoặc đổi chỗ đều phải tăng `GAMEPLAY_VERSION` trong `run_manager.gd`.
- `tests/test_floor_roster.gd` so tầng 2 với luật cũ. Khi tầng 2 có quái riêng thì bỏ số 2 khỏi danh sách ở `test_default_rows_keep_every_seeded_roll`.
- Giao diện và hiệu ứng tầng (`scripts/visuals/crypt_ambience.gd`, `infernal_ambience.gd`) chỉ là hình, không được đọc hay đổi trận đấu.
