extends "res://tests/test_case.gd"
## FloorRoster decides which enemies, minions and boss each floor gets.

const MainScene := preload("res://main.tscn")
const BossScript := preload("res://scenes/enemies/boss.gd")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const LavaZoneScript := preload("res://scenes/enemies/lava_zone.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
const RoomReward := preload("res://scripts/loot/room_reward.gd")
const SfxLibrary := preload("res://scripts/audio/sfx_library.gd")
const SoundManagerScript := preload("res://scripts/audio/sound_manager.gd")

const DT: float = 1.0 / 60.0

## Stand-in for a floor-specific boss.
class CryptBoss extends Boss:
	pass

var main: Main
var _nodes_to_free: Array[Node] = []


func after_each() -> void:
	FloorRoster.floors = FloorRoster.FLOORS
	for n in _nodes_to_free:
		if is_instance_valid(n):
			n.queue_free()
	_nodes_to_free.clear()
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
	main = null


func _make_open_grid(size: int = 12) -> DungeonGrid:
	var tiles: Array = []
	for y in size:
		var row: Array = []
		for x in size:
			var is_border := (x == 0 or y == 0 or x == size - 1 or y == size - 1)
			row.append(0 if is_border else 1)
		tiles.append(row)
	return DungeonGrid.from_dungeon({
		"ok": true,
		"width": size,
		"height": size,
		"tiles": tiles,
		"rooms": [{"position": Vector2i(1, 1), "size": Vector2i(size - 2, size - 2)}],
		"corridors": [],
		"doors": [],
		"start_cell": Vector2i(3, 5),
	})["grid"]


func _step_arena_ticks(root: Node, player: Player, ticks: int) -> void:
	for _i in ticks:
		if is_instance_valid(player):
			player.step_tick(DT)
		for child in root.get_children():
			if not is_instance_valid(child) or child == player:
				continue
			if child.has_method("step_tick"):
				child.step_tick(DT)


func _start(run_seed: int) -> void:
	main = MainScene.instantiate() as Main
	main.records_dir = "user://test_floor_roster/%d" % Time.get_ticks_usec()
	main.auto_start_run = false
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.set_process(false)
	var config: Dictionary = Main.DEFAULT_RUN_CONFIG.merged(Main.NEW_RUN_OPTIONS, true)
	check(main.start_run(run_seed, config)["ok"], "run starts")


## The rolls written out as they were before the table existed.
func _old_enemy(rng: RandomNumberGenerator) -> int:
	match rng.randi_range(0, 4):
		0:
			return EnemyScript.Archetype.CRAWLER
		1:
			return EnemyScript.Archetype.SPITTER
		2:
			return EnemyScript.Archetype.RUSHER
		3:
			return EnemyScript.Archetype.POISON_SLIME
		_:
			return EnemyScript.Archetype.EXPLODER


func test_default_rows_keep_every_seeded_roll() -> void:
	# Floors that got enemies of their own no longer match the old rolls: drop them here.
	for floor_number in [1, 9]:
		var now := RandomNumberGenerator.new()
		var before := RandomNumberGenerator.new()
		for run_seed in 200:
			now.seed = run_seed
			before.seed = run_seed
			for i in 5:
				check_eq(int(FloorRoster.roll_enemy(floor_number, now)), _old_enemy(before),
					"floor %d seed %d enemy %d" % [floor_number, run_seed, i])
			var old_minion: int = [EnemyScript.Archetype.CRAWLER, EnemyScript.Archetype.SPITTER][before.randi_range(0, 1)]
			check_eq(int(FloorRoster.roll_minion(floor_number, now)), old_minion, "minion roll")
			check_eq(now.state, before.state, "same number of RNG draws")


func test_missing_floor_and_missing_key_use_the_default_row() -> void:
	FloorRoster.floors = {2: {"minions": [EnemyScript.Archetype.RUSHER]}}
	check_eq(FloorRoster.value(2, "minions"), [EnemyScript.Archetype.RUSHER], "own value")
	check_eq(FloorRoster.value(2, "enemies"), FloorRoster.DEFAULT["enemies"], "missing key")
	check_eq(FloorRoster.value(7, "minions"), FloorRoster.DEFAULT["minions"], "missing floor")
	check_eq(FloorRoster.boss_max_hp(1), BossScript.BOSS_MAX_HP, "default boss HP")


func test_floor_two_rolls_its_seeded_crypt_enemy_pool() -> void:
	var pool: Array = FloorRoster.value(2, "enemies")
	check(pool.has(EnemyScript.Archetype.CRYPT_GUARD), "crypt guard is in the floor 2 roster")
	check(pool.has(EnemyScript.Archetype.BONE_ARCHER), "bone archer is in the floor 2 roster")
	check(pool.has(EnemyScript.Archetype.BIG_ZOMBIE), "big zombie is in the floor 2 roster")
	check(pool.has(EnemyScript.Archetype.TINY_ZOMBIE), "tiny zombie is in the floor 2 roster")
	var first := RandomNumberGenerator.new()
	var repeat := RandomNumberGenerator.new()
	var seen := {}
	for run_seed in 200:
		first.seed = run_seed
		repeat.seed = run_seed
		var enemy := FloorRoster.roll_enemy(2, first)
		check(pool.has(enemy), "floor 2 only rolls from its roster")
		check_eq(enemy, FloorRoster.roll_enemy(2, repeat), "same seed keeps the same archetype")
		check_eq(first.state, repeat.state, "the roster consumes one RNG draw")
		seen[enemy] = true
	check(seen.has(EnemyScript.Archetype.CRYPT_GUARD), "crypt guard appears")
	check(seen.has(EnemyScript.Archetype.BONE_ARCHER), "bone archer appears")
	check(seen.has(EnemyScript.Archetype.BIG_ZOMBIE), "big zombie appears")
	check(seen.has(EnemyScript.Archetype.TINY_ZOMBIE), "tiny zombie appears")
	check_eq(EnemyScript.get_archetype_base_hp(EnemyScript.Archetype.CRYPT_GUARD), 34, "guard base HP")
	check_eq(EnemyScript.get_archetype_base_hp(EnemyScript.Archetype.BONE_ARCHER), 20, "archer base HP")
	check_eq(EnemyScript.get_archetype_base_hp(EnemyScript.Archetype.BIG_ZOMBIE), 48, "big zombie base HP")
	check_eq(EnemyScript.get_archetype_base_hp(EnemyScript.Archetype.TINY_ZOMBIE), 17, "tiny zombie base HP")
	var guard := EnemyScript.new()
	guard._set_archetype(EnemyScript.Archetype.CRYPT_GUARD)
	check_eq(guard.get_attack_range(), 1, "crypt guard fights in melee")
	check_eq(guard.get_attack_damage(), 12, "crypt guard has a heavy melee attack")
	var archer := EnemyScript.new()
	archer._set_archetype(EnemyScript.Archetype.BONE_ARCHER)
	check_eq(archer.get_attack_range(), 4, "bone archer has a longer ranged attack")
	check(not EnemyScript.get_archetype_frames(EnemyScript.Archetype.CRYPT_GUARD).is_empty(),
		"crypt guard uses an animated sprite")
	check(not EnemyScript.get_archetype_frames(EnemyScript.Archetype.BONE_ARCHER).is_empty(),
		"bone archer uses an animated sprite")
	check_eq(SoundManagerScript.ENEMY_DEATH_SOUNDS[EnemyScript.Archetype.CRYPT_GUARD], "crypt_guard_death",
		"guard death sound follows the archetype enum")
	check_eq(SoundManagerScript.ENEMY_DEATH_SOUNDS[EnemyScript.Archetype.BONE_ARCHER], "bone_archer_death",
		"archer death sound follows the archetype enum")
	var big_zombie := EnemyScript.new()
	big_zombie._set_archetype(EnemyScript.Archetype.BIG_ZOMBIE)
	check_eq(big_zombie._move_interval, 0.8, "big zombie moves slowly")
	check_eq(big_zombie.get_attack_damage(), 9, "big zombie has a heavy but balanced attack")
	var tiny_zombie := EnemyScript.new()
	tiny_zombie._set_archetype(EnemyScript.Archetype.TINY_ZOMBIE)
	check_eq(tiny_zombie._move_interval, 0.28, "tiny zombie moves quickly")
	check_eq(tiny_zombie.get_attack_damage(), 7, "tiny zombie has a weak bite")
	check(not EnemyScript.get_archetype_frames(EnemyScript.Archetype.BIG_ZOMBIE).is_empty(),
		"big zombie uses its own animated sprite")
	check(not EnemyScript.get_archetype_frames(EnemyScript.Archetype.TINY_ZOMBIE).is_empty(),
		"tiny zombie uses its own animated sprite")
	check_eq(SoundManagerScript.ENEMY_DEATH_SOUNDS[EnemyScript.Archetype.BIG_ZOMBIE], "big_zombie_death",
		"big zombie death sound follows the archetype enum")
	check_eq(SoundManagerScript.ENEMY_DEATH_SOUNDS[EnemyScript.Archetype.TINY_ZOMBIE], "tiny_zombie_death",
		"tiny zombie death sound follows the archetype enum")
	for sound in [
		"crypt_guard_swing", "bone_archer_shot", "bone_archer_impact",
		"crypt_guard_death", "bone_archer_death", "big_zombie_slam",
		"big_zombie_death", "tiny_zombie_bite", "tiny_zombie_death",
	]:
		check(SfxLibrary.NAMES.has(sound) and SfxLibrary.synthesize(sound) != null, "%s has synthesized audio" % sound)

	var saw_two_big_zombie_coins := false
	for idx in 100:
		for drop in RoomReward.enemy_reward(42, idx, EnemyScript.Archetype.BIG_ZOMBIE, 100):
			if drop["kind"] == RoomReward.Kind.COIN and int(drop["amount"]) == 2:
				saw_two_big_zombie_coins = true
				break
	check(saw_two_big_zombie_coins, "big zombie belongs to the higher coin reward tier")


func test_floor_two_row_changes_only_floor_two() -> void:
	FloorRoster.floors = {2: {
		"enemies": [EnemyScript.Archetype.EXPLODER],
		"boss": CryptBoss,
		"boss_max_hp": 1000,
		"boss_name": "floor.crypt",
	}}
	_start(42)
	check(not main.boss is CryptBoss, "floor 1 keeps the default boss")
	check_eq(main.boss.get_max_hp(), BossScript.BOSS_MAX_HP, "floor 1 boss HP")
	check(main.run_manager.start_next_floor()["ok"], "go to floor 2")
	check(main.boss is CryptBoss, "floor 2 uses its own boss")
	check_eq(main.boss.get_max_hp(), 1300, "own base HP plus the floor bonus")
	check_eq(main.hud.get_boss_bar_state()["base_title"], L10n.t("floor.crypt"), "own name on the HP bar")
	var rooms_checked := 0
	for room_index in main.room_types.size():
		if main._is_wave_combat_room(room_index):
			for enemy in main._spawn_room_wave(room_index, 1).get("enemies", []):
				check_eq(int(enemy.get_archetype()), int(EnemyScript.Archetype.EXPLODER), "floor 2 pool")
			rooms_checked += 1
	check(rooms_checked > 0, "found combat rooms")

	var boss_cell: Vector2i = main.boss.get_cell()
	main.boss.take_damage(main.boss.get_current_hp(), main.player)
	check_eq(main.get_staircase_cell(), boss_cell, "its death opens the stairs")
	check(main.run_manager.start_next_floor()["ok"], "go to floor 3")
	check(is_instance_valid(main.boss) and not main.boss is CryptBoss, "floor 3 is back to the default boss")


func test_floor_three_rolls_its_seeded_infernal_enemy_pool() -> void:
	var pool: Array = FloorRoster.value(3, "enemies")
	check(pool.has(EnemyScript.Archetype.FIRE_IMP), "fire imp is in the floor 3 roster")
	check(pool.has(EnemyScript.Archetype.LAVA_ORC), "lava orc is in the floor 3 roster")
	var first := RandomNumberGenerator.new()
	var repeat := RandomNumberGenerator.new()
	var seen := {}
	for run_seed in 200:
		first.seed = run_seed
		repeat.seed = run_seed
		var enemy := FloorRoster.roll_enemy(3, first)
		check(pool.has(enemy), "floor 3 only rolls from its roster")
		check_eq(enemy, FloorRoster.roll_enemy(3, repeat), "same seed keeps the same archetype")
		check_eq(first.state, repeat.state, "the roster consumes one RNG draw")
		seen[enemy] = true
	check(seen.has(EnemyScript.Archetype.FIRE_IMP), "fire imp appears")
	check(seen.has(EnemyScript.Archetype.LAVA_ORC), "lava orc appears")
	check_eq(EnemyScript.get_archetype_base_hp(EnemyScript.Archetype.FIRE_IMP), 22, "fire imp base HP")
	check_eq(EnemyScript.get_archetype_base_hp(EnemyScript.Archetype.LAVA_ORC), 38, "lava orc base HP")

	var imp := EnemyScript.new()
	imp._set_archetype(EnemyScript.Archetype.FIRE_IMP)
	check_eq(imp.get_attack_range(), 4, "fire imp attacks from range")
	check_eq(imp.get_attack_damage(), 8, "fire imp has moderate base ranged damage")
	imp.free()

	var orc := EnemyScript.new()
	orc._set_archetype(EnemyScript.Archetype.LAVA_ORC)
	check_eq(orc.get_attack_range(), 1, "lava orc fights in melee")
	check_eq(orc.get_attack_damage(), 13, "lava orc has heavy melee damage")
	orc.free()

	check(not EnemyScript.get_archetype_frames(EnemyScript.Archetype.FIRE_IMP, false).is_empty(),
		"fire imp uses idle sprite frames")
	check(not EnemyScript.get_archetype_frames(EnemyScript.Archetype.FIRE_IMP, true).is_empty(),
		"fire imp uses run sprite frames")
	check(not EnemyScript.get_archetype_frames(EnemyScript.Archetype.LAVA_ORC, false).is_empty(),
		"lava orc uses idle sprite frames")
	check(not EnemyScript.get_archetype_frames(EnemyScript.Archetype.LAVA_ORC, true).is_empty(),
		"lava orc uses run sprite frames")
	check(EnemyScript.get_archetype_tint(EnemyScript.Archetype.LAVA_ORC) != Color.WHITE,
		"lava orc uses a red/molten tint")

	check_eq(SoundManagerScript.ENEMY_DEATH_SOUNDS[EnemyScript.Archetype.FIRE_IMP], "fire_imp_death",
		"fire imp death sound follows the archetype enum")
	check_eq(SoundManagerScript.ENEMY_DEATH_SOUNDS[EnemyScript.Archetype.LAVA_ORC], "lava_orc_death",
		"lava orc death sound follows the archetype enum")
	for sound in ["fire_imp_shot", "fire_imp_impact", "fire_imp_death", "lava_orc_swing", "lava_orc_death"]:
		check(SfxLibrary.NAMES.has(sound) and SfxLibrary.synthesize(sound) != null, "%s has synthesized audio" % sound)

	var saw_two_coins := false
	for idx in 100:
		for drop in RoomReward.enemy_reward(42, idx, EnemyScript.Archetype.LAVA_ORC, 100):
			if drop["kind"] == RoomReward.Kind.COIN and int(drop["amount"]) == 2:
				saw_two_coins = true
				break
	check(saw_two_coins, "lava orc belongs to the higher coin reward tier")


func test_fire_imp_shoots_dodgeable_fireball_with_burn() -> void:
	var root := Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	_nodes_to_free.append(root)
	var grid := _make_open_grid()
	var combat := CombatManagerScript.new()
	root.add_child(combat)
	var player := PlayerScript.new()
	player.setup(grid)
	player.cell = Vector2i(3, 5)
	player.position = grid.cell_center(player.cell)
	root.add_child(player)

	var imp := EnemyScript.new()
	imp.setup(grid, Vector2i(6, 5), EnemyScript.get_archetype_base_hp(EnemyScript.Archetype.FIRE_IMP))
	imp._set_archetype(EnemyScript.Archetype.FIRE_IMP)
	imp.set_fixed_tick_managed(true)
	imp.setup_ai(player, combat)
	root.add_child(imp)

	var sounds: Array[StringName] = []
	imp.sound_requested.connect(func(s: StringName): sounds.append(s))

	# First tick enters windup telegraph instead of firing immediately.
	_step_arena_ticks(root, player, 1)
	check_eq(int(imp.get_state()), int(EnemyScript.State.TELEGRAPH), "fire imp winds up before shooting")
	check(not sounds.has(&"fire_imp_shot"), "fire imp waits for windup before firing")

	# Complete windup -> spawns infernal_fire projectile slower than player movement speed.
	_step_arena_ticks(root, player, 24)
	check(sounds.has(&"fire_imp_shot"), "fire imp emits shot SFX")
	var fired_proj: Projectile = null
	for child in root.get_children():
		if child is Projectile:
			fired_proj = child as Projectile
			break
	check(fired_proj != null, "fire imp spawned a fireball projectile")
	check(fired_proj.is_enemy_projectile, "fireball is marked as enemy projectile")
	check_eq(fired_proj.vfx_style, &"infernal_fire", "fireball uses infernal_fire VFX style")
	check(fired_proj.speed < 8.0 * float(DungeonGrid.CELL_SIZE), "fireball speed is dodgeable")
	check(fired_proj.burn_duration > 0.0 and fired_proj.burn_damage > 0, "fireball carries Burn DoT")

	# Let fireball travel 3 cells and hit player -> deals hit damage + Burn.
	var hp_before := player.get_current_hp()
	_step_arena_ticks(root, player, 45)
	check(player.get_current_hp() < hp_before, "fireball hits player")
	check(player.is_burning(), "fireball applies Burn on hit")
	check(sounds.has(&"fire_imp_impact"), "fireball impact emits fire_imp_impact SFX")
	var hp_after_hit := player.get_current_hp()
	_step_arena_ticks(root, player, 40)
	check(player.get_current_hp() < hp_after_hit, "Burn from fireball ticks additional damage")

	# Regression: freeing the burn source while Burn is active must not crash _apply_burn_tick_damage.
	player.clear_burn()
	var temp_source := Node2D.new()
	root.add_child(temp_source)
	player.apply_burn(2.0, 3, 0.25, temp_source)
	check(player.is_burning(), "burn starts with live source")
	temp_source.free()
	_step_arena_ticks(root, player, 20)
	check(not player.is_burning(), "burn clears safely without crashing when source is freed")


func test_big_zombie_telegraphs_area_slam_and_tiny_zombie_bites_fast() -> void:
	var root := Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	_nodes_to_free.append(root)
	var grid := _make_open_grid()
	var combat := CombatManagerScript.new()
	root.add_child(combat)
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_invulnerability_duration(0.0)
	player.cell = Vector2i(4, 5)
	player.position = grid.cell_center(player.cell)
	root.add_child(player)

	var big_zombie := EnemyScript.new()
	big_zombie.setup(grid, Vector2i(5, 5), EnemyScript.get_archetype_base_hp(EnemyScript.Archetype.BIG_ZOMBIE))
	big_zombie._set_archetype(EnemyScript.Archetype.BIG_ZOMBIE)
	big_zombie.set_fixed_tick_managed(true)
	big_zombie.setup_ai(player, combat)
	root.add_child(big_zombie)
	var sounds: Array[StringName] = []
	big_zombie.sound_requested.connect(func(sound: StringName): sounds.append(sound))

	var hp_before := player.get_current_hp()
	_step_arena_ticks(root, player, 1)
	check_eq(big_zombie.get_state(), EnemyScript.State.TELEGRAPH,
		"big zombie warns before its area attack")
	check_eq(player.get_current_hp(), hp_before, "big zombie does not damage during its windup")
	player.cell = Vector2i(4, 4)
	player.position = grid.cell_center(player.cell)
	_step_arena_ticks(root, player, 50)
	check_eq(hp_before - player.get_current_hp(), 9,
		"big zombie slam hits a diagonal adjacent cell after the warning")
	check(sounds.has(&"big_zombie_slam"), "big zombie emits a unique slam sound")

	player.cell = Vector2i(4, 5)
	player.position = grid.cell_center(player.cell)
	big_zombie._attack_cooldown = 0.0
	_step_arena_ticks(root, player, 1)
	check_eq(big_zombie.get_state(), EnemyScript.State.TELEGRAPH, "big zombie can start another telegraph")
	player.cell = Vector2i(2, 2)
	player.position = grid.cell_center(player.cell)
	var hp_before_dodge := player.get_current_hp()
	_step_arena_ticks(root, player, 50)
	check_eq(player.get_current_hp(), hp_before_dodge, "moving outside the marked area dodges the slam")

	player.cell = Vector2i(6, 6)
	player.position = grid.cell_center(player.cell)
	var tiny_zombie := EnemyScript.new()
	tiny_zombie.setup(grid, Vector2i(6, 5), EnemyScript.get_archetype_base_hp(EnemyScript.Archetype.TINY_ZOMBIE))
	tiny_zombie._set_archetype(EnemyScript.Archetype.TINY_ZOMBIE)
	tiny_zombie.set_fixed_tick_managed(true)
	tiny_zombie.setup_ai(player, combat)
	root.add_child(tiny_zombie)
	var tiny_sounds: Array[StringName] = []
	tiny_zombie.sound_requested.connect(func(sound: StringName): tiny_sounds.append(sound))
	var tiny_hp_before := player.get_current_hp()
	_step_arena_ticks(root, player, 1)
	check_eq(tiny_hp_before - player.get_current_hp(), 7, "tiny zombie bites for its low base damage")
	check(tiny_sounds.has(&"tiny_zombie_bite"), "tiny zombie uses its own bite sound")


func test_lava_orc_melee_windup_and_death_lava_zone_burn() -> void:
	# Guard check: dying with null parent/_player must not crash.
	var unparented := EnemyScript.new()
	var grid := _make_open_grid()
	unparented.setup(grid, Vector2i(5, 5), 10)
	unparented._set_archetype(EnemyScript.Archetype.LAVA_ORC)
	check(unparented.take_damage(10)["defeated"], "unparented lava orc dies cleanly without crashing")
	unparented.free()

	var root := Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	_nodes_to_free.append(root)
	var combat := CombatManagerScript.new()
	root.add_child(combat)
	var player := PlayerScript.new()
	player.setup(grid)
	player.cell = Vector2i(4, 5)
	player.position = grid.cell_center(player.cell)
	root.add_child(player)

	var orc := EnemyScript.new()
	orc.setup(grid, Vector2i(5, 5), EnemyScript.get_archetype_base_hp(EnemyScript.Archetype.LAVA_ORC))
	orc._set_archetype(EnemyScript.Archetype.LAVA_ORC)
	orc.set_fixed_tick_managed(true)
	orc.setup_ai(player, combat)
	root.add_child(orc)

	var sounds: Array[StringName] = []
	orc.sound_requested.connect(func(s: StringName): sounds.append(s))

	# Adjacent tick enters telegraph windup; melee swing hits after windup.
	var hp0 := player.get_current_hp()
	_step_arena_ticks(root, player, 1)
	check_eq(int(orc.get_state()), int(EnemyScript.State.TELEGRAPH), "lava orc enters windup telegraph before swinging")
	check_eq(player.get_current_hp(), hp0, "no melee damage during windup")
	_step_arena_ticks(root, player, 30)
	check(sounds.has(&"lava_orc_swing"), "lava orc emits swing SFX")
	check_eq(hp0 - player.get_current_hp(), 13, "lava orc melee deals 13 damage after windup")

	# Move player out of the way and kill Lava Orc -> spawns LavaZone that survives after owner dies.
	player.cell = Vector2i(2, 5)
	player.position = grid.cell_center(player.cell)
	orc.take_damage(orc.get_current_hp(), player)
	check(not orc.is_alive(), "lava orc is dead")
	var lava: LavaZone = null
	for child in root.get_children():
		if child is LavaZone:
			lava = child as LavaZone
			break
	check(lava != null, "lava orc spawns a LavaZone on death")
	check(lava.is_in_group(LavaZoneScript.GROUP_NAME), "death puddle is in lava_zones group for room/run reset")
	check(lava.apply_burn_on_contact, "death puddle uses burn-on-contact mode")
	check_eq(lava.contact_damage, 4, "death puddle deals 4 HP immediate contact damage")
	check_eq(lava.burn_damage, 2, "death puddle Burn deals 2 HP per tick")
	check(is_equal_approx(lava.burn_duration, 2.0), "death puddle Burn lasts 2.0s")
	check(is_equal_approx(lava.burn_tick_interval, 0.5), "death puddle Burn ticks every 0.5s")

	_step_arena_ticks(root, player, 30)
	check(is_instance_valid(lava) and lava.is_active(), "death puddle survives multiple ticks after lava orc dies")

	# Step onto the puddle -> immediate 4 HP damage (no arming delay), no i-frames, starts 2.0s Burn (2 HP / 0.5s).
	var hp_before_puddle := player.get_current_hp()
	player.cell = Vector2i(5, 5)
	player.position = grid.cell_center(player.cell)
	_step_arena_ticks(root, player, 1)
	check_eq(hp_before_puddle - player.get_current_hp(), 4, "stepping into lava orc puddle immediately reduces HP by 4")
	check(not player.is_invulnerable(), "lava orc puddle does not grant combat i-frames")
	check(player.is_burning(), "lava orc puddle applies Burn on contact")

	# Staying inside refreshes Burn duration across multiple ticks without repeating the 4 HP contact damage.
	_step_arena_ticks(root, player, 31)
	check_eq(hp_before_puddle - player.get_current_hp(), 6, "staying in puddle deals 4 immediate + 2 Burn after 0.5s (no duplicate 4 HP contact hit)")
	check(player.get_burn_remaining() > 1.9, "Burn duration stays refreshed while player remains inside the puddle")
	_step_arena_ticks(root, player, 30)
	check_eq(hp_before_puddle - player.get_current_hp(), 8, "staying 1.0s deals 4 immediate + 4 Burn (no duplicate 4 HP contact hit)")
	check(player.get_burn_remaining() > 1.9, "Burn duration remains refreshed after 1.0s inside")

	# Step back out -> Burn ticks normally for the remaining 2.0s (4 ticks of 2 HP = 8 HP) and expires.
	var hp_on_exit := player.get_current_hp()
	player.cell = Vector2i(2, 5)
	player.position = grid.cell_center(player.cell)
	_step_arena_ticks(root, player, 122)
	check_eq(hp_on_exit - player.get_current_hp(), 8, "after stepping out, Burn deals 4 ticks of 2 HP over 2.0s")
	check(not player.is_burning(), "Burn clears after 2.0s outside the puddle")
	_step_arena_ticks(root, player, 30)
	check_eq(hp_on_exit - player.get_current_hp(), 8, "no extra Burn tick after expiration")

	# Existing boss-style LavaZone behavior remains unchanged (2 dmg every 0.5s, no Burn).
	player.cell = Vector2i(2, 5)
	player.position = grid.cell_center(player.cell)
	var boss_lava := LavaZoneScript.new()
	check(boss_lava.setup(grid, Vector2i(7, 5), player, null)["ok"], "boss-style puddle setup")
	boss_lava.set_fixed_tick_managed(true)
	root.add_child(boss_lava)
	check(not boss_lava.apply_burn_on_contact, "default LavaZone keeps burn-on-contact disabled")
	_step_arena_ticks(root, player, 60)
	var hp_boss_start := player.get_current_hp()
	player.cell = Vector2i(7, 5)
	player.position = grid.cell_center(player.cell)
	_step_arena_ticks(root, player, 1)
	check_eq(hp_boss_start - player.get_current_hp(), 2, "boss-style LavaZone deals 2 dmg on entry")
	check(not player.is_burning(), "boss-style LavaZone does not apply Burn")
	_step_arena_ticks(root, player, 32)
	check_eq(hp_boss_start - player.get_current_hp(), 4, "boss-style LavaZone deals second 2 dmg tick after 0.5s")
