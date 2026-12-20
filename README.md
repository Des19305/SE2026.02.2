# Procedural Dungeon — SE2026.02.2

## 1. Giới thiệu

**GAME-2D-02** là đề tài roguelike 2D với dungeon được sinh thủ tục theo seed.
Cùng seed, cấu hình sinh map và phiên bản generator sẽ cho cùng bố cục dungeon.

- Generator kiểm tra tính hợp lệ của dungeon và thử lại theo một chuỗi seed tất định nếu lần sinh trước thất bại.
- Game mặc định dùng bố cục room-grid với sáu hình phòng sinh theo seed gồm chữ nhật, bát giác bậc thang, chữ L, T, Z và chữ thập. Các phòng thường nhỏ gọn hơn (rộng 9 hoặc 11 ô, cao 7 hoặc 9 ô), còn phòng Boss có khung 13×9 ô. Sương mù xám xanh trong mờ có mép chuyển mềm và trôi chậm. Sương tan trong 0,3 giây khi bước vào phòng mới, biến mất hoàn toàn ở phòng đã ghé, tường quanh phòng và hành lang đã đi qua, kể cả khi xem toàn tầng. Sương đặt lại khi sang tầng mới hoặc bắt đầu lượt chơi mới (kể cả replay). Quái, thanh máu, rương và vật phẩm ở phòng chưa khám phá bị ẩn cho tới khi người chơi bước vào.
- Camera bám giữa nhân vật, nhìn chếch mượt về phía chuột tối đa một ô khi ngắm tự do và tự điều chỉnh zoom theo kích thước phòng, có khoảng đệm để thấy hình dáng phòng và quái. Đầu mỗi tầng camera cho xem toàn tầng rồi zoom vào phòng xuất phát. Các đòn đánh có rung/giật theo hướng; lần đầu vào phòng boss mỗi tầng camera lia tới boss trong 1,8 giây (bấm phím hoặc chuột để bỏ qua), còn khi hạ boss có hiệu ứng zoom gần và chậm 0,7 giây. Các hiệu ứng không thay đổi nội dung fixed tick hoặc replay.
- Trong Settings, tùy chọn **Reduce Shake** giảm mạnh rung/giật, tắt nhìn chếch và cảnh chậm khi hạ boss, đồng thời giữ sương mù đứng yên. Thiết lập được lưu cùng Auto-Aim trong `user://settings.cfg`.
- Người chơi di chuyển mượt theo tám hướng, tự ngắm quái gần nhất trong tầm nhìn để bắn tên, quản lý túi đồ và trang bị, đồng thời có thể dùng vật phẩm qua bốn ô hotbar.
- Có năm loại quái thường (`Crawler`, `Spitter`, `Rusher`, `Poison Slime`, `Exploder`) và một Boss. Bước vào phòng có quái thì cửa khóa lại. Hai đợt có 2–4 quái, điều chỉnh số lượng theo diện tích sàn và sinh cách người chơi ít nhất ba ô theo một trong hai trục. Hạ hết quái thì cửa mở.
- Phòng chiến đấu có vật cản: cột đá chặn đường đi và đạn, thùng gỗ chặn tương tự nhưng bắn vỡ được và có thể rơi đồ.
- Dọn xong phòng chiến đấu sẽ rơi xu, tim hồi máu, bình máu và đôi khi mũ hoặc giáp (tăng máu tối đa). Người chơi nhặt đồ khi đi qua và xem số xu ở góc màn hình. Mở rương phòng kho báu bằng `F` để chọn một trong ba phần thưởng.
- Mở rương kho báu bằng `F` và chọn 1 trong 3 phần thưởng sinh theo seed. Rương có thể cho vật phẩm, xu, hồi máu tức thời hoặc hiệu ứng giữ qua các tầng như bắn nhanh, tăng sát thương, xuyên thêm một quái, bắn thêm hai tia, nảy thêm một lần vào tường, gây độc (3 sát thương mỗi 30 tick, tối đa 3 lần, làm mới khi bắn trúng) hoặc hồi 10 HP khi dọn phòng chiến đấu.
- Quái thường có 20% cơ hội rơi một `Healing Potion`, thùng gỗ vỡ có 35%, còn Boss luôn rơi một bình. Bước lên ô có bình để nhặt vào túi, sau đó dùng bình để hồi 35 HP. Nếu túi đầy, bình vẫn nằm trên sàn. Cùng seed và cùng thao tác sẽ cho cùng kết quả rơi và nhặt khi phát lại.
- Có hiệu ứng âm thanh cho bắn, trúng, quái chết, cửa, nhặt đồ và kết quả, kèm phím tắt tiếng và chỉnh âm lượng.
- Minimap (phím `M`) hiện hình dáng và tỷ lệ thực của các phòng đã ghé cùng vị trí nhân vật.
- Một lượt có 3 tầng. Hạ Boss ở tầng 1 và 2 thì cầu thang hiện ở chỗ Boss đứng. Bước lên để xuống tầng sau, hồi một nửa máu và mang theo túi đồ, trang bị, buff từ rương và xu. Giới hạn số phòng tăng thêm một ở mỗi tầng sau. Hạ Boss tầng 3 để thắng lượt chơi. HUD hiện số tầng, ví dụ `Floor 2/3`.
- Mọi ngẫu nhiên (bố cục, loại phòng, quái, vật cản, phần thưởng, rương) đều lấy từ seed, nên cùng seed cho cùng các tầng và cùng phần thưởng. Tầng 1 dùng đúng seed của lượt, các tầng sau dùng seed phụ suy ra từ seed gốc (`SeedUtils.floor_seed`).
- Gameplay chạy theo tick cố định 60 Hz. Run record trong `user://runs/` lưu seed, cấu hình, phiên bản generator và luật chơi, cùng input di chuyển, tấn công và các thao tác rương, túi đồ, trang bị, hotbar theo tick.
- HUD hiển thị seed. Popup hiện kết quả thắng hoặc thua, cho xem lại lượt vừa chơi hoặc tạo lượt mới.

