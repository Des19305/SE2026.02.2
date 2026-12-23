extends "res://tests/test_case.gd"
## FloorRoster decides which enemies, minions and boss each floor gets.

const MainScene := preload("res://main.tscn")
const BossScript := preload("res://scenes/enemies/boss.gd")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const SfxLibrary := preload("res://scripts/audio/sfx_library.gd")
const SoundManagerScript := preload("res://scripts/audio/sound_manager.gd")

## Stand-in for a floor-specific boss.
class CryptBoss extends Boss:
	pass

var main: Main


func after_each() -> void:
	FloorRoster.floors = FloorRoster.FLOORS
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
	main = null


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
	for floor_number in [1, 3, 9]:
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
	check_eq(EnemyScript.get_archetype_base_hp(EnemyScript.Archetype.CRYPT_GUARD), 38, "guard base HP")
	check_eq(EnemyScript.get_archetype_base_hp(EnemyScript.Archetype.BONE_ARCHER), 22, "archer base HP")
	var guard := EnemyScript.new()
	guard._set_archetype(EnemyScript.Archetype.CRYPT_GUARD)
	check_eq(guard.get_attack_range(), 1, "crypt guard fights in melee")
	check_eq(guard.get_attack_damage(), 14, "crypt guard has a heavy melee attack")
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
	for sound in ["crypt_guard_swing", "bone_archer_shot", "bone_archer_impact", "crypt_guard_death", "bone_archer_death"]:
		check(SfxLibrary.NAMES.has(sound) and SfxLibrary.synthesize(sound) != null, "%s has synthesized audio" % sound)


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