## 2. Yêu cầu

- **Godot 4.7.2 Stable** bản thường, không dùng bản .NET. [Tải Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/)
- Các ví dụ PowerShell chạy từ thư mục gốc của repo và dùng lệnh `godot` có trong `PATH`.

## 3. Cách chạy game

### Trong Godot Editor

1. Mở Godot Project Manager và chọn **Import**.
2. Chọn tệp [`procedural-dungeon/project.godot`](procedural-dungeon/project.godot) rồi mở dự án.
3. Nhấn `F5` để chạy scene chính `res://main.tscn`.

### Từ PowerShell

```powershell
godot --path procedural-dungeon
```

### Điều khiển

| Phím | Thao tác |
| --- | --- |
| `W`, `A`, `S`, `D` hoặc các phím mũi tên | Di chuyển. Giữ hai hướng vuông góc để đi chéo. |
| `J` hoặc chuột trái | Bắn đạn (`attack`). |
| `E` | Mở hoặc đóng túi đồ. |
| `F` | Mở rương khi đứng cạnh rương ở phòng kho báu. |
| `1`–`4` | Dùng vật phẩm ở ô hotbar tương ứng. Khi mở túi, hiệu ứng chờ đến lúc đóng túi. Phím tắt bị khóa khi mở rương, hiện kết quả hoặc đang phát lại. |
| Giữ `Tab` | Xem toàn tầng trong chế độ room-grid. Thả phím để trở về góc nhìn gần. |
| `M` | Bật hoặc tắt minimap (chế độ room-grid). Minimap chỉ hiện các phòng đã ghé và vị trí nhân vật. |
| `N` | Tắt hoặc bật âm thanh. |
| `-` / `=` | Giảm / tăng âm lượng (bước 10%). |

### Seed và cấu hình mặc định

Khi tự khởi động lượt chơi, `main.gd` dùng seed `42` và `Main.DEFAULT_RUN_CONFIG`. API `start_run_with_seed()` nhận seed cụ thể hoặc tạo seed ngẫu nhiên.

| Tham số | Giá trị |
| --- | --- |
| `layout` | `room_grid` |
| `grid_cols`, `grid_rows` | `5`, `5` |
| `room_width`, `room_height` | `13`, `9` ô (khung phòng Boss) |
| `variable_room_shapes` | `true` (ngẫu nhiên hình dạng và kích thước phòng theo seed) |
| `min_rooms`, `max_rooms` | `7`, `9` ở tầng 1, `8`, `10` ở tầng 2, `9`, `11` ở tầng 3 |
| `min_boss_distance` | `3` bước trên đồ thị phòng |
| `corridor_length`, `corridor_width` | `2`, `3` ô |
| `floors` | `3` |

Khi hạ Boss tầng cuối hoặc khi nhân vật chết, popup hiện seed và lý do kết thúc lượt chơi.
**Watch Replay** tạo một lượt từ seed và cấu hình đã lưu, rồi phát lại thao tác theo tick. Record phải có phiên bản luật chơi và phiên bản generator khớp với bản hiện tại. Khi thiếu `variable_room_shapes` hoặc giá trị là `false`, game dùng đúng kích thước, hình dạng, cách đặt vật thể và luật sinh quái cũ. Bản ghi cũ có `corridor_length: 4` vẫn tái tạo hành lang dài 4 ô. Generator room-grid giữ phiên bản 1, luật chơi giữ phiên bản 11. `last_run.json` giữ lượt hoàn tất gần nhất sau khi mở lại game.
**New Run** tạo seed mới tự động.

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
- Property test chạy 1.000 seed trên cả ba tầng mặc định. Kiểm tra tính liên thông, hình phòng, hành lang, bố cục phòng, vật cản, bẫy, trang trí, vị trí dành cho rương và khoảng cách sinh quái. Test replay có ghi và phát lại một trận chiến. [`test_room_grid_generator.gd`](procedural-dungeon/tests/test_room_grid_generator.gd)

## 5. Benchmark

Benchmark có ba kích thước cho mỗi generator. Mỗi mẫu room-grid sinh ba tầng, trong đó preset nhỏ dùng `Main.DEFAULT_RUN_CONFIG`. Mỗi mẫu BSP sinh một tầng.

```powershell
godot --headless --audio-driver Dummy --path procedural-dungeon -s res://tests/benchmark_dungeon_generation.gd '--' '--generator=all' '--seeds=1000'
```

Kết quả room-grid trên Godot 4.7.2 headless, Windows, Intel Core i5-11400H. Cả ba preset đều sinh và kiểm tra đủ 1.000 lượt. Thời gian tính cho cả ba tầng của một lượt.

| Kích thước | Ô mỗi tầng | TB (ms) | P95 (ms) | Mức tăng bộ nhớ TB (KB) |
| --- | --- | ---: | ---: | ---: |
| Nhỏ (mặc định) | 67–75 × 55–63 | 6,037 | 6,954 | 169,482 |
| Vừa | 93–105 × 77–89 | 8,130 | 9,508 | 283,794 |
| Lớn | 132–150 × 110–128 | 18,093 | 20,790 | 598,196 |

CI chạy benchmark với 200 seed mỗi preset và đính kèm artifact `dungeon-generation-benchmark`. Xem bảng đầy đủ, định nghĩa chỉ số và tùy chọn dòng lệnh trong tài liệu benchmark. [`docs/benchmark.md`](docs/benchmark.md)

## 6. Tài liệu

| Tệp | Nội dung |
| --- | --- |
| [`docs/dungeon-generation.md`](docs/dungeon-generation.md) | Thuật toán sinh map BSP và room-grid, cấu hình, kiểm tra tính hợp lệ và cơ chế thử lại. |
| [`docs/architecture.md`](docs/architecture.md) | Kiến trúc, trách nhiệm và giao diện của các mô-đun. |
| [`docs/requirements.md`](docs/requirements.md) | Yêu cầu chức năng, yêu cầu phi chức năng và ràng buộc của đề tài. |
| [`docs/mvp-scope.md`](docs/mvp-scope.md) | Phạm vi MVP và mức ưu tiên của các hạng mục. |
| [`docs/acceptance-criteria.md`](docs/acceptance-criteria.md) | Tiêu chí nghiệm thu cho gameplay, tái tạo dungeon và kiểm thử. |
| [`docs/workflow.md`](docs/workflow.md) | Phân công, quy trình làm việc với branch, pull request và CI. |
| [`docs/reading-guide.md`](docs/reading-guide.md) | Hướng dẫn đọc tài liệu theo vai trò trong nhóm. |
| [`docs/enemy_actor_contract.md`](docs/enemy_actor_contract.md) | Giao diện khởi tạo, nhận sát thương, phát tín hiệu và dọn đối tượng quái. |
| [`docs/equipment_contract_decisions.md`](docs/equipment_contract_decisions.md) | Quy ước về ô trang bị, chuyển vật phẩm và hiệu ứng lên chỉ số. |
| [`docs/benchmark.md`](docs/benchmark.md) | Cách đo và kết quả benchmark thời gian/bộ nhớ ở 3 kích thước. |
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

1. **Seed** hiển thị trên HUD hoặc popup kết quả.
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
