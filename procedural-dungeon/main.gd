extends Node2D
class_name Main

const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const ActiveCheckpointRepositoryScript := preload("res://scripts/run_management/active_checkpoint_repository.gd")
const ItemDatabaseScript := preload("res://scripts/inventory/item_database.gd")
const InventoryManagerScript := preload("res://scripts/inventory/inventory_manager.gd")
const EquipmentManagerScript := preload("res://scripts/inventory/equipment_manager.gd")
const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
const CombatDummyScript := preload("res://scripts/combat/combat_dummy.gd")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const BossScript := preload("res://scenes/enemies/boss.gd")
const FloorRosterScript := preload("res://scripts/progression/floor_roster.gd")
const PoisonPoolScript := preload("res://scenes/enemies/poison_pool.gd")
const LavaZoneScript := preload("res://scenes/enemies/lava_zone.gd")
const MoltenOrbScript := preload("res://scenes/enemies/molten_pursuit_orb.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const PlayerRunResetScript := preload(
	"res://scripts/run_management/player_run_reset.gd"
)
const HUDScene := preload("res://scenes/hud/hud.tscn")
const RoomEnemyCounter := preload("res://scripts/ui/room_enemy_counter.gd")
const MinimapScript := preload("res://scenes/ui/minimap.gd")
const DungeonGridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const DungeonRendererScript := preload(
	"res://scenes/dungeon/dungeon_renderer.gd"
)
const RoomGridGeneratorScript := preload(
	"res://scripts/generation/room_grid_generator.gd"
)
const SeedUtilsScript := preload("res://scripts/generation/seed_utils.gd")
const RoomTypesScript := preload("res://scripts/rooms/room_types.gd")
const RoomControllerScript := preload("res://scripts/rooms/room_controller.gd")
const TreasureChestScript := preload("res://scripts/rooms/treasure_chest.gd")
const TreasureLootScript := preload("res://scripts/inventory/treasure_loot.gd")
const TreasureChoiceScript := preload("res://scripts/loot/treasure_choice.gd")
const RoomObstaclesScript := preload("res://scripts/rooms/room_obstacles.gd")
const SpikeTrapsScript := preload("res://scripts/rooms/spike_traps.gd")
const InventoryUIScene := preload("res://scenes/ui/inventory_ui.tscn")
const HotbarUIScene := preload("res://scenes/ui/hotbar_ui.tscn")
const ResultPopupScene := preload("res://scenes/ui/result_popup.tscn")
const StoryLayerScript := preload("res://scripts/ui/story_layer.gd")
const ChestLootUIScene := preload("res://scenes/ui/chest_loot_ui.tscn")
const ShopUIScene := preload("res://scenes/ui/shop_ui.tscn")
const PauseMenuScene := preload("res://scenes/ui/pause_menu.tscn")
const SettingsUIScene := preload("res://scenes/ui/settings_ui.tscn")
const SettingsUIScript := preload("res://scenes/ui/settings_ui.gd")
const SoundManagerScript := preload("res://scripts/audio/sound_manager.gd")
const UISoundControllerScript := preload("res://scripts/ui/ui_sound_controller.gd")
const ScreenTransitionScript := preload("res://scripts/ui/screen_transition.gd")
const RoomRewardManagerScript := preload("res://scripts/loot/room_reward_manager.gd")
const DamageNumberScript := preload("res://scenes/ui/damage_number.gd")
const StaircaseScript := preload("res://scenes/dungeon/staircase.gd")
const FloorTutorialScript := preload("res://scripts/visuals/floor_tutorial.gd")
const HitEffectsScript := preload("res://scripts/visuals/hit_effects.gd")
const ScreenShakeScript := preload("res://scripts/visuals/screen_shake.gd")
const CombatVfxScript := preload("res://scripts/visuals/combat_vfx.gd")
const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")
const CameraDirectorScript := preload("res://scripts/visuals/camera_director.gd")
const ActiveSkillsScript := preload("res://scripts/combat/active_skills.gd")
const RangerSkillsScript := preload("res://scripts/combat/ranger_skills.gd")
const WarriorSkillsScript := preload("res://scripts/combat/warrior_skills.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")

## A new floor was built: floor 1 at run start, later floors after the stairs.
signal floor_changed(floor_number: int, floor_count: int)

var run_manager
var item_database: ItemDatabase
var player: Player
var combat_manager
var _combat_targets_by_cell: Dictionary = {}
## Enemies sharing a cell with another entity (a Rusher mid-charge). The cell map
## holds one entity per cell, so they are tracked here to keep ticking.
var _overlapping_enemies: Dictionary = {}
var _combat_group: Array = []
var _combat_end_timer: float = 0.0
var _combat_end_countdown_active: bool = false
var _clearing_combat_targets: bool = false
var _damage_numbers: Array = []
var inventory_manager: InventoryManager
var equipment_manager: EquipmentManager
var player_run_reset: PlayerRunReset
var hud
var room_enemy_counter: RoomEnemyCounter
var dungeon_grid: DungeonGrid
var dungeon_renderer: DungeonRenderer
var dungeon_camera: Camera2D
var inventory_ui
var hotbar_ui
var result_popup
var chest_loot_ui
var shop_ui: ShopUI
var level_progress := LevelProgress.new()
var level_up_ui: LevelUpUI
## Treasure chest whose cards LevelUpUI is showing, null during a level up.
var _open_core_chest: TreasureChest = null
var shop_merchant: ShopMerchant
var pause_menu
var settings_ui: SettingsUIScript
var ui_layer: CanvasLayer
var minimap: MinimapScript
## Sound effects and room-clear rewards (Issue #69).
var sound_manager
var room_reward_manager
## Death fade and dust above the actors.
var hit_effects
## Camera shake; its offset goes on the camera each frame (visual only).
var screen_shake
## Deterministic fixed-tick hitstop and input buffer.
var hitstop_controller: HitstopController
var camera_director: CameraDirector
var _attack_blocked_until_release := false
var boss: Node = null
var _boss_minions: Array = []
var _pending_defeated_boss: Node = null
var _player_defeat_handled := false
var _boss_defeat_handled := false
var _boss_victory_recorded := false
var _pending_run_result := {}
var _result_reveal_pending := false
var _pending_boss_victory_retry := false
var _boss_victory_retry_timer: float = 0.0
const BOSS_VICTORY_RETRY_INTERVAL: float = 0.25
var play_time_seconds: float = 0.0
var enemies_defeated: int = 0
var items_collected: int = 0
var _counted_enemy_death_ids: Dictionary = {}
## Room & Map state of the current run (rebuilt on every run start).
var room_controller = null
var room_types: Array = []
var treasure_chests: Array[TreasureChest] = []
## RoomObstacles.build() entries; crates get "broken": true when destroyed.
var room_obstacles: Array = []
## cell -> entry of room_obstacles, for live (unbroken) obstacles only.
var _obstacle_at: Dictionary = {}
## SpikeTraps node (child of the renderer, under the player): rhythmic floor spikes.
var spike_traps: SpikeTraps
## room index -> Array of enemies, kept dormant until the player enters the room.
var _enemies_by_room: Dictionary = {}
## room index -> {"phase": int, "wave1_remaining": int, "wave2_remaining": int}
var _wave_states_by_room: Dictionary = {}
var _wave_run_seed: int = 0
var _camera_tween: Tween = null
var _room_grid_run := false
## Room used for the follow view's fog; -1 in a passage or floor overview.
var _camera_room := -1
var _camera_focus_rect := Rect2i()
var _follow_view_overview := false
var _overview_held := false
## True once the camera is zoomed in on the player and following them.
var _camera_follow := false

const ROOM_ZOOM_TIME := 0.35
const DOORWAY_ZOOM_TIME := 0.3
const FLOOR_INTRO_HOLD := 0.9
## Time eases down before the core cards open and back up once one is picked.
const CORE_SLOWDOWN_SECONDS := 0.32
const CORE_SLOWDOWN_MAX_SECONDS := 1.0
const CORE_SPEEDUP_SECONDS := 0.30
const CORE_SLOWEST := 0.06
## Folder for run records. Set it before the node enters the tree (tests use a
## temporary folder); _ready() passes it to RunManager before the first run.
var records_dir := "user://runs"
var settings_path := SettingsUIScript.DEFAULT_SETTINGS_PATH
var load_user_settings_on_ready: bool = DisplayServer.get_name() != "headless"

## Screen height kept free for the hotbar at the bottom (see hotbar_ui.tscn).
const HOTBAR_RESERVED_HEIGHT := CameraDirectorScript.HOTBAR_RESERVED_HEIGHT
const COMBAT_END_GRACE_PERIOD: float = 3.0
const SPAWN_RNG_SALT: int = 104729
const WAVE_RNG_SALT: int = 3_578_569
const FIXED_TICK_HZ: float = 60.0
const FIXED_TICK_SECONDS: float = 1.0 / FIXED_TICK_HZ
const ARROW_POISON_INTERVAL_TICKS := 30
const ARROW_POISON_TICKS := 3
const MAX_FIXED_STEPS_PER_FRAME: int = 10
const ACTION_BUFFER_TICKS: int = 8

var tick_counter: int = 0
var current_tick: int = 0
var _tick_accumulator: float = 0.0
var _tick_lagging: bool = false
var _replay_mode: bool = false
var story: StoryLayerScript = null
var _continue_fast_forwarding: bool = false
var _continue_prev_sfx_suppressed: bool = false
var _continue_sfx_suppression_active: bool = false
var _replay_inputs_by_tick: Array = []
## Actions of the replayed record, applied at the start of their tick.
var _replay_actions: Array = []
var _next_replay_action := 0
var _applying_replay_action := false
var _attack_pressed_pending: bool = false
var _movement_pressed_pending := Vector2i.ZERO
var _melee_buffer_ticks := 0
var _dash_buffer_ticks := 0
var _arrow_poison_by_target: Dictionary = {}
var _arrow_rain_zones: Array[Dictionary] = []
var _applying_poison_damage: bool = false
var _in_fixed_tick: bool = false
var _dash_pressed_pending: bool = false
var _skills_pressed_pending: Array[StringName] = []
var _live_input_override_active: bool = false
var _live_input_override_direction: Vector2i = Vector2i.ZERO
var _live_input_override_dash: bool = false
var _live_input_override_aim: Vector2i = Vector2i.ZERO
var _live_input_override_has_aim: bool = false
var _live_input_override_aim_vec: Vector2 = Vector2.ZERO
var _live_input_override_skills: Array[StringName] = []

## Base room-grid configuration for explicit starts and the menu.
## Bosses on floors 1 and 2 open stairs down; the boss on floor 3 wins the run.
## New menu runs merge NEW_RUN_OPTIONS; explicit legacy starts keep this base.
const DEFAULT_RUN_CONFIG := {
	"layout": RoomGridGeneratorScript.LAYOUT,
	"grid_cols": 5,
	"grid_rows": 5,
	"room_width": 13,
	"room_height": 9,
	"min_rooms": 7,
	"max_rooms": 9,
	"min_boss_distance": 3,
	"corridor_length": 2,
	"corridor_width": 3,
	"variable_room_shapes": true,
	"shop_rooms": true,
	"floors": 3,
}
## Opt-in gameplay options for new games started through the menu.
## Upgrade cores replace shops and gear: "shop_rooms" stays on because it also
## controls enemy drops and the coin sweep that feed the level bar.
const NEW_RUN_OPTIONS := {"shop_rooms": true, "upgrade_cores": true, "merchants": false, "equipment": false}
## Difficulty added per floor after the first (floor 1 is unchanged).
const FLOOR_ENEMY_HP_STEP := 0.3
const FLOOR_ENEMY_DAMAGE_STEP := 0.15
const FLOOR_BOSS_HP_STEP := 0.3
## Extra enemies rolled per combat room for each floor after the first.
const FLOOR_EXTRA_ENEMIES := 1
## Share of max HP healed when the player takes the stairs.
const FLOOR_HEAL_FRACTION := 0.5

## Floor of the current run (1-based) and how many floors the run has.
var current_floor := 1
var floor_count := 1
## Stairs placed on the boss cell once a non-final boss dies (null otherwise).
var staircase: Node2D = null
## Controls written on the floor of the start room (floor 1 only).
var floor_tutorial: Node2D = null
var _floor_boss_cell := Vector2i(-1, -1)
var _descend_pending := false
## The world stands still while a floor change is hidden behind the black fade.
var _timeline_held := false
## True while _process drives the ticks, false when they are stepped by hand.
var _frame_driven := false
## Slow motion around the core cards (visual time only): seconds into the slow
## down before they open, and seconds left of the speed-up after the last pick.
var _core_slowdown := -1.0
var _core_speedup_left := 0.0
## Seed of the run started when main.tscn opens with no menu request.
const DEFAULT_START_SEED := 42
## Pass to start_run_with_seed() / queue_start_seed() to pick a random seed.
const RANDOM_SEED := -1
const _NO_QUEUED_SEED := -2

## Start-menu hand-off (B1): queue_start_seed() before changing scene to
## main.tscn; _ready() then starts that seed instead of DEFAULT_START_SEED.
static var _queued_start_seed: int = _NO_QUEUED_SEED
static var _queued_character: String = PlayerCharacters.DEFAULT_ID
static var _queued_continue: bool = false
static var _queued_continue_records_dir: String = ""

## When false, _ready() starts no run (a menu embedding main.tscn starts one
## itself with start_run_with_seed()). A queued seed still starts.
@export var auto_start_run := true
## BSP config kept for tests and for comparing the two layouts.
const STARTUP_RUN_CONFIG := {
	"width": 50,
	"height": 50,
	"min_rooms": 8,
	"max_rooms": 12,
	"min_room_size": 5,
	"max_room_size": 10,
}


func _ready() -> void:
	PlayerScript.ensure_attack_input_action()
	PlayerScript.ensure_dash_input_action()
	PlayerScript.ensure_skill_input_actions()
	run_manager = RunManagerScript.new()
	run_manager.records_dir = records_dir
	add_child(run_manager)

	item_database = ItemDatabaseScript.new()
	TreasureLootScript.register_default_items(item_database)
	_ensure_interact_input_action()

	dungeon_renderer = DungeonRendererScript.new()
	add_child(dungeon_renderer)

	# Same colour as the renderer's void, so zooming out never shows a grey edge.
	RenderingServer.set_default_clear_color(DungeonRendererScript.VOID_COLOR)
	dungeon_camera = Camera2D.new()
	add_child(dungeon_camera)
	dungeon_camera.make_current()

	# Added before the player so the spikes are drawn under it (fog stays on top).
	spike_traps = SpikeTrapsScript.new()
	spike_traps.name = "SpikeTraps"
	dungeon_renderer.add_child(spike_traps)

	player = PlayerScript.new()
	dungeon_renderer.add_child(player)
	# Main cập nhật hình nhân vật trước camera trong cùng khung hình.
	player.set_process(false)

	combat_manager = CombatManagerScript.new()
	add_child(combat_manager)
	player.setup_combat(combat_manager, _get_attack_target_at_cell)
	player.set_target_provider(_get_auto_target_candidates)
	player.set_target_visibility_checker(_is_target_in_explored_area)
	player.set_reticle_visibility_checker(dungeon_renderer.is_cell_visible_in_fog)

	hit_effects = HitEffectsScript.new()
	hit_effects.name = "HitEffects"
	dungeon_renderer.add_child(hit_effects)
	camera_director = CameraDirectorScript.new(dungeon_camera, self)
	screen_shake = camera_director.shake
	hitstop_controller = HitstopControllerScript.new()

	inventory_manager = InventoryManagerScript.new(item_database, run_manager)
	inventory_manager.can_change_items_checker = func() -> bool:
		return not _replay_mode or _applying_replay_action
	inventory_manager.action_done.connect(_on_run_action_done)
	equipment_manager = EquipmentManagerScript.new(
		item_database,
		inventory_manager,
		run_manager,
		player
	)
	equipment_manager.action_done.connect(_on_run_action_done)
	player_run_reset = PlayerRunResetScript.new(player, run_manager)
	hud = HUDScene.instantiate()
	add_child(hud)
	if hud is HUD:
		hud.setup(
			player,
			equipment_manager,
			inventory_manager,
			run_manager,
			combat_manager,
			null,
			item_database
		)
		var help_panel: Node = hud.get_help_panel()
		if help_panel != null:
			help_panel.panel_opened.connect(_on_help_panel_opened)

	story = StoryLayerScript.new()
	add_child(story)
	story.setup(records_dir, hud.get_node("MarginContainer"))

	run_manager.run_started.connect(_on_run_started)
	run_manager.run_ended.connect(_on_run_ended)
	run_manager.floor_started.connect(_on_floor_started)
	player.died.connect(_on_player_died)
	player.damaged.connect(_on_player_damaged)
	player.healed.connect(_on_player_healed)
	player.moved.connect(_on_player_moved)
	player.locked_door_bumped.connect(_on_locked_door_bumped)
	player.projectile_fired.connect(_on_player_projectile_fired)
	player.melee_swung.connect(_on_player_melee_swung)
	player.melee_dashed.connect(_on_player_melee_dashed)
	player.arrow_rain_cast.connect(_on_player_arrow_rain_cast)
	player.active_skill_attack_requested.connect(_on_player_active_skill_attack_requested)

	ui_layer = CanvasLayer.new()
	ui_layer.name = "InventoryAndHotbarUI"
	add_child(ui_layer)

	minimap = MinimapScript.new()
	minimap.name = "Minimap"
	ui_layer.add_child(minimap)
	room_enemy_counter = RoomEnemyCounter.new()
	room_enemy_counter.name = "RoomEnemyCounter"
	hud.add_child(room_enemy_counter)
	room_enemy_counter.setup(hud.get_node("MarginContainer"), minimap)

	inventory_ui = InventoryUIScene.instantiate()
	ui_layer.add_child(inventory_ui)
	inventory_ui.setup(inventory_manager, item_database, player, equipment_manager)

	hotbar_ui = HotbarUIScene.instantiate()
	ui_layer.add_child(hotbar_ui)
	hotbar_ui.setup(inventory_manager, item_database, player)
	if is_instance_valid(hud) and hud.has_method("bind_hotbar_ui"):
		hud.bind_hotbar_ui(hotbar_ui)
	hotbar_ui.can_use_checker = func() -> bool:
		return inventory_manager.can_change_items() and not _loot_modal_open() \
			and not _is_help_panel_open() \
			and not result_popup.visible and not _result_reveal_pending and not camera_director.intro_active
	hotbar_ui.action_done.connect(_on_run_action_done)
	hotbar_ui.use_failed.connect(_on_hotbar_use_failed)

	inventory_ui.set_hotbar_ui(hotbar_ui)
	inventory_ui.set_can_open_checker(
		func() -> bool:
			return not _replay_mode and not _result_reveal_pending and not camera_director.intro_active \
				and not _loot_modal_open() \
				and not _is_help_panel_open() \
				and not (is_instance_valid(pause_menu) and pause_menu.is_pause_open()) \
				and not (is_instance_valid(settings_ui) and settings_ui.is_panel_open()) \
				and not (is_instance_valid(result_popup) and result_popup.visible)
	)

	result_popup = ResultPopupScene.instantiate()
	ui_layer.add_child(result_popup)
	result_popup.replay_requested.connect(_on_result_popup_replay_requested)
	result_popup.retry_save_requested.connect(_save_pending_run_result)
	result_popup.new_run_requested.connect(_on_result_popup_new_run_requested)
	result_popup.back_to_menu_requested.connect(_on_result_popup_back_to_menu_requested)

	var pause_menu_layer := CanvasLayer.new()
	pause_menu_layer.name = "PauseMenuUILayer"
	pause_menu_layer.layer = 16
	add_child(pause_menu_layer)
	pause_menu = PauseMenuScene.instantiate()
	pause_menu_layer.add_child(pause_menu)
	pause_menu.continue_requested.connect(_on_pause_continue_requested)
	pause_menu.replay_requested.connect(_on_pause_replay_requested)
	pause_menu.back_to_menu_requested.connect(_on_pause_back_to_menu_requested)
	pause_menu.settings_requested.connect(_on_pause_settings_requested)
	pause_menu.escape_pressed.connect(handle_escape)

	var settings_layer := CanvasLayer.new()
	settings_layer.name = "SettingsUILayer"
	settings_layer.layer = 17
	add_child(settings_layer)
	settings_ui = SettingsUIScene.instantiate() as SettingsUIScript
	settings_layer.add_child(settings_ui)
	var settings_button := settings_ui.get_node_or_null("SettingsButton") as Button
	if settings_button != null:
		settings_button.visible = false
	var is_headless := DisplayServer.get_name() == "headless"
	if is_headless and settings_path == SettingsUIScript.DEFAULT_SETTINGS_PATH and not load_user_settings_on_ready:
		settings_ui.settings_path = ""
	else:
		settings_ui.settings_path = settings_path
	settings_ui.setup(player, load_user_settings_on_ready)
	camera_director.set_reduced_motion(settings_ui.is_reduced_motion_enabled())
	settings_ui.reduced_motion_changed.connect(camera_director.set_reduced_motion)
	dungeon_renderer.set_reduced_motion(settings_ui.is_reduced_motion_enabled())
	settings_ui.reduced_motion_changed.connect(dungeon_renderer.set_reduced_motion)
	player.set_reduced_motion(settings_ui.is_reduced_motion_enabled())
	settings_ui.reduced_motion_changed.connect(player.set_reduced_motion)
	settings_ui.panel_toggled.connect(_on_settings_panel_toggled)
	if not is_headless:
		player.set_live_mouse_aim_enabled(true)

	sound_manager = SoundManagerScript.new()
	add_child(sound_manager)
	sound_manager.watch_player(player)
	sound_manager.watch_combat(combat_manager)
	sound_manager.watch_run(run_manager)
	settings_ui.bind_sound_manager(sound_manager)
	if is_instance_valid(settings_ui):
		sound_manager.set_ui_sound_enabled(settings_ui.is_ui_sound_enabled())
		if not settings_ui.ui_sound_changed.is_connected(sound_manager.set_ui_sound_enabled):
			settings_ui.ui_sound_changed.connect(sound_manager.set_ui_sound_enabled)
	for ui_root in [inventory_ui, hotbar_ui, result_popup, pause_menu, settings_ui]:
		UISoundControllerScript.bind_root(ui_root, sound_manager)
	room_reward_manager = RoomRewardManagerScript.new()
	dungeon_renderer.add_child(room_reward_manager)
	dungeon_renderer.move_child(room_reward_manager, 0)  # drops under the player
	room_reward_manager.pickup_collected.connect(_on_reward_collected)
	room_reward_manager.coins_earned.connect(_on_coins_earned)
	room_reward_manager.potion_pickup_blocked.connect(_on_potion_pickup_blocked)
	room_reward_manager.potion_collected.connect(_on_potion_collected)
	room_reward_manager.is_cell_visible = dungeon_renderer.is_cell_visible_in_fog
	room_reward_manager.equipment_collected.connect(_on_equipment_collected)
	RoomRewardManagerScript.EquipmentRewards.register_all(item_database)
	room_reward_manager.inventory_manager = inventory_manager
	if is_instance_valid(hud) and hud.has_method("bind_reward_manager"):
		hud.bind_reward_manager(room_reward_manager)

	var chest_ui_layer := CanvasLayer.new()
	chest_ui_layer.name = "ChestLootUILayer"
	chest_ui_layer.layer = 15
	add_child(chest_ui_layer)
	chest_loot_ui = ChestLootUIScene.instantiate()
	chest_ui_layer.add_child(chest_loot_ui)
	chest_loot_ui.setup(inventory_manager, item_database)
	chest_loot_ui.closed_ui.connect(_update_chest_prompt)
	chest_loot_ui.items_taken.connect(_on_chest_items_taken)
	chest_loot_ui.player = player
	chest_loot_ui.reward_manager = room_reward_manager
	chest_loot_ui.offer_taken.connect(_on_chest_offer_taken)
	chest_loot_ui.action_done.connect(_on_run_action_done)
	UISoundControllerScript.bind_root(chest_loot_ui, sound_manager)
	_setup_shop_ui(chest_ui_layer)
	level_up_ui = preload("res://scenes/ui/level_up_ui.tscn").instantiate()
	chest_ui_layer.add_child(level_up_ui)
	level_up_ui.choice_selected.connect(_on_core_card_selected)
	level_up_ui.pause_requested.connect(handle_escape)
	level_up_ui.set_reduced_motion(settings_ui.is_reduced_motion_enabled())
	settings_ui.reduced_motion_changed.connect(level_up_ui.set_reduced_motion)
	level_up_ui.card_landed.connect(sound_manager.play_ui.bind("core_card"))
	level_up_ui.card_picked.connect(sound_manager.play_ui.bind("core_pick"))
	UISoundControllerScript.bind_root(level_up_ui, sound_manager)
	hud.bind_level_progress(level_progress)
	for part in [hud, room_reward_manager]:
		part.set_reduced_motion(settings_ui.is_reduced_motion_enabled())
		settings_ui.reduced_motion_changed.connect(part.set_reduced_motion)

	if has_queued_continue():
		var override_dir := _queued_continue_records_dir
		take_queued_continue()
		if not override_dir.is_empty():
			records_dir = override_dir
			if run_manager != null:
				run_manager.records_dir = override_dir
			if story != null and is_instance_valid(hud):
				story.setup(records_dir, hud.get_node("MarginContainer"))
		var continue_result := continue_from_checkpoint()
		if not bool(continue_result.get("ok", false)) and is_instance_valid(hud) and hud.has_method("show_loot_status"):
			hud.show_loot_status(str(continue_result.get("error", "Unable to continue run")))
	elif has_queued_start_seed():
		var queued_character := _queued_character
		start_run_with_seed(take_queued_start_seed(), queued_character, true)
	elif auto_start_run:
		start_run(DEFAULT_START_SEED, DEFAULT_RUN_CONFIG)


func _input(event: InputEvent) -> void:
	if _is_help_panel_open() or (is_instance_valid(level_up_ui) and level_up_ui.is_open()):
		return
	if _result_reveal_pending:
		get_viewport().set_input_as_handled()
		return
	if camera_director != null and camera_director.intro_active:
		get_viewport().set_input_as_handled()
		if event is InputEventKey and event.keycode == KEY_TAB and not event.pressed:
			_overview_held = false
		if (event is InputEventKey or event is InputEventMouseButton) \
				and event.is_pressed() and not event.is_echo():
			_finish_boss_intro()
		return
	if _attack_blocked_until_release and event.is_action_released("attack") \
			and not Input.is_action_pressed("attack"):
		_attack_blocked_until_release = false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed \
			and ((is_instance_valid(hotbar_ui) and hotbar_ui.is_pointer_over_slot(event.position)) \
			or _is_pointer_over_help_toggle_button(event.position)):
		_attack_blocked_until_release = true
		_attack_pressed_pending = false
		_melee_buffer_ticks = 0
	# M toggles the minimap (room-grid runs).
	if minimap != null and is_room_grid_run() and event.is_action_pressed("toggle_minimap"):
		get_viewport().set_input_as_handled()
		minimap.visible = not minimap.visible


## Opens the Inventory with R while the game runs. InventoryUI only processes
## input while the tree is paused (PROCESS_MODE_WHEN_PAUSED), so it handles the
## closing R itself and this handler handles the opening one.
func _unhandled_input(event: InputEvent) -> void:
	if _is_help_panel_open():
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_close_help_panel()
			get_viewport().set_input_as_handled()
		return
	if not _pending_run_result.is_empty() or _result_reveal_pending or camera_director.intro_active or _loot_modal_open():
		return
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_RIGHT \
				and mouse_event.pressed \
				and not mouse_event.is_echo() \
				and not _replay_mode:
			_dash_pressed_pending = true
			get_viewport().set_input_as_handled()
			return
	if not (event is InputEventKey):
		if event.is_action_pressed("attack") and not _replay_mode:
			_attack_pressed_pending = true
			get_viewport().set_input_as_handled()
		return

	var key_event := event as InputEventKey
	if key_event.pressed and not key_event.echo and not _replay_mode:
		var key := key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode
		var direction := PlayerScript.combine_direction_inputs(
			key in [KEY_W, KEY_UP], key in [KEY_S, KEY_DOWN],
			key in [KEY_A, KEY_LEFT], key in [KEY_D, KEY_RIGHT]
		)
		if direction != Vector2i.ZERO:
			var held := _read_movement_input()
			_movement_pressed_pending = held if held != Vector2i.ZERO else direction
	if key_event.is_action_pressed("attack") and not key_event.echo and not _replay_mode:
		_attack_pressed_pending = true
		get_viewport().set_input_as_handled()
		return
	# Hold Tab to zoom out over the whole floor (room-grid runs).
	if key_event.keycode == KEY_TAB and not key_event.echo and is_room_grid_run():
		get_viewport().set_input_as_handled()
		set_floor_overview(key_event.pressed)
		return
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_ESCAPE:
		if _is_help_panel_open():
			_close_help_panel()
			get_viewport().set_input_as_handled()
			return
		if _loot_modal_open():
			return
		if is_instance_valid(inventory_ui) and inventory_ui.is_inventory_open():
			return
		if is_instance_valid(result_popup) and result_popup.visible:
			return
		get_viewport().set_input_as_handled()
		handle_escape()
		return
	if key_event.keycode == KEY_R:
		if inventory_ui == null:
			return
		get_viewport().set_input_as_handled()
		if _loot_modal_open() or _is_help_panel_open():
			return
		inventory_ui.toggle_inventory()
	elif (key_event.is_action_pressed("skill_1") or key_event.keycode == KEY_Q) and not _replay_mode:
		if _loot_modal_open() or _is_help_panel_open() or (is_instance_valid(inventory_ui) and inventory_ui.is_inventory_open()):
			return
		_queue_pending_skill(ActiveSkillsScript.FAN_SHOT_ID)
		get_viewport().set_input_as_handled()
	elif (key_event.is_action_pressed("skill_2") or key_event.keycode == KEY_E) and not _replay_mode:
		if _loot_modal_open() or _is_help_panel_open() or (is_instance_valid(inventory_ui) and inventory_ui.is_inventory_open()):
			return
		_queue_pending_skill(ActiveSkillsScript.EXPLOSIVE_ARROW_ID)
		get_viewport().set_input_as_handled()
	elif (key_event.is_action_pressed("skill_3") or key_event.keycode == KEY_C) and not _replay_mode:
		if _loot_modal_open() or _is_help_panel_open() or (is_instance_valid(inventory_ui) and inventory_ui.is_inventory_open()):
			return
		_queue_pending_skill(ActiveSkillsScript.skill_id_for_key(KEY_C, player.player_class))
		get_viewport().set_input_as_handled()
	elif (event.is_action_pressed("interact") or key_event.keycode == KEY_F) and not _replay_mode:
		get_viewport().set_input_as_handled()
		if _is_help_panel_open() or (is_instance_valid(inventory_ui) and inventory_ui.is_inventory_open()):
			return
		if not try_interact_with_shop().get("ok", false):
			try_interact_with_chest()
	elif key_event.keycode == KEY_T and _can_toggle_test_target():
		get_viewport().set_input_as_handled()
		toggle_test_target_in_front()
	elif sound_manager != null and key_event.keycode in [KEY_N, KEY_MINUS, KEY_EQUAL]:
		get_viewport().set_input_as_handled()
		if key_event.keycode == KEY_N:
			sound_manager.toggle_mute()
		else:
			sound_manager.change_volume(1 if key_event.keycode == KEY_EQUAL else -1)


func _queue_pending_skill(skill_id: StringName) -> void:
	var id := ActiveSkillsScript.normalize_skill_id(skill_id)
	if id != &"" and not _skills_pressed_pending.has(id):
		_skills_pressed_pending.append(id)


func _on_hotbar_use_failed(error: String) -> void:
	var message_keys := {
		"slot_empty": "hud.hotbar_slot_empty",
		"hp_full": "hud.hotbar_hp_full",
		"item_unavailable": "hud.hotbar_item_unavailable",
		"item_not_owned": "hud.hotbar_item_unavailable",
		"close_inventory": "hud.hotbar_close_inventory",
	}
	if message_keys.has(error) and not _replay_mode:
		hud.show_loot_status(L10nScript.t(message_keys[error]))


func _on_coins_earned(amount: int) -> void:
	if player.cores_enabled:
		level_progress.add(amount)
		if _story_can_speak():
			story.hint_once("coin")


func _on_reward_collected(kind: int, _amount: int) -> void:
	if sound_manager != null:
		var heals: bool = kind in [RoomRewardManagerScript.RoomReward.Kind.HEART, RoomRewardManagerScript.RoomReward.Kind.POTION]
		sound_manager.play("heal" if heals else "coin")
	if kind in [
		RoomRewardManagerScript.RoomReward.Kind.HEART,
		RoomRewardManagerScript.RoomReward.Kind.POTION,
	]:
		items_collected += 1


func _on_potion_collected(item_id: String) -> void:
	_auto_assign_consumable(item_id)
	if is_instance_valid(hud):
		var definition: ItemData = item_database.get_item_definition(item_id)["definition"]
		hud.show_loot_status(L10nScript.t("hud.pickup_item", [HudIcons.item_info(item_id, definition)[0]]))


func _auto_assign_consumable(item_id: String) -> void:
	if _shops_enabled():
		hotbar_ui.auto_assign(item_id)


func _on_equipment_collected(_item_id: String) -> void:
	items_collected += 1


func _on_potion_pickup_blocked() -> void:
	if is_instance_valid(hud):
		hud.show_loot_status(L10nScript.t("hud.bag_full"))


func _process(delta: float) -> void:
	HitstopControllerScript.visual_scale = 1.0
	if get_tree().paused:
		_tick_accumulator = 0.0
		return
	if _timeline_held:
		_tick_accumulator = 0.0
		player.advance_visual_frame(delta, delta)
		_update_follow_camera(delta)
		return
	if camera_director.intro_active:
		_tick_accumulator = 0.0
		player.advance_visual_frame(delta, delta)
		_advance_boss_intro(delta)
		if not camera_director.intro_active:
			_finish_boss_intro()
		_refresh_camera_aim_visual()
		return
	var frame_delta := delta
	delta *= _advance_core_time_scale(delta)
	if get_tree().paused:
		_tick_accumulator = 0.0
		return
	var run_active: bool = run_manager.current_run.get("status", "") == "in_progress" \
		and _pending_run_result.is_empty()
	var tick_budget := camera_director.tick_delta(delta, run_active)
	var visual_remaining := delta
	var held_time := 0.0
	var previous_accumulator := _tick_accumulator
	_tick_accumulator += tick_budget
	var steps_this_frame: int = 0
	var hit_budget: bool = false
	while _tick_accumulator + 0.0000001 >= FIXED_TICK_SECONDS:
		if steps_this_frame >= MAX_FIXED_STEPS_PER_FRAME:
			_tick_lagging = true
			hit_budget = true
			break
		# Nội suy đến ranh giới từng tick, kể cả khi phải bù nhiều tick.
		var until_tick := maxf(FIXED_TICK_SECONDS * (steps_this_frame + 1) - previous_accumulator, 0.0)
		var visual_slice := 0.0
		if tick_budget > 0.0:
			visual_slice = clampf(delta * until_tick / tick_budget - (delta - visual_remaining), 0.0, visual_remaining)
		# A tick that hitstop will swallow must not move the picture either.
		var held := _is_picture_held()
		if held:
			held_time += visual_slice
		player.advance_visual_movement(0.0 if held else visual_slice)
		visual_remaining -= visual_slice
		_tick_accumulator -= FIXED_TICK_SECONDS
		_frame_driven = true
		advance_fixed_tick()
		_frame_driven = false
		steps_this_frame += 1
		# Let the entry tick finish, then freeze the timeline until the pan ends.
		if camera_director.intro_active or get_tree().paused or _timeline_held:
			_tick_accumulator = 0.0
			break
	_tick_lagging = hit_budget
	if _is_picture_held():
		held_time += visual_remaining
		visual_remaining = 0.0
	var visual_delta := maxf(delta - held_time, 0.0)
	# Children process after Main, so they read the scale of this same frame.
	if frame_delta > 0.0:
		HitstopControllerScript.visual_scale = visual_delta / frame_delta
	player.advance_visual_frame(visual_delta, visual_remaining, delta)
	if camera_director.intro_active:
		_refresh_camera_aim_visual()
		return
	_update_follow_camera(visual_delta)
	# Zero time keeps the kick at its peak while the jitter still rattles.
	_update_screen_shake(visual_delta)
	_refresh_camera_aim_visual()
	if _result_reveal_pending and camera_director.defeat_remaining <= 0.0:
		_reveal_run_result()


## True while hitstop should also hold every combat visual still. The boss defeat
## slow motion and a finished run own the picture themselves (a finished run no
## longer steps the hitstop, so holding there would never end).
func _is_picture_held() -> bool:
	return is_hitstop_active() and _pending_run_result.is_empty() \
		and camera_director.defeat_remaining <= 0.0


func _exit_tree() -> void:
	HitstopControllerScript.visual_scale = 1.0


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_clear_input_buffers()
	if what == NOTIFICATION_PAUSED and camera_director != null:
		camera_director.defeat_remaining = 0.0
		camera_director.look_offset = Vector2.ZERO
		screen_shake.reset()
		dungeon_camera.offset = Vector2.ZERO
		if _camera_follow and not camera_director.intro_active:
			camera_director.snap_follow(_camera_player_center(), get_follow_zoom())
		elif not is_room_grid_run() and not camera_director.intro_active:
			camera_director.update_static_frame()
		_reveal_run_result()


func _read_movement_input() -> Vector2i:
	var up := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var down := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	return PlayerScript.combine_direction_inputs(up, down, left, right)


func _clear_input_buffers() -> void:
	_movement_pressed_pending = Vector2i.ZERO
	_attack_pressed_pending = false
	_dash_pressed_pending = false
	_skills_pressed_pending.clear()
	_live_input_override_skills.clear()
	_melee_buffer_ticks = 0
	_dash_buffer_ticks = 0
	_live_input_override_dash = false


func _buffer_live_actions(held_attack: bool) -> Dictionary:
	var melee := player.is_melee()
	var frozen := is_hitstop_active()
	if _dash_pressed_pending:
		_dash_buffer_ticks = ACTION_BUFFER_TICKS
	if melee and (_attack_pressed_pending or (frozen and held_attack)):
		_melee_buffer_ticks = ACTION_BUFFER_TICKS
	var attack := not melee and (_attack_pressed_pending or held_attack)
	var dash := false
	if not frozen:
		dash = _dash_buffer_ticks > 0 and player.can_dash_next_tick()
		if melee and not dash:
			attack = (_melee_buffer_ticks > 0 or held_attack) and player.can_attack_next_tick(FIXED_TICK_SECONDS)
		_dash_buffer_ticks = 0 if dash else maxi(_dash_buffer_ticks - 1, 0)
		_melee_buffer_ticks = 0 if attack else maxi(_melee_buffer_ticks - 1, 0)
	_attack_pressed_pending = false
	_dash_pressed_pending = false
	return {"attack": attack, "dash": dash}


## Advances one deterministic gameplay tick. Rendering and UI continue to use _process.
func advance_fixed_tick() -> void:
	if get_tree().paused or camera_director.intro_active:
		return
	if not _pending_run_result.is_empty():
		# Keep the completed input timeline fixed while storage is unavailable.
		_advance_boss_victory_retry(FIXED_TICK_SECONDS)
		return
	if run_manager != null and run_manager.current_run.get("status", "") == "in_progress":
		play_time_seconds += FIXED_TICK_SECONDS

	var movement := Vector2i.ZERO
	var attack_pressed := false
	var dash_pressed := false
	var aim_dir := Vector2i.ZERO
	var tick_aim_input: Variant = null
	var skills_pressed: Array[StringName] = []

	if _replay_mode:
		if current_tick >= 0 and current_tick < _replay_inputs_by_tick.size():
			var recorded: Variant = _replay_inputs_by_tick[current_tick]
			if recorded is Dictionary:
				var move_value: Variant = recorded.get("move", {})
				if move_value is Dictionary:
					movement = Vector2i(
						int(move_value.get("x", 0)),
						int(move_value.get("y", 0))
					)
				elif move_value is Vector2i:
					movement = move_value as Vector2i
				attack_pressed = bool(recorded.get("attack", false))
				dash_pressed = bool(recorded.get("dash", false))
				var raw_recorded_skills: Variant = recorded.get("skills", [])
				if raw_recorded_skills is Array:
					for raw_skill in (raw_recorded_skills as Array):
						var skill_id := ActiveSkillsScript.normalize_skill_id(raw_skill)
						if skill_id != &"" and not skills_pressed.has(skill_id):
							skills_pressed.append(skill_id)
				var aim_value: Variant = recorded.get("aim", {})
				if aim_value is Dictionary:
					aim_dir = Vector2i(
						int(aim_value.get("x", 0)),
						int(aim_value.get("y", 0))
					)
				elif aim_value is Vector2i:
					aim_dir = aim_value as Vector2i
				if player != null and is_instance_valid(player):
					player.set_auto_target_enabled(bool(recorded.get("auto_aim", false)))
					if recorded.has("aim_assist"):
						player.set_aim_assist_mode(str(recorded.get("aim_assist", PlayerScript.DEFAULT_AIM_ASSIST_MODE)))
				tick_aim_input = _extract_recorded_aim_input(recorded)
		if tick_aim_input == null and player != null and is_instance_valid(player):
			player.clear_explicit_aim_vector()
	else:
		if _live_input_override_active:
			movement = _live_input_override_direction
			dash_pressed = _live_input_override_dash
			_live_input_override_dash = false
			aim_dir = _live_input_override_aim
			if _live_input_override_has_aim:
				tick_aim_input = _live_input_override_aim_vec
			for skill_id in _live_input_override_skills:
				if not skills_pressed.has(skill_id):
					skills_pressed.append(skill_id)
			_live_input_override_skills.clear()
		else:
			movement = _read_movement_input()
			if _movement_pressed_pending != Vector2i.ZERO:
				movement = _movement_pressed_pending
		_movement_pressed_pending = Vector2i.ZERO
		var held_attack := false if _live_input_override_active else Input.is_action_pressed("attack")
		if _attack_blocked_until_release:
			_attack_blocked_until_release = Input.is_action_pressed("attack")
			held_attack = false
		if (
			held_attack
			and not _attack_pressed_pending
			and is_instance_valid(settings_ui)
			and settings_ui.is_pointer_over_ui()
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
			and not Input.is_physical_key_pressed(KEY_SPACE)
		):
			held_attack = false
		if _live_input_override_active:
			# set_tick_input đã cung cấp lệnh tick trực tiếp.
			attack_pressed = _attack_pressed_pending
			_attack_pressed_pending = false
		else:
			var actions := _buffer_live_actions(held_attack)
			attack_pressed = actions["attack"]
			dash_pressed = actions["dash"]
			for skill_id in _skills_pressed_pending:
				if not skills_pressed.has(skill_id):
					skills_pressed.append(skill_id)
		_skills_pressed_pending.clear()
		if tick_aim_input == null and player != null and is_instance_valid(player):
			player.clear_explicit_aim_vector()

	if _replay_mode:
		_apply_replay_actions(current_tick)

	# Live free mouse aim is sampled once per tick, before the Player acts, so the
	# recorded vector is exactly what the Player uses and replay matches.
	if not _replay_mode and tick_aim_input == null and player != null and is_instance_valid(player):
		tick_aim_input = player.sample_live_mouse_aim()
	if run_manager != null:
		var recorded_aim_vec := Vector2.ZERO
		if tick_aim_input is Vector2:
			recorded_aim_vec = tick_aim_input
		elif tick_aim_input is Vector2i:
			recorded_aim_vec = Vector2(tick_aim_input as Vector2i)
		var recorded_auto_aim := player != null and is_instance_valid(player) and player.is_auto_target_enabled()
		var recorded_aim_assist := player.get_aim_assist_mode() if (player != null and is_instance_valid(player)) else PlayerScript.DEFAULT_AIM_ASSIST_MODE
		var recorded_skills: Array[String] = []
		for skill_id in skills_pressed:
			recorded_skills.append(String(skill_id))
		var recorded_payload := {
			"move": {"x": movement.x, "y": movement.y},
			"attack": attack_pressed,
			"dash": dash_pressed,
			"aim": {"x": aim_dir.x, "y": aim_dir.y},
			"aim_vec": recorded_aim_vec,
			"auto_aim": recorded_auto_aim,
			"aim_assist": recorded_aim_assist,
		}
		if not recorded_skills.is_empty():
			recorded_payload["skills"] = recorded_skills
		var recorded_ok: bool = run_manager.record_input(
			current_tick,
			recorded_payload
		)
		if recorded_ok and not _replay_mode and _shops_enabled() and tick_aim_input != null:
			# Use the serialized aim on new runs, so live and disk replay agree even
			# for off-axis scripted input close to a quantization boundary.
			tick_aim_input = _extract_recorded_aim_input(run_manager.current_run["inputs_by_tick"][current_tick])

	if hitstop_controller != null:
		if hitstop_controller.is_active():
			hitstop_controller.buffer_input(
				movement,
				attack_pressed,
				dash_pressed,
				aim_dir,
				tick_aim_input,
				skills_pressed
			)
			hitstop_controller.step_tick()
			player.step_speed_boost_tick()
			tick_counter += 1
			current_tick = tick_counter
			_maybe_open_level_up()
			return
		if hitstop_controller.has_buffered_input():
			var buffered: Dictionary = hitstop_controller.consume_buffered_input()
			if movement == Vector2i.ZERO and buffered["movement"] != Vector2i.ZERO:
				movement = buffered["movement"]
			attack_pressed = attack_pressed or bool(buffered["attack"])
			dash_pressed = dash_pressed or bool(buffered["dash"])
			if aim_dir == Vector2i.ZERO and buffered["aim_dir"] != Vector2i.ZERO:
				aim_dir = buffered["aim_dir"]
			if tick_aim_input == null and bool(buffered["has_aim_input"]):
				tick_aim_input = buffered["aim_input"]
			for buffered_skill in buffered.get("skills", []):
				var skill_id := ActiveSkillsScript.normalize_skill_id(buffered_skill)
				if skill_id != &"" and not skills_pressed.has(skill_id):
					skills_pressed.append(skill_id)

	_in_fixed_tick = true
	if player != null and is_instance_valid(player):
		player.step_tick(
			FIXED_TICK_SECONDS,
			movement,
			attack_pressed,
			dash_pressed,
			aim_dir,
			tick_aim_input,
			skills_pressed
		)
		if spike_traps != null:
			spike_traps.step_tick(current_tick, player)

	_step_arrow_poison()
	_step_arrow_rain_zones()
	if is_inside_tree():
		# The SceneTree group can also contain shots from other runs.
		for projectile in get_tree().get_nodes_in_group("projectiles"):
			if is_ancestor_of(projectile) and projectile.has_method("step_tick"):
				projectile.step_tick(FIXED_TICK_SECONDS)

	if is_inside_tree():
		for pool in get_tree().get_nodes_in_group(PoisonPoolScript.GROUP_NAME):
			if not is_instance_valid(pool) or pool.is_queued_for_deletion():
				continue
			var remaining: Variant = pool.get("_remaining")
			if remaining is float and float(remaining) <= 0.0:
				continue
			if pool.has_method("step_tick"):
				pool.step_tick(FIXED_TICK_SECONDS)
		for lava in get_tree().get_nodes_in_group(LavaZoneScript.GROUP_NAME):
			if is_instance_valid(lava) and not lava.is_queued_for_deletion() and lava.has_method("step_tick"):
				lava.step_tick(FIXED_TICK_SECONDS)
		for orb in get_tree().get_nodes_in_group(MoltenOrbScript.GROUP_NAME):
			if is_instance_valid(orb) and not orb.is_queued_for_deletion() and orb.has_method("step_tick"):
				orb.step_tick(FIXED_TICK_SECONDS)

	var enemy_targets: Array = []
	var enemy_target_ids: Dictionary = {}
	for target in _combat_targets_by_cell.values():
		if is_instance_valid(target) and target.has_method("step_tick"):
			var target_id: int = target.get_instance_id()
			if not enemy_target_ids.has(target_id):
				enemy_target_ids[target_id] = true
				enemy_targets.append(target)
	# Registry anomalies must not remove a living enemy from fixed-tick AI.
	# The combat group is an ownership fallback for targets temporarily absent
	# from _combat_targets_by_cell.
	for target in _combat_group:
		if is_instance_valid(target) and target.has_method("step_tick"):
			var target_id: int = target.get_instance_id()
			if not enemy_target_ids.has(target_id):
				enemy_target_ids[target_id] = true
				enemy_targets.append(target)
	# Room arrays cover living enemies while a room/occupancy registry is in
	# transition. Dormant enemies are skipped by process mode.
	for room_enemies in _enemies_by_room.values():
		for target in room_enemies:
			if is_instance_valid(target) and target.has_method("step_tick"):
				if target.process_mode != Node.PROCESS_MODE_DISABLED:
					var target_id: int = target.get_instance_id()
					if not enemy_target_ids.has(target_id):
						enemy_target_ids[target_id] = true
						enemy_targets.append(target)
	# An overlapping Rusher can also be outside the room and combat registries.
	for target in _overlapping_enemies:
		if is_instance_valid(target) and not enemy_target_ids.has(target.get_instance_id()):
			enemy_targets.append(target)
	# Bosses can already be listed in the room or combat group.
	if is_instance_valid(boss):
		if boss.has_method("set_intro_locked"):
			boss.set_intro_locked(camera_director != null and camera_director.intro_active)
		if not enemy_target_ids.has(boss.get_instance_id()):
			enemy_targets.append(boss)
	for enemy_target in enemy_targets:
		if is_instance_valid(enemy_target) and enemy_target.has_method("step_tick"):
			if enemy_target.process_mode != Node.PROCESS_MODE_DISABLED:
				enemy_target.step_tick(FIXED_TICK_SECONDS)

	advance_combat_timer(FIXED_TICK_SECONDS)
	if room_reward_manager != null:
		room_reward_manager.collect_cleared_room_coins()
	if _shops_enabled() and _boss_defeat_handled and is_last_floor() and not _boss_victory_recorded and not _player_defeat_handled:
		_finish_run(true, "boss defeated")
	_in_fixed_tick = false
	# Stairs are taken at the end of the tick the player stepped on them, so
	# live play and replay switch floors on the same tick.
	if _descend_pending:
		if _frame_driven:
			# The tick is finished behind the black screen; no tick runs before that.
			_timeline_held = true
			ScreenTransitionScript.run_covered(get_tree(), _finish_descend_tick)
			return
		descend_stairs()
	_finish_tick()


func _finish_descend_tick() -> void:
	descend_stairs()
	# Still a live tick: a level up waits for the picture instead of opening in the dark.
	_frame_driven = true
	_finish_tick()
	_frame_driven = false
	_hold_until_revealed()


func _finish_tick() -> void:
	_retry_pending_room_waves()
	tick_counter += 1
	current_tick = tick_counter
	_maybe_open_level_up()


## Keeps the world and the camera intro still until the black screen lifts.
## Does nothing when no transition covers the screen.
func _hold_until_revealed() -> void:
	var overlay := ScreenTransitionScript.covering_overlay(get_tree())
	_timeline_held = overlay != null
	if overlay == null:
		return
	if _camera_tween != null:
		_camera_tween.pause()
	if not overlay.revealing.is_connected(_on_transition_revealing):
		overlay.revealing.connect(_on_transition_revealing, CONNECT_ONE_SHOT)


func _on_transition_revealing() -> void:
	_timeline_held = false
	if _camera_tween != null:
		_camera_tween.play()


## Speed of the rendered frame around the core cards. Fewer ticks run per
## second, but every tick stays the same, so replays are not affected.
func _advance_core_time_scale(delta: float) -> float:
	if _core_slowdown >= 0.0:
		_core_slowdown += delta
		# The last coins land and fill the bar before the cards cover it.
		if _core_slowdown >= CORE_SLOWDOWN_SECONDS \
				and (room_reward_manager.get_flying_coins() == 0 or _core_slowdown >= CORE_SLOWDOWN_MAX_SECONDS):
			_core_slowdown = -1.0
			_open_level_up_cards()
			return CORE_SLOWEST
		return lerpf(1.0, CORE_SLOWEST, smoothstep(0.0, 1.0, _core_slowdown / CORE_SLOWDOWN_SECONDS))
	if _core_speedup_left > 0.0:
		_core_speedup_left = maxf(_core_speedup_left - delta, 0.0)
		return lerpf(1.0, CORE_SLOWEST, smoothstep(0.0, 1.0, _core_speedup_left / CORE_SPEEDUP_SECONDS))
	return 1.0


## Compatibility aliases for fixed-tick callers and tests.
func step_fixed_tick(delta: float = FIXED_TICK_SECONDS) -> void:
	if delta <= 0.0:
		return
	var count := maxi(1, int(round(delta / FIXED_TICK_SECONDS)))
	for _i in range(count):
		advance_fixed_tick()


func advance_fixed_ticks(count: int) -> void:
	for _i in range(maxi(count, 0)):
		advance_fixed_tick()


func get_fixed_tick_count() -> int:
	return tick_counter


func is_hitstop_active() -> bool:
	return hitstop_controller != null and hitstop_controller.is_active()


func get_hitstop_ticks_remaining() -> int:
	return hitstop_controller.get_remaining_ticks() if hitstop_controller != null else 0


func get_fixed_tick_state() -> Dictionary:
	return {
		"tick": tick_counter,
		"accumulator": _tick_accumulator,
		"lagging": _tick_lagging,
		"replay": _replay_mode,
		"hitstop_ticks": get_hitstop_ticks_remaining(),
	}


func _extract_recorded_aim_input(recorded: Dictionary) -> Variant:
	if recorded.has("aim_vec"):
		var raw_vec: Variant = recorded.get("aim_vec")
		if raw_vec is Array and (raw_vec as Array).size() == 2:
			var arr := raw_vec as Array
			var vec := Vector2(float(arr[0]), float(arr[1]))
			if not vec.is_zero_approx():
				return vec.normalized()
		elif raw_vec is Vector2 and not (raw_vec as Vector2).is_zero_approx():
			return (raw_vec as Vector2).normalized()
	if recorded.has("aim_dir"):
		var raw_dir: Variant = recorded.get("aim_dir")
		if raw_dir is Vector2i and (raw_dir as Vector2i) != Vector2i.ZERO:
			return raw_dir as Vector2i
		if raw_dir is Dictionary:
			var dir_i := Vector2i(int(raw_dir.get("x", 0)), int(raw_dir.get("y", 0)))
			if dir_i != Vector2i.ZERO:
				return dir_i
	return null


## Scripted input helper used by tests and replay setup.
func set_tick_input(
	direction: Vector2i,
	attack_pressed: bool = false,
	dash_pressed: bool = false,
	aim_dir: Vector2i = Vector2i.ZERO,
	aim_input: Variant = null,
	skills_pressed: Array = []
) -> void:
	if _replay_mode:
		return
	_live_input_override_active = true
	_live_input_override_direction = direction
	_attack_pressed_pending = attack_pressed
	_live_input_override_dash = dash_pressed
	_live_input_override_skills.clear()
	for raw_skill in skills_pressed:
		var skill_id := ActiveSkillsScript.normalize_skill_id(raw_skill)
		if skill_id != &"" and not _live_input_override_skills.has(skill_id):
			_live_input_override_skills.append(skill_id)
	_live_input_override_aim = Vector2i(
		clampi(aim_dir.x, -1, 1),
		clampi(aim_dir.y, -1, 1)
	)
	if aim_input is Vector2 and not (aim_input as Vector2).is_zero_approx():
		_live_input_override_has_aim = true
		_live_input_override_aim_vec = (aim_input as Vector2).normalized()
	elif aim_input is Vector2i and (aim_input as Vector2i) != Vector2i.ZERO:
		_live_input_override_has_aim = true
		_live_input_override_aim_vec = Vector2(aim_input as Vector2i).normalized()
	else:
		_live_input_override_has_aim = false
		_live_input_override_aim_vec = Vector2.ZERO


func clear_tick_input() -> void:
	_clear_input_buffers()
	_live_input_override_active = false
	_live_input_override_direction = Vector2i.ZERO
	_live_input_override_has_aim = false
	_live_input_override_aim_vec = Vector2.ZERO
	_live_input_override_aim = Vector2i.ZERO
	if player != null and is_instance_valid(player):
		player.clear_explicit_aim_vector()


func set_replay_input_sequence(inputs_by_tick: Array, actions: Array = []) -> void:
	_clear_input_buffers()
	_replay_mode = true
	_replay_inputs_by_tick = inputs_by_tick.duplicate(true)
	_replay_actions = actions.duplicate(true)
	_next_replay_action = 0
	if player != null and is_instance_valid(player):
		player.set_replay_aim_locked(true)


func _advance_boss_victory_retry(delta: float) -> void:
	if not _pending_boss_victory_retry or _boss_victory_recorded or _player_defeat_handled:
		return
	_boss_victory_retry_timer -= delta
	if _boss_victory_retry_timer <= 0.0:
		_save_pending_run_result()


func advance_combat_timer(delta: float) -> void:
	if not _combat_end_countdown_active:
		return
	_combat_end_timer -= delta
	if _combat_end_timer <= 0.0:
		_combat_end_countdown_active = false
		_combat_end_timer = 0.0
		if player != null:
			player.end_combat()


func _on_run_started(run_seed: int, dungeon: Dictionary) -> void:
	if is_instance_valid(level_up_ui):
		level_up_ui.close_choices()
	_open_core_chest = null
	_core_slowdown = -1.0
	_core_speedup_left = 0.0
	_timeline_held = false
	level_progress.reset()
	_arrow_rain_zones.clear()
	_pending_run_result.clear()
	_result_reveal_pending = false
	clear_tick_input()
	_replay_mode = not run_manager.replay_source_record.is_empty()
	if player != null and is_instance_valid(player):
		player.set_replay_aim_locked(_replay_mode)
		if not _replay_mode and is_instance_valid(settings_ui):
			player.set_auto_target_enabled(settings_ui.is_auto_aim_enabled())
			player.set_aim_assist_mode(settings_ui.get_aim_assist_mode())
	if _replay_mode:
		set_replay_input_sequence(run_manager.current_run["inputs_by_tick"], run_manager.current_run["actions"])
	else:
		_replay_inputs_by_tick.clear()
		_replay_actions.clear()
		_next_replay_action = 0
	if is_instance_valid(inventory_ui) and inventory_ui.is_inventory_open():
		inventory_ui.close_inventory()
	if is_instance_valid(hotbar_ui):
		hotbar_ui.reset_slots()
	if is_instance_valid(chest_loot_ui) and chest_loot_ui.is_chest_open():
		chest_loot_ui.close_chest()
	if is_instance_valid(result_popup):
		result_popup.hide_result()

	play_time_seconds = 0.0
	enemies_defeated = 0
	items_collected = 0
	_counted_enemy_death_ids.clear()
	tick_counter = 0
	current_tick = 0
	_tick_accumulator = 0.0
	_tick_lagging = false
	_attack_pressed_pending = false
	current_floor = 1
	floor_count = run_manager.get_floor_count() if run_manager != null else 1
	player.set_facing_direction(PlayerScript.DEFAULT_FACING_DIRECTION)
	_load_floor(run_seed, dungeon, false)
	if not _replay_mode and run_manager != null:
		run_manager.save_floor_checkpoint(0, _build_checkpoint_summary())


## Next floor of the run (RunManager.start_next_floor): same run, same tick
## timeline and replay record; HP, items, equipment, boons and coins carry
## over, and the player heals FLOOR_HEAL_FRACTION of max HP.
func _on_floor_started(floor_number: int, floor_seed: int, dungeon: Dictionary) -> void:
	if is_instance_valid(chest_loot_ui) and chest_loot_ui.is_chest_open():
		chest_loot_ui.close_chest()
	current_floor = floor_number
	_load_floor(floor_seed, dungeon, true)
	if player != null and is_instance_valid(player):
		player.reset_active_skill_cooldowns()
	if player != null and player.is_alive():
		player.heal(maxi(1, int(ceil(player.get_max_hp() * FLOOR_HEAL_FRACTION))))
	if is_instance_valid(hud) and hud.has_method("show_loot_status"):
		var banner := L10nScript.t("hud.floor_banner", [current_floor, floor_count])
		var floor_name: String = FloorRosterScript.value(current_floor, "floor_name")
		if not floor_name.is_empty():
			banner += ": " + L10nScript.t(floor_name)
		hud.show_loot_status(banner)


## Builds one floor from [param floor_seed] (the run seed on floor 1). Every
## seeded system of the floor (rooms, obstacles, chests, rewards,
## enemies) uses the floor seed, so each floor is reproducible on its own.
func _load_floor(run_seed: int, dungeon: Dictionary, keep_run_progress: bool) -> void:
	_clear_input_buffers()
	_descend_pending = false
	_clear_staircase()
	_clear_projectiles()
	_clear_damage_numbers()
	var conversion: Dictionary = DungeonGridScript.from_dungeon(dungeon)
	if not conversion["ok"]:
		return

	var new_grid: DungeonGrid = conversion["grid"]
	var player_setup: Dictionary = player.setup(new_grid)
	if not player_setup["ok"]:
		return
	player.set_fixed_tick_managed(true)

	_player_defeat_handled = false
	_boss_defeat_handled = false
	_boss_victory_recorded = false
	_pending_boss_victory_retry = false
	_boss_victory_retry_timer = 0.0
	_reset_combat_state()
	dungeon_grid = new_grid
	_reset_hit_effects(run_seed)
	_attack_blocked_until_release = false
	_setup_rooms(run_seed, dungeon, new_grid, keep_run_progress)
	dungeon_renderer.set_theme(FloorRosterScript.value(current_floor, "theme"))
	dungeon_renderer.setup(new_grid, room_controller, room_obstacles)
	_place_floor_tutorial()
	_spawn_treasure_chests(run_seed, dungeon, new_grid)
	_spawn_shop(run_seed, new_grid)
	_update_chest_prompt()
	_cancel_camera_tween()
	_camera_follow = false
	_camera_room = -1
	_camera_focus_rect = Rect2i()
	_overview_held = false
	if is_room_grid_run():
		# Intro: show the whole floor, then zoom in on the player.
		_focus_floor(0.0)
		_focus_room(room_controller.room_at(player.cell))
		_start_follow(ROOM_ZOOM_TIME * 2.0, FLOOR_INTRO_HOLD)
	else:
		_frame_camera(new_grid)
	spawn_dungeon_enemies(run_seed, dungeon)
	var boss_cell_var: Variant = dungeon.get("boss_cell", Vector2i(-1, -1))
	_floor_boss_cell = Vector2i(-1, -1)
	if boss_cell_var is Vector2i and new_grid.in_bounds(boss_cell_var):
		_floor_boss_cell = boss_cell_var
		var boss_result: Dictionary = spawn_boss(boss_cell_var, get_floor_boss_hp(), run_seed)
		var new_boss: Node = boss_result.get("boss")
		if new_boss != null and current_floor > 1:
			new_boss._damage_multiplier = get_floor_damage_multiplier()
			new_boss._pool_damage_multiplier = get_floor_damage_multiplier()
	room_controller.on_player_moved(player.cell)
	_refresh_player_lock_on()
	if is_instance_valid(hud) and hud.has_method("set_floor"):
		hud.set_floor(current_floor, floor_count)
	floor_changed.emit(current_floor, floor_count)
	_show_floor_title()
	_tell_floor_story()
	_hold_until_revealed()


## Floor number and name on the black screen of a floor change or run start.
func _show_floor_title() -> void:
	var overlay := ScreenTransitionScript.covering_overlay(get_tree())
	if overlay == null:
		return
	var floor_name: String = FloorRosterScript.value(current_floor, "floor_name")
	overlay.set_titles(L10nScript.t("hud.floor_banner", [current_floor, floor_count]),
		L10nScript.t(floor_name) if not floor_name.is_empty() else "")
	if current_floor == 1 and _story_can_speak() and not story.has_seen("intro"):
		overlay.set_story(
			L10nScript.t("story.intro"),
			L10nScript.t("story.skip"),
			_mark_intro_seen
		)


func _mark_intro_seen() -> void:
	if is_instance_valid(story):
		story.mark_seen("intro")


## --- Story (text only, see story_layer.gd) -----------------------------------
func _story_can_speak() -> bool:
	return not _replay_mode and not _continue_fast_forwarding


func _tell_floor_story() -> void:
	story.silence()
	story.set_goal("story.goal.find_last" if is_last_floor() else "story.goal.find",
		[] if is_last_floor() else [current_floor])
	if not _story_can_speak():
		return
	if current_floor == 1 and story.get_deaths() > 0:
		story.say("story.floor.again")
	else:
		story.say("story.floor.%d" % clampi(current_floor, 1, 3))


func _tell_boss_story() -> void:
	story.set_goal("story.goal.fight_last" if is_last_floor() else "story.goal.fight")
	if _story_can_speak():
		story.say("story.boss.last" if is_last_floor() else "story.boss.%d" % clampi(current_floor, 1, 2))


func _tell_result_story(won: bool, reason: String) -> void:
	story.silence()
	if _replay_mode:
		return
	if won:
		result_popup.set_story(L10nScript.t("story.victory"))
	elif reason == "player died":
		var deaths := story.add_death()
		var line: String = L10nScript.t("story.death.%d" % clampi(current_floor, 1, 3))
		if deaths % 2 == 0:
			line = L10nScript.t("story.death.again", [deaths])
		result_popup.set_story(line, L10nScript.t("story.wake_up"))


## --- Floors ------------------------------------------------------------------
## Enemy HP multiplier of the current floor (1.0 on floor 1).
func get_floor_hp_multiplier() -> float:
	return 1.0 + FLOOR_ENEMY_HP_STEP * float(current_floor - 1)


func get_floor_damage_multiplier() -> float:
	return 1.0 + FLOOR_ENEMY_DAMAGE_STEP * float(current_floor - 1)


func get_floor_boss_hp() -> int:
	if bool(FloorRosterScript.value(current_floor, "boss_hp_exact")):
		return FloorRosterScript.boss_max_hp(current_floor)
	return int(ceil(FloorRosterScript.boss_max_hp(current_floor) * (1.0 + FLOOR_BOSS_HP_STEP * float(current_floor - 1))))


func is_last_floor() -> bool:
	return current_floor >= floor_count


## Cell of the stairs down, or (-1, -1) while they are closed.
func get_staircase_cell() -> Vector2i:
	return staircase.cell if is_instance_valid(staircase) else Vector2i(-1, -1)


## Opens the stairs on the boss cell of this floor (after its boss died).
func _open_staircase() -> void:
	_clear_staircase()
	if dungeon_renderer == null or _floor_boss_cell.x < 0:
		return
	staircase = StaircaseScript.new()
	staircase.name = "Staircase"
	dungeon_renderer.add_child(staircase)
	staircase.setup(_floor_boss_cell)
	if is_instance_valid(hud) and hud.has_method("show_loot_status"):
		hud.show_loot_status(L10nScript.t("hud.stairs_unlocked", [current_floor + 1]))
	story.set_goal("story.goal.descend", [current_floor + 1])
	if _story_can_speak():
		story.say("story.boss_down.%d" % clampi(current_floor, 1, 2))
	if player != null and player.cell == _floor_boss_cell:
		_descend_pending = true


## Writes the controls on the start room floor of floor 1 (visual only).
func _place_floor_tutorial() -> void:
	if is_instance_valid(floor_tutorial):
		if floor_tutorial.get_parent() != null:
			floor_tutorial.get_parent().remove_child(floor_tutorial)
		floor_tutorial.queue_free()
	floor_tutorial = null
	if current_floor != 1 or dungeon_renderer == null or dungeon_grid == null:
		return
	floor_tutorial = FloorTutorialScript.new()
	floor_tutorial.name = "FloorTutorial"
	dungeon_renderer.add_child(floor_tutorial)
	floor_tutorial.setup(dungeon_grid, room_controller if is_room_grid_run() else null, player.cell)


func _clear_staircase() -> void:
	if is_instance_valid(staircase):
		if staircase.get_parent() != null:
			staircase.get_parent().remove_child(staircase)
		staircase.queue_free()
	staircase = null


## Takes the stairs: RunManager generates the next floor and floor_started
## rebuilds the world. A generation failure ends the run with the floor error.
## Returns start_next_floor()'s result (ok = false when there are no stairs).
func descend_stairs() -> Dictionary:
	_descend_pending = false
	if not is_instance_valid(staircase) or _player_defeat_handled:
		return {"ok": false, "error": "No stairs on this floor", "floor": current_floor}
	if run_manager == null:
		return {"ok": false, "error": "Production composition is not ready", "floor": current_floor}
	var result: Dictionary = run_manager.start_next_floor()
	if not bool(result.get("ok", false)):
		_clear_staircase()
		_finish_run(false, "Floor %d failed: %s" % [current_floor + 1, result["error"]])
	elif not _replay_mode:
		# Save after floor creation and healing complete; checkpoint_tick = T + 1 (Decision 3).
		run_manager.save_floor_checkpoint(current_tick + 1, _build_checkpoint_summary())
	return result


func _clear_projectiles() -> void:
	if not is_inside_tree():
		return
	for projectile in get_tree().get_nodes_in_group("projectiles"):
		if is_ancestor_of(projectile):
			projectile.remove_from_group("projectiles")
			projectile.queue_free()


## Zooms out over the whole floor while [param held] is true, then back in.
func set_floor_overview(held: bool) -> void:
	if camera_director.intro_active:
		_overview_held = held
		return
	if held == _overview_held or room_controller == null:
		return
	_overview_held = held
	if held:
		_camera_room = -1
		_focus_floor(ROOM_ZOOM_TIME)
	else:
		var room_index: int = room_controller.room_at(player.cell)
		if room_index != -1:
			_focus_room(room_index)
			_start_follow(ROOM_ZOOM_TIME)
		else:
			_focus_doorway(player.cell)
			_start_follow(DOORWAY_ZOOM_TIME)


## Builds room types and the RoomController for a new run.
func _setup_rooms(run_seed: int, dungeon: Dictionary, grid: DungeonGrid, keep_coins: bool = false) -> void:
	_enemies_by_room.clear()
	_wave_run_seed = run_seed
	_room_grid_run = dungeon.get("layout", "") == RoomGridGeneratorScript.LAYOUT
	room_types = RoomTypesScript.assign_room_types(dungeon, RoomTypesScript.room_rng(run_seed),
		_shops_enabled(), _merchants_enabled())
	room_controller = RoomControllerScript.new()
	room_controller.setup(dungeon, grid, room_types)
	camera_director.frame_shaped_rooms = room_controller.has_variable_shapes
	if player != null:
		player.set_cell_blocked_checker(_is_cell_blocked_for_player)
		player.set_projectile_boundary_checker(_is_projectile_boundary_passable)
	_setup_obstacles(run_seed, dungeon, grid)
	_setup_spike_traps(run_seed, dungeon)
	room_controller.room_entered.connect(_on_room_entered)
	room_controller.room_locked.connect(_on_room_locked)
	room_controller.room_cleared.connect(_on_room_cleared)
	room_controller.combat_room_cleared.connect(_on_combat_room_cleared)
	if minimap != null:
		if is_room_grid_run():
			minimap.setup(room_controller, Vector2i(grid.width, grid.height))
		else:
			minimap.setup(null, Vector2i.ZERO)
	if sound_manager != null:
		sound_manager.watch_rooms(room_controller)
	if room_reward_manager != null:
		room_reward_manager.setup(run_seed, room_controller, grid, player, keep_coins, _shops_enabled(), _equipment_enabled(),
			not _merchants_enabled())
		inventory_ui.set_equipment_shown(_equipment_enabled())


func _setup_obstacles(run_seed: int, dungeon: Dictionary, grid: DungeonGrid) -> void:
	var allow_boss_obstacles: bool = bool(FloorRosterScript.value(current_floor, "boss_room_obstacles"))
	room_obstacles = RoomObstaclesScript.build(dungeon, room_types,
		RoomObstaclesScript.obstacle_rng(run_seed), allow_boss_obstacles)
	_obstacle_at.clear()
	for entry in room_obstacles:
		grid.set_cell_solid(entry["cell"], true)
		_obstacle_at[entry["cell"]] = entry


func _setup_spike_traps(run_seed: int, dungeon: Dictionary) -> void:
	var traps: Array = SpikeTrapsScript.build(dungeon, room_types, room_obstacles,
		SpikeTrapsScript.trap_rng(run_seed))
	if spike_traps != null:
		spike_traps.setup(traps)
		spike_traps.visual_room_controller = room_controller if is_room_grid_run() else null


func _on_player_projectile_fired(projectile: Projectile, _direction: Vector2i) -> void:
	if projectile.explosion_radius_cells > 0.0:
		projectile.detonated.connect(_on_flask_detonated.bind(projectile))
		if screen_shake != null and projectile.vfx_style == &"explosive_arrow":
			screen_shake.add_impact(-projectile.velocity_dir, ScreenShakeScript.SHOT_TRAUMA)
		return
	if screen_shake != null:
		screen_shake.add_impact(-projectile.velocity_dir, ScreenShakeScript.SHOT_TRAUMA)
	projectile.hit_obstacle.connect(_on_projectile_hit_obstacle.bind(projectile))
	if projectile.poisonous:
		projectile.hit_target.connect(_on_poison_arrow_hit)


func _on_player_melee_swung(direction: Vector2i, cells: Array[Vector2i], damage: int, combo_step: int) -> void:
	var finisher := combo_step == MeleeAttack.COMBO_LENGTH - 1
	var wide_level := player.get_core_level("wide_slash")
	var half_angle := CombatVfxScript.SLASH_DEFAULT_HALF_ANGLE
	var slash_scale := 1.25 if finisher else 1.0
	if wide_level == 1:
		half_angle = CombatVfxScript.WIDE_SLASH_LV1_HALF_ANGLE
		slash_scale *= 1.12
	elif wide_level >= 2:
		half_angle = CombatVfxScript.WIDE_SLASH_LV2_HALF_ANGLE
		slash_scale *= 1.22
	if player.is_earthshatter_buff_active():
		slash_scale *= 1.18
	CombatVfxScript.spawn(player, &"slash_finisher" if finisher else &"slash",
		player.get_visual_center(), Vector2(direction), slash_scale, half_angle)
	_resolve_melee_hits(cells, damage, true)
	for at in cells:
		damage_obstacle(at)


func _on_player_melee_dashed(from_cell: Vector2i, cells: Array[Vector2i], damage: int) -> void:
	var dash_dir := Vector2(player.facing_direction)
	if dash_dir.is_zero_approx():
		dash_dir = Vector2.RIGHT
	var dash_level := player.get_core_level("dash_slash")
	var trail_scale := 1.0 + 0.12 * float(maxi(dash_level - 1, 0))
	var impact_scale := 0.85 + 0.12 * float(maxi(dash_level - 1, 0))
	if dungeon_renderer != null and dungeon_grid != null:
		var from_world := dungeon_renderer.to_global(dungeon_grid.cell_center(from_cell))
		var to_world := dungeon_renderer.to_global(dungeon_grid.cell_center(player.cell))
		var trail_pos := from_world.lerp(to_world, 0.5)
		CombatVfxScript.spawn(dungeon_renderer, &"dash_trail", trail_pos, dash_dir, trail_scale)
	var hit_targets := _resolve_melee_hits(cells, damage, true)
	if dungeon_renderer != null:
		for target in hit_targets:
			if is_instance_valid(target) and target is Node2D:
				CombatVfxScript.spawn(dungeon_renderer, &"impact", (target as Node2D).global_position, dash_dir, impact_scale)


func _on_player_active_skill_attack_requested(skill_id: StringName, cells: Array[Vector2i], damage: int) -> void:
	if skill_id != ActiveSkillsScript.EARTHSHATTER_ID:
		return
	var shatter_level := player.get_core_level(String(ActiveSkillsScript.EARTHSHATTER_ID))
	var shatter_scale := 1.0 + 0.15 * float(maxi(shatter_level - 1, 0))
	CombatVfxScript.spawn(dungeon_renderer, &"earthshatter", player.global_position, Vector2(player.facing_direction), shatter_scale)
	_resolve_melee_hits(cells, damage, false)
	if sound_manager != null:
		sound_manager.play("earthshatter")


## Hits every living enemy standing on [param cells] once. The victims are
## collected first: a hit can kill, spawn a wave or open doors.
## Returns the targets that actually took damage.
func _resolve_melee_hits(cells: Array[Vector2i], damage: int, allow_lifesteal: bool = false) -> Array[Node]:
	var candidates := _get_auto_target_candidates()
	for enemy in _overlapping_enemies:
		if _is_node_living_occupant(enemy) and not candidates.has(enemy):
			candidates.append(enemy)
	var victims: Array[Node] = []
	for at in cells:
		for target in candidates:
			if target.process_mode != Node.PROCESS_MODE_DISABLED and not victims.has(target) \
					and Projectile.target_cells(target).has(at):
				victims.append(target)
	var hit_targets: Array[Node] = []
	for target in victims:
		if is_instance_valid(target) and target.is_alive():
			var result: Dictionary = combat_manager.resolve_attack(player, target, damage)
			if bool(result.get("ok", false)):
				hit_targets.append(target)
			if allow_lifesteal and bool(result.get("ok", false)) and player.is_earthshatter_buff_active():
				var heal_amount := WarriorSkillsScript.earthshatter_lifesteal_amount(
					int(result.get("damage", damage)),
					player.get_core_level(String(ActiveSkillsScript.EARTHSHATTER_ID))
				)
				if heal_amount > 0:
					player.heal(heal_amount)
			if player.has_poison_boon():
				_on_poison_arrow_hit(target, result)
	return hit_targets


func _on_flask_detonated(impact_cell: Vector2i, projectile: Projectile) -> void:
	var center := projectile.cell
	var radius := projectile.explosion_radius_cells
	var targets := _get_auto_target_candidates()
	for enemy in _overlapping_enemies:
		if is_instance_valid(enemy) and enemy.is_alive() and not targets.has(enemy):
			targets.append(enemy)
	# Capture all victims and crates before damage changes doors, waves or solids.
	# Uses Projectile.target_cells(target) so multi-cell hurtboxes (e.g. scaled Bosses) are respected.
	var victims: Array[Node] = []
	for target in targets:
		if target != player and target != projectile.owner_actor \
				and target.is_alive() and target.process_mode != Node.PROCESS_MODE_DISABLED:
			if _is_target_in_explosion_radius(projectile, target, center, radius):
				victims.append(target)
	victims.sort_custom(func(a: Node, b: Node) -> bool:
		var ac: Vector2i = a.get_cell()
		var bc: Vector2i = b.get_cell()
		if ac == bc:
			return targets.find(a) < targets.find(b)
		return ac.y < bc.y or (ac.y == bc.y and ac.x < bc.x)
	)
	var crates: Array[Vector2i] = []
	for at in _obstacle_at:
		if _obstacle_at[at]["kind"] == RoomObstaclesScript.Kind.CRATE \
				and (at == impact_cell or Vector2(at - center).length() <= radius) \
				and _blast_path_clear(projectile, at, true):
			crates.append(at)
	crates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	for target in victims:
		if is_instance_valid(target) and target.is_alive():
			var res: Dictionary = combat_manager.resolve_attack(projectile, target, projectile.damage)
			if projectile.poisonous and projectile.vfx_style == &"explosive_arrow":
				_on_poison_arrow_hit(target, res)
	for at in crates:
		damage_obstacle(at, RoomObstaclesScript.CRATE_HITS)
	_on_enemy_exploded(dungeon_grid.cell_center(center))
	if sound_manager != null:
		sound_manager.play("hit")


func _is_target_in_explosion_radius(
	projectile: Projectile,
	target: Node,
	center: Vector2i,
	radius: float
) -> bool:
	for occupied_cell in Projectile.target_cells(target):
		if Vector2(occupied_cell - center).length() <= radius and _blast_path_clear(projectile, occupied_cell):
			return true
	if target is Node2D and target.has_method("get_hurtbox_radius_px") and dungeon_grid != null:
		var hurtbox_radius := float(target.call("get_hurtbox_radius_px"))
		if hurtbox_radius > 0.0:
			var blast_world := dungeon_grid.cell_center(center)
			if dungeon_renderer != null:
				blast_world = dungeon_renderer.to_global(blast_world)
			var target_world := (target as Node2D).global_position
			var world_radius := radius * float(DungeonGrid.CELL_SIZE) + hurtbox_radius
			if blast_world.distance_to(target_world) <= world_radius and _blast_path_clear(projectile, target.get_cell()):
				return true
	return false


func _blast_path_clear(projectile: Projectile, target: Vector2i, crate: bool = false) -> bool:
	var origin := projectile.cell
	var at := origin
	while at != target:
		var next := Projectile.next_ray_cell(origin, at, Vector2(target - origin))
		if next.x != at.x and next.y != at.y:
			for side in [Vector2i(next.x, at.y), Vector2i(at.x, next.y)]:
				if not dungeon_grid.is_walkable(side) or not _is_projectile_boundary_passable(projectile.get_origin_cell(), side):
					return false
		if not _is_projectile_boundary_passable(projectile.get_origin_cell(), next):
			return false
		if not dungeon_grid.is_walkable(next) and not (crate and next == target):
			return false
		at = next
	return true


func _on_player_arrow_rain_cast(zone: Dictionary) -> void:
	if zone.is_empty():
		return
	_arrow_rain_zones.append(zone)


func _step_arrow_rain_zones() -> void:
	if _arrow_rain_zones.is_empty():
		return
	var wave_events := RangerSkillsScript.step_zones(_arrow_rain_zones)
	if wave_events.is_empty():
		return
	for wave in wave_events:
		if _player_defeat_handled or _boss_victory_recorded:
			return
		var center: Vector2 = wave["center"]
		var radius_px: float = float(wave["radius_px"])
		var wave_damage: int = int(wave["damage"])
		if dungeon_renderer != null:
			CombatVfxScript.spawn(
				dungeon_renderer,
				&"arrow_rain",
				center,
				Vector2.DOWN,
				radius_px / float(DungeonGrid.CELL_SIZE)
			)
		var candidates := _get_auto_target_candidates()
		for enemy in _overlapping_enemies:
			if is_instance_valid(enemy) and enemy.is_alive() and not candidates.has(enemy):
				candidates.append(enemy)
		var victims := RangerSkillsScript.collect_targets_in_zone(
			center,
			radius_px,
			candidates,
			dungeon_grid,
			dungeon_renderer,
			player
		)
		for target in victims:
			if not is_instance_valid(target) or (target.has_method("is_alive") and not bool(target.is_alive())):
				continue
			if combat_manager != null and is_instance_valid(player) and player.is_alive():
				player.set_resolving_skill_aoe(true)
				combat_manager.resolve_attack(player, target, wave_damage)
				player.set_resolving_skill_aoe(false)
			elif target.has_method("take_damage"):
				target.take_damage(wave_damage, player)


func _on_poison_arrow_hit(target: Node, result: Dictionary) -> void:
	if not result.get("ok", false) or not is_instance_valid(target) or not target.is_alive():
		return
	# Refresh the duration without changing the cadence of an active poison.
	var poison: Dictionary = _arrow_poison_by_target.get(target, {})
	if poison.is_empty():
		poison["next_tick"] = current_tick + ARROW_POISON_INTERVAL_TICKS
	poison["ticks_left"] = ARROW_POISON_TICKS
	_arrow_poison_by_target[target] = poison


func _step_arrow_poison() -> void:
	for target in _arrow_poison_by_target.keys():
		if _player_defeat_handled or _boss_victory_recorded:
			return
		if not is_instance_valid(target) or target.is_queued_for_deletion() or not target.is_alive():
			_arrow_poison_by_target.erase(target)
			continue
		var poison: Dictionary = _arrow_poison_by_target[target]
		if current_tick < int(poison["next_tick"]):
			continue
		poison["next_tick"] += ARROW_POISON_INTERVAL_TICKS
		poison["ticks_left"] -= 1
		if poison["ticks_left"] == 0:
			_arrow_poison_by_target.erase(target)
		_applying_poison_damage = true
		if target.has_method("take_damage_over_time"):
			target.take_damage_over_time(player.get_poison_damage(), player)
		else:
			target.take_damage(player.get_poison_damage(), player)
		_applying_poison_damage = false


## A projectile reports the actual obstacle tile it crossed on this tick.
func _on_projectile_hit_obstacle(hit_cell: Vector2i, projectile: Projectile) -> void:
	if _is_projectile_boundary_passable(projectile.get_origin_cell(), hit_cell):
		damage_obstacle(hit_cell)


## Hits the crate at [param cell]. Returns true when there was a crate.
## Pillars and walls ignore hits. A broken crate frees its cell and drops loot.
func damage_obstacle(cell: Vector2i, hits: int = 1) -> bool:
	var entry: Variant = _obstacle_at.get(cell)
	if entry == null or entry["kind"] != RoomObstaclesScript.Kind.CRATE:
		return false
	entry["hits"] -= hits
	if sound_manager != null:
		sound_manager.play("hit")
	if entry["hits"] <= 0:
		entry["broken"] = true
		_obstacle_at.erase(cell)
		if dungeon_grid != null:
			dungeon_grid.set_cell_solid(cell, false)
		if room_reward_manager != null:
			room_reward_manager.try_drop_crate_potion(cell)
			if not entry["loot"].is_empty():
				room_reward_manager.drop_loot(cell, entry["loot"])
	if dungeon_renderer != null:
		dungeon_renderer.refresh_obstacles()
		dungeon_renderer.queue_redraw()
	return true


func _is_node_living_occupant(node: Variant) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if node is Node and (node as Node).is_queued_for_deletion():
		return false
	if node.has_method("is_dead") and bool(node.is_dead()):
		return false
	if node.has_method("is_alive") and not bool(node.is_alive()):
		return false
	return true


func _is_cell_blocked_for_player(target_cell: Vector2i) -> bool:
	if room_controller != null and room_controller.is_cell_locked(target_cell):
		return true
	return _get_grid_occupant_at_cell(target_cell) != null


## True when the current run uses the room-by-room layout.
func is_room_grid_run() -> bool:
	return room_controller != null and _room_grid_run


func _on_player_moved(cell: Vector2i) -> void:
	_update_chest_prompt()
	if is_instance_valid(staircase) and cell == staircase.cell and not _player_defeat_handled:
		if sound_manager != null:
			sound_manager.play("stairs")
		_descend_pending = true
	if room_controller == null:
		return
	var previous_room: int = room_controller.get_current_room()
	var new_room: int = room_controller.room_at(cell)
	if room_controller.room_at(room_controller.get_player_cell()) != new_room:
		_clear_input_buffers()
	room_controller.on_player_moved(cell)
	if previous_room != -1 and previous_room != new_room:
		_set_room_lock_aggro(previous_room, false, false)
	if new_room != -1 and room_controller.get_state(new_room) == RoomControllerScript.State.IN_COMBAT:
		_set_room_lock_aggro(new_room, true, true)
	if minimap != null and is_room_grid_run():
		minimap.refresh()
	_refresh_player_lock_on()
	if not is_room_grid_run() or _overview_held:
		return
	var room_index: int = room_controller.room_at(cell)
	if room_index != -1:
		if room_index != _camera_room:
			_focus_room(room_index)
	elif not room_controller.rooms_of_passage(cell).is_empty():
		_focus_doorway(cell)


func _on_room_entered(room_index: int) -> void:
	if room_enemy_counter != null and (room_types[room_index] == RoomTypesScript.Type.BOSS \
			or (room_enemy_counter.room_index != -1 and room_enemy_counter.room_index != room_index)):
		room_enemy_counter.reset()
	# RoomController emits room_entered before it evaluates living enemy count.
	# Hold and spawn Wave 1 here, so the room cannot be marked CLEARED in the
	# same synchronous on_player_moved() call.
	if _is_wave_combat_room(room_index):
		_start_room_wave(room_index)

	# Reveal living enemies alongside their activation.
	for enemy in _enemies_by_room.get(room_index, []):
		if is_instance_valid(enemy) and enemy.is_alive():
			enemy.show()
			enemy.process_mode = Node.PROCESS_MODE_INHERIT
	for chest in treasure_chests:
		if is_instance_valid(chest) and chest.room_index == room_index:
			chest.show()
	if is_instance_valid(shop_merchant) and shop_merchant.room_index == room_index:
		shop_merchant.show()
	_update_chest_prompt()
	if spike_traps != null:
		spike_traps.queue_redraw()
	if room_controller != null \
			and room_controller.get_state(room_index) == RoomControllerScript.State.IN_COMBAT \
			and player != null \
			and is_instance_valid(player):
		_set_room_lock_aggro(room_index, true, true)
	if (
		boss != null
		and is_instance_valid(boss)
		and boss.is_alive()
		and room_controller != null
		and room_controller.room_at(boss.get_cell()) == room_index
	):
		if hud != null and hud.has_method("show_boss_health_bar"):
			hud.show_boss_health_bar()
		_tell_boss_story()
		_start_boss_intro(room_index)
	elif _story_can_speak():
		# The doors lock right after this signal, so the room is not IN_COMBAT yet.
		if _is_wave_combat_room(room_index) and room_controller.get_state(room_index) != RoomControllerScript.State.CLEARED:
			story.hint_once("locked")
		elif room_types[room_index] == RoomTypesScript.Type.TREASURE and player.cores_enabled:
			story.hint_once("chest")
	if dungeon_renderer != null:
		dungeon_renderer.refresh_obstacles()
		dungeon_renderer.queue_redraw()
	if minimap != null and is_room_grid_run():
		minimap.refresh()
	_refresh_player_lock_on()


func _on_room_cleared(_room_index: int) -> void:
	if room_enemy_counter != null and room_enemy_counter.room_index == _room_index:
		room_enemy_counter.room_cleared()
	if hud != null and room_controller.get_current_room() == _room_index:
		hud.clear_locked_door_hint()
	_set_room_lock_aggro(_room_index, false, false)
	if dungeon_renderer != null:
		dungeon_renderer.refresh_obstacles()
		dungeon_renderer.queue_redraw()
	if minimap != null and is_room_grid_run():
		minimap.refresh()


func _on_combat_room_cleared(_room_index: int) -> void:
	if is_instance_valid(player):
		player.heal_after_room_clear()


func _on_room_locked(room_index: int) -> void:
	if room_enemy_counter != null and room_types[room_index] == RoomTypesScript.Type.COMBAT:
		room_enemy_counter.start_room(room_index, _enemies_by_room.get(room_index, []))
	if player == null or not is_instance_valid(player):
		return
	var player_room: int = (
		room_controller.room_at(player.cell) if room_controller != null else -1
	)
	_set_room_lock_aggro(
		room_index,
		true,
		player_room == room_index
	)


func _on_locked_door_bumped(cell: Vector2i) -> void:
	if hud == null or not hud.show_locked_door_hint():
		return
	if dungeon_renderer != null:
		dungeon_renderer.rattle_gate(cell)
	if sound_manager != null:
		sound_manager.play("door_close")


func _set_room_lock_aggro(
	room_index: int,
	room_locked: bool,
	player_present: bool
) -> void:
	if room_controller == null or room_index < 0:
		return
	for enemy in _enemies_by_room.get(room_index, []):
		if is_instance_valid(enemy) and enemy.has_method("set_room_lock_aggro"):
			enemy.set_room_lock_aggro(room_locked, player_present)


## Updates the renderer's fog view while the camera follows the player.
func _focus_room(room_index: int) -> void:
	if room_controller == null or room_index < 0:
		return
	_camera_room = room_index
	camera_director.room_size = room_controller.get_room_rect(room_index).size
	camera_director.boss_view = room_index < room_types.size() \
		and room_types[room_index] == RoomTypesScript.Type.BOSS
	_set_follow_view(room_controller.get_room_rect(room_index).grow(1), false)


func _focus_doorway(cell: Vector2i) -> void:
	var joined: Array = room_controller.rooms_of_passage(cell)
	if joined.is_empty():
		return
	# Include both rooms of the passage and their neighbours in the fog view.
	var rect: Rect2i = room_controller.get_room_rect(joined[0]).grow(1)
	for room_index in joined:
		for shown in [room_index] + room_controller.get_neighbors(room_index):
			rect = rect.merge(room_controller.get_room_rect(shown).grow(1))
	_camera_room = -1
	_set_follow_view(rect, true)


func _set_follow_view(rect: Rect2i, overview: bool) -> void:
	_camera_focus_rect = rect
	_follow_view_overview = overview
	if _camera_follow:
		_apply_follow_view()


func _apply_follow_view() -> void:
	dungeon_renderer.set_view(_camera_focus_rect, _follow_view_overview)
	_refresh_player_lock_on()


func _cancel_camera_tween() -> void:
	if _camera_tween != null:
		_camera_tween.kill()
		_camera_tween = null


## Returns from floor view, following the moving sprite during the zoom.
func _start_follow(duration: float, delay: float = 0.0) -> void:
	_cancel_camera_tween()
	var start_position := dungeon_camera.position
	var start_zoom := dungeon_camera.zoom.x
	_camera_tween = create_tween()
	if delay > 0.0:
		_camera_tween.tween_interval(delay)
	var zoom_in := func(weight: float) -> void:
		camera_director.follow_transition(start_position, start_zoom, get_follow_camera_target(), get_follow_zoom(), weight)
		_refresh_camera_aim_visual()
	_camera_tween.tween_method(zoom_in, 0.0, 1.0, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_camera_tween.tween_callback(func() -> void:
		_camera_tween = null
		_camera_follow = true
		_apply_follow_view()
	)


## Base follow zoom for the current room size.
func get_follow_zoom() -> float:
	return camera_director.follow_zoom(get_viewport().get_visible_rect().size)


## Centres the rendered player in the screen area above the hotbar.
func get_follow_camera_target() -> Vector2:
	return camera_director.centered_target(_camera_player_center(), get_follow_zoom())


func _camera_player_center() -> Vector2:
	return to_local(player.get_visual_center()) if player != null else Vector2.ZERO


func _camera_boss_center() -> Vector2:
	return to_local(boss.global_position) if is_instance_valid(boss) else _camera_player_center()


func _camera_look_target() -> Vector2:
	if camera_director.reduced_motion or _replay_mode \
			or player.is_auto_target_enabled() or not player.is_live_mouse_aim_enabled() \
			or settings_ui.is_panel_open() or inventory_ui.is_inventory_open() \
			or _loot_modal_open() or pause_menu.is_pause_open() \
			or result_popup.visible or _result_reveal_pending:
		return Vector2.ZERO
	return camera_director.mouse_look_target(get_viewport().get_mouse_position(), get_viewport().get_visible_rect().size)


## Glides the camera towards the player every rendered frame (visual only).
func _update_follow_camera(delta: float) -> void:
	if not is_room_grid_run():
		camera_director.update_static_frame()
		return
	if not _camera_follow or dungeon_camera == null:
		return
	var center := _camera_player_center()
	# In a passage (-1) there is no room to lean towards.
	var room := Rect2(room_controller.get_room_rect(_camera_room)) if _camera_room >= 0 else Rect2()
	room.position *= DungeonGrid.CELL_SIZE
	room.size *= DungeonGrid.CELL_SIZE
	var bias := camera_director.room_bias_target(center, room)
	if camera_director.boss_view and is_instance_valid(boss) and boss.has_method("is_rooted") and boss.is_rooted():
		var body: Sprite2D = boss.get_visual_sprite()
		var top := to_local(body.to_global(body.get_rect().position)).y
		bias = camera_director.clear_boss_banner(bias, center, top, get_follow_zoom(), get_viewport().get_visible_rect().size)
	camera_director.update_follow(delta, center, get_follow_zoom(), _camera_look_target(), bias)


func _refresh_camera_aim_visual() -> void:
	dungeon_camera.force_update_scroll()
	player.refresh_aim_visual()


func _start_boss_intro(room_index: int) -> void:
	if _continue_fast_forwarding:
		return
	var title: String = hud.get_boss_bar_state()["base_title"] if hud != null else "BOSS"
	if not camera_director.start_boss_intro(title):
		return
	_cancel_camera_tween()
	if is_room_grid_run():
		_camera_follow = true
		_focus_room(room_index)
	_clear_input_buffers()


func _finish_boss_intro() -> void:
	if camera_director.intro_active:
		_advance_boss_intro(CameraDirectorScript.BOSS_INTRO_DURATION)
	if is_instance_valid(boss) and boss.has_method("set_intro_locked"):
		boss.set_intro_locked(false)
	_clear_input_buffers()
	_attack_blocked_until_release = Input.is_action_pressed("attack")
	if _overview_held:
		_camera_room = -1
		_focus_floor(ROOM_ZOOM_TIME)


func _advance_boss_intro(delta: float) -> void:
	camera_director.advance_intro(
		delta, _camera_player_center(), _camera_boss_center(), get_follow_zoom(), is_room_grid_run()
	)


func _focus_floor(duration: float) -> void:
	if room_controller == null or room_controller.rooms.is_empty():
		return
	var rect: Rect2i = room_controller.get_room_rect(0).grow(1)
	for room_index in room_controller.rooms.size():
		rect = rect.merge(room_controller.get_room_rect(room_index).grow(1))
	_focus_rect(rect, duration)


## Fog view bounds in room-grid runs (including the pending view during a zoom).
func get_camera_focus_rect() -> Rect2i:
	return _camera_focus_rect


## Frames the floor and reveals the surrounding rooms dimmed.
func _focus_rect(rect: Rect2i, duration: float) -> void:
	if dungeon_camera == null:
		return
	_cancel_camera_tween()
	_camera_follow = false
	_camera_focus_rect = rect
	camera_director.look_offset = Vector2.ZERO
	var frame := camera_director.rect_frame(rect, get_viewport().get_visible_rect().size)
	var target_position := Vector2(frame.x, frame.y)
	var target_zoom := Vector2.ONE * frame.z
	if duration <= 0.0:
		dungeon_camera.position = target_position
		dungeon_camera.zoom = target_zoom
		dungeon_renderer.set_view(rect, true)
		_refresh_player_lock_on()
		return
	_camera_tween = create_tween()
	_camera_tween.tween_callback(func() -> void:
		dungeon_renderer.set_view(rect, true)
		_refresh_player_lock_on()
	)
	_camera_tween.tween_property(dungeon_camera, "position", target_position, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_camera_tween.parallel().tween_property(dungeon_camera, "zoom", target_zoom, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_camera_tween.parallel().tween_method(func(_weight: float) -> void: _refresh_camera_aim_visual(), 0.0, 1.0, duration)
	_camera_tween.tween_callback(func() -> void: _camera_tween = null)


func _on_run_ended(won: bool, reason: String) -> void:
	_clear_input_buffers()
	if is_instance_valid(level_up_ui) and level_up_ui.is_open():
		level_up_ui.close_choices()
	_open_core_chest = null
	if camera_director.intro_active:
		_finish_boss_intro()
	if not won or get_tree().paused:
		camera_director.defeat_remaining = 0.0
	_boss_victory_recorded = won
	_pending_run_result.clear()
	_reset_combat_state()
	if not is_instance_valid(result_popup) or run_manager == null:
		return
	var run_seed := int(run_manager.last_run.get("seed", 0))
	# The record is already saved. Keep the result hidden and non-interactive
	# until the real-time camera effect finishes, without delaying run completion.
	_result_reveal_pending = won and camera_director.defeat_remaining > 0.0 and not result_popup.visible
	result_popup.setup(
		won,
		reason,
		run_seed,
		play_time_seconds,
		enemies_defeated,
		items_collected,
		room_reward_manager.coins if room_reward_manager != null else 0
	)
	_tell_result_story(won, reason)
	if _result_reveal_pending:
		# An overview or floor zoom tween must not override the defeat zoom.
		if is_room_grid_run() and not _camera_follow:
			_cancel_camera_tween()
			_overview_held = false
			_camera_follow = true
			var room_index: int = room_controller.room_at(player.cell)
			if room_index >= 0:
				_focus_room(room_index)
			else:
				_focus_doorway(player.cell)
			camera_director.snap_follow(_camera_player_center(), get_follow_zoom())
	else:
		result_popup.show()


func _reveal_run_result() -> void:
	if _result_reveal_pending:
		_result_reveal_pending = false
		result_popup.show()


func _on_player_died(_source: Node) -> void:
	_clear_input_buffers()
	if _player_defeat_handled or _boss_victory_recorded or not _pending_run_result.is_empty():
		return
	if _shops_enabled() and _boss_defeat_handled and is_last_floor() and _in_fixed_tick:
		return
	_player_defeat_handled = true
	_finish_run(false, "player died")


func _on_boss_died(_source: Node) -> void:
	if _boss_victory_recorded or _player_defeat_handled or not _pending_run_result.is_empty():
		return
	_trigger_heavy_hitstop_in_tick()
	if not _boss_defeat_handled:
		if camera_director.intro_active:
			_finish_boss_intro()
		camera_director.start_boss_defeat()
		_boss_defeat_handled = true
		if is_instance_valid(boss):
			CombatVfxScript.spawn(
				dungeon_renderer,
				&"boss_victory",
				boss.global_position,
				Vector2.UP,
				BossScript.BOSS_VISUAL_SIZE_CELLS
			)
		enemies_defeated += 1
		if room_controller != null and boss != null:
			room_controller.on_enemy_died(boss.get_instance_id())
		if room_controller != null:
			room_controller.unlock_all_rooms()
		_remove_from_combat_group(boss)
		if hud != null and hud.has_method("hide_boss_health_bar"):
			hud.hide_boss_health_bar()
		if is_instance_valid(boss):
			if room_reward_manager != null:
				if boss.has_method("grant_custom_boss_rewards"):
					boss.grant_custom_boss_rewards(room_reward_manager, boss.get_cell(), is_last_floor())
				else:
					room_reward_manager.try_drop_potion(boss.get_cell(), RoomRewardManagerScript.RoomReward.BOSS_POTION_CHANCE)
					room_reward_manager.drop_boss_coins(boss.get_cell(), is_last_floor())
			boss.process_mode = Node.PROCESS_MODE_DISABLED
			boss.visible = false
			_pending_defeated_boss = boss
		boss = null
	# Not the last floor: the run goes on through the stairs.
	if run_manager != null and not run_manager.current_run.is_empty() \
			and not run_manager.is_last_floor():
		_free_pending_defeated_boss()
		_open_staircase()
		return
	if _shops_enabled():
		if _in_fixed_tick:
			return
		room_reward_manager.collect_cleared_room_coins()
	_finish_run(true, "boss defeated")


func _free_pending_defeated_boss() -> void:
	if is_instance_valid(_pending_defeated_boss):
		_pending_defeated_boss.queue_free()
	_pending_defeated_boss = null


func _finish_run(won: bool, reason: String) -> void:
	if run_manager == null or run_manager.current_run.is_empty() or not _pending_run_result.is_empty():
		return
	_pending_run_result = {"won": won, "reason": reason}
	if room_enemy_counter != null:
		room_enemy_counter.reset()
	if hud != null:
		hud.clear_locked_door_hint()
	_save_pending_run_result()


func _save_pending_run_result() -> void:
	if _pending_run_result.is_empty():
		return
	var won: bool = _pending_run_result["won"]
	var reason: String = _pending_run_result["reason"]
	var result: Dictionary = run_manager.end_run(won, reason)
	if bool(result.get("ok", false)):
		return
	if won:
		_pending_boss_victory_retry = true
		_boss_victory_retry_timer = BOSS_VICTORY_RETRY_INTERVAL
		# Expose save failures immediately, including manual retry and discard.
		camera_director.defeat_remaining = 0.0
	if is_instance_valid(result_popup):
		if not result_popup.visible:
			result_popup.show_result(
				won, reason, int(run_manager.current_run["seed"]),
				play_time_seconds, enemies_defeated, items_collected,
				room_reward_manager.coins if room_reward_manager != null else 0
			)
		result_popup.set_save_error(str(result["error"]))


func _frame_camera(grid: DungeonGrid) -> void:
	if dungeon_camera == null:
		return
	camera_director.frame_dungeon(grid, get_viewport().get_visible_rect().size)


func start_run(run_seed: int, config: Dictionary) -> Dictionary:
	if run_manager == null:
		return {"ok": false, "error": "Production composition is not ready"}
	return run_manager.start_new_run(run_seed, config)


func _is_help_panel_open() -> bool:
	if not is_instance_valid(hud) or not hud.has_method("get_help_panel"):
		return false
	var help_panel: Node = hud.get_help_panel()
	return help_panel != null and help_panel.has_method("is_panel_open") and bool(help_panel.is_panel_open())


func _on_help_panel_opened() -> void:
	_clear_input_buffers()
	_attack_blocked_until_release = Input.is_action_pressed("attack")


func _close_help_panel() -> void:
	if not is_instance_valid(hud) or not hud.has_method("get_help_panel"):
		return
	var help_panel: Node = hud.get_help_panel()
	if help_panel != null and help_panel.has_method("close_panel"):
		help_panel.close_panel()


func _is_pointer_over_help_toggle_button(screen_pos: Vector2) -> bool:
	if not is_instance_valid(hud) or not hud.has_method("get_help_panel"):
		return false
	var help_panel: Node = hud.get_help_panel()
	return help_panel != null and help_panel.has_method("is_pointer_over_toggle_button") \
		and bool(help_panel.is_pointer_over_toggle_button(screen_pos))


## Single ESC controller. States: NONE (gameplay), PAUSED (pause menu open),
## SETTING (settings panel open). NONE -> PAUSED, PAUSED -> NONE, SETTING -> PAUSED.
## Called from main's _unhandled_input (running) and PauseMenu.escape_pressed (paused).
func handle_escape() -> void:
	if _is_help_panel_open():
		_close_help_panel()
		return
	if _non_pausable_loot_modal_open():
		return
	if is_instance_valid(inventory_ui) and inventory_ui.is_inventory_open():
		return
	if is_instance_valid(result_popup) and result_popup.visible:
		return
	if is_instance_valid(settings_ui) and settings_ui.is_panel_open():
		settings_ui.close_panel()  # panel_toggled(false) returns to the pause menu
	elif is_instance_valid(pause_menu) and pause_menu.is_pause_open():
		close_pause_menu()
	elif not _replay_mode:
		open_pause_menu()


func _on_pause_settings_requested() -> void:
	if is_instance_valid(settings_ui) and pause_menu.is_pause_open():
		settings_ui.open_panel_from(SettingsUIScript.Origin.PAUSE_MENU)


func _on_settings_panel_toggled(is_open: bool) -> void:
	if not is_instance_valid(pause_menu):
		return
	if is_open:
		_clear_input_buffers()
		if is_instance_valid(level_up_ui):
			level_up_ui.set_external_overlay_active(true)
		if pause_menu.is_pause_open():
			pause_menu.visible = false
		return
	if pause_menu.is_pause_open():
		pause_menu.visible = true
	else:
		open_pause_menu()


func open_pause_menu() -> bool:
	if not is_instance_valid(pause_menu):
		return false
	if _replay_mode or not _pending_run_result.is_empty() or _result_reveal_pending or camera_director.intro_active:
		return false
	if _non_pausable_loot_modal_open() or _is_help_panel_open():
		return false
	if is_instance_valid(inventory_ui) and inventory_ui.is_inventory_open():
		return false
	if is_instance_valid(result_popup) and result_popup.visible:
		return false
	if is_instance_valid(settings_ui) and settings_ui.is_panel_open():
		return false
	pause_menu.get_node("PanelContainer/VBoxContainer/SeedLabel").text = "Seed: %s" % hud.get_display_state()["seed"]
	var opened: bool = pause_menu.open_pause()
	if opened and is_instance_valid(level_up_ui):
		level_up_ui.set_external_overlay_active(true)
	return opened


func close_pause_menu() -> bool:
	if not is_instance_valid(pause_menu):
		return false
	var closed: bool = pause_menu.close_pause()
	if closed and is_instance_valid(level_up_ui):
		level_up_ui.set_external_overlay_active(false)
		if level_up_ui.is_open() and is_inside_tree():
			get_tree().paused = true
	return closed


func _on_pause_continue_requested() -> void:
	close_pause_menu()


func _on_pause_replay_requested() -> void:
	if is_instance_valid(pause_menu):
		ScreenTransitionScript.run_covered(get_tree(), _restart_from_pause)


func _restart_from_pause() -> void:
	var replay_seed := get_current_seed()
	if replay_seed < 0:
		pause_menu.set_error(L10nScript.t("pause.err_no_active_run"))
		return

	close_pause_menu()
	if is_instance_valid(level_up_ui) and level_up_ui.is_open():
		_open_core_chest = null
		level_up_ui.close_choices()
	var replay_result: Dictionary = start_run_with_seed(replay_seed, "", true)
	if not bool(replay_result.get("ok", false)):
		open_pause_menu()
		pause_menu.set_error(str(replay_result.get("error", "Replay failed")))


func _on_pause_back_to_menu_requested() -> void:
	if not is_instance_valid(pause_menu) or run_manager == null:
		return

	close_pause_menu()
	if is_instance_valid(level_up_ui) and level_up_ui.is_open():
		_open_core_chest = null
		level_up_ui.close_choices()
	var leave_result: Dictionary = _leave_run_to_main_menu()
	if not bool(leave_result.get("ok", false)):
		open_pause_menu()
		pause_menu.set_error(str(leave_result.get("error", "Could not leave the run")))


func _leave_run_to_main_menu() -> Dictionary:
	if run_manager == null:
		return {"ok": false, "error": "Production composition is not ready"}

	var abandon_result: Dictionary = run_manager.abandon_run()
	if not bool(abandon_result.get("ok", false)):
		return abandon_result

	var change_error: Error = ScreenTransitionScript.change_scene_with_fade(
		get_tree(),
		"res://scenes/ui/main_menu.tscn"
	)
	if change_error != OK:
		return {"ok": false, "error": "Could not open the Main Menu"}
	_timeline_held = not ScreenTransitionScript.instant
	return {"ok": true, "error": ""}


## --- Seed API for the start menu -------------------------------------------
## Starts a run on the default floor with [param run_seed]; RANDOM_SEED (or any
## negative value) picks a random seed. A run already in progress is abandoned
## first (no result popup, last_run untouched), so "New game" works mid-run.
## An empty [param character] keeps the one of the current run.
## Menu callers enable upgrade cores; explicit seed callers can retain legacy rules.
## Returns {"ok", "error", "seed", "dungeon"} like start_run(); on failure the
## current run, if any, keeps going.
func start_run_with_seed(run_seed: int = RANDOM_SEED, character: String = "", enable_upgrade_cores: bool = false) -> Dictionary:
	if run_manager == null:
		return {"ok": false, "error": "Production composition is not ready", "seed": run_seed, "dungeon": {}}
	if not _pending_run_result.is_empty():
		return {"ok": false, "error": "Retry saving the current run first", "seed": run_seed, "dungeon": {}}
	if run_seed < 0:
		run_seed = SeedUtilsScript.new_seed()
	if not SeedUtilsScript.is_valid_seed(run_seed):
		return {"ok": false, "error": SeedUtilsScript.ERR_TOO_LARGE, "seed": run_seed, "dungeon": {}}
	var previous_run: Dictionary = run_manager.current_run.duplicate(true)
	if character.is_empty():
		character = PlayerCharacters.from_config(previous_run.get("config", {}))
	if not previous_run.is_empty():
		var abandon: Dictionary = run_manager.abandon_run()
		if not bool(abandon.get("ok", false)):
			return {"ok": false, "error": abandon.get("error", "Cannot abandon run"), "seed": run_seed, "dungeon": {}}
	if is_inside_tree() and get_tree().paused:
		get_tree().paused = false
	var config := DEFAULT_RUN_CONFIG.merged(NEW_RUN_OPTIONS, true) if enable_upgrade_cores else DEFAULT_RUN_CONFIG
	var result := start_run(run_seed, PlayerCharacters.with_character(config, character))
	if not bool(result.get("ok", false)) and not previous_run.is_empty():
		run_manager.restore_abandoned_run(previous_run)
	return result


## Same as start_run_with_seed() but reads the seed the player typed in the
## menu: empty text means a random seed; invalid text returns ok = false with
## SeedUtils' error message and leaves the current run alone.
func start_run_from_seed_text(text: String) -> Dictionary:
	if text.strip_edges().is_empty():
		return start_run_with_seed(RANDOM_SEED, "", true)
	var parsed: Dictionary = SeedUtilsScript.parse_seed(text)
	if not bool(parsed["ok"]):
		return {"ok": false, "error": parsed["error"], "seed": 0, "dungeon": {}}
	return start_run_with_seed(int(parsed["seed"]), "", true)


## Seed of the run in progress, or -1 when none is running.
func get_current_seed() -> int:
	if run_manager == null or run_manager.current_run.is_empty():
		return -1
	return int(run_manager.current_run.get("seed", -1))


func get_play_time_seconds() -> float:
	return play_time_seconds


func get_enemies_defeated() -> int:
	return enemies_defeated


func get_items_collected() -> int:
	return items_collected


func get_result_stats() -> Dictionary:
	return {
		"play_time_seconds": play_time_seconds,
		"enemies_defeated": enemies_defeated,
		"items_collected": items_collected,
	}


## Menu scene: call before change_scene_to_file("res://main.tscn").
## RANDOM_SEED queues a random seed (picked when the run starts).
static func queue_start_seed(run_seed: int = RANDOM_SEED, character: String = PlayerCharacters.DEFAULT_ID) -> void:
	_queued_character = character
	_queued_start_seed = maxi(run_seed, RANDOM_SEED)


static func has_queued_start_seed() -> bool:
	return _queued_start_seed != _NO_QUEUED_SEED


## Returns the queued seed and clears it, so the next main.tscn starts normally.
static func take_queued_start_seed() -> int:
	var run_seed := _queued_start_seed
	_queued_start_seed = _NO_QUEUED_SEED
	_queued_character = PlayerCharacters.DEFAULT_ID
	return run_seed


## Menu scene: call before change_scene_to_file("res://main.tscn") to continue
## from the active floor-start checkpoint.
static func queue_continue(records_dir_override: String = "") -> void:
	_queued_continue = true
	_queued_continue_records_dir = records_dir_override
	_queued_start_seed = _NO_QUEUED_SEED


static func has_queued_continue() -> bool:
	return _queued_continue


static func take_queued_continue() -> bool:
	var queued := _queued_continue
	_queued_continue = false
	_queued_continue_records_dir = ""
	return queued


func _build_checkpoint_summary() -> Dictionary:
	return {
		"floor": current_floor,
		"hp": player.get_current_hp() if player != null and is_instance_valid(player) else 0,
		"coins": room_reward_manager.coins if room_reward_manager != null else 0,
		"seed": get_current_seed(),
	}


## Fast-forwards from the active floor-start checkpoint through checkpoint_tick - 1,
## compares the reconstructed summary against the checkpoint, and switches safely
## to live mode only when verification passes (Decision 3).
func continue_from_checkpoint(progress_callback: Callable = Callable()) -> Dictionary:
	if run_manager == null:
		return {"ok": false, "error": "Production composition is not ready"}

	_begin_continue_sfx_suppression()
	var start_result: Dictionary = run_manager.begin_continue()
	if not bool(start_result.get("ok", false)):
		_restore_continue_sfx_suppression()
		return {"ok": false, "error": str(start_result.get("error", "Unable to restore unfinished run."))}

	var checkpoint: Dictionary = start_result["checkpoint"]
	var target_tick := int(checkpoint.get("checkpoint_tick", 0))
	var expected_summary: Dictionary = checkpoint.get("summary", {})

	for i in range(target_tick):
		step_fixed_tick()
		if progress_callback.is_valid() and target_tick > 0:
			progress_callback.call((float(i + 1) / float(target_tick)) * 100.0)

	var actual_summary := _build_checkpoint_summary()
	var compare := ActiveCheckpointRepositoryScript.compare_summary(expected_summary, actual_summary)
	if not bool(compare["ok"]):
		_exit_replay_mode_safely()
		return {"ok": false, "error": str(compare["error"])}

	_finish_continue_replay_to_live()
	return {"ok": true, "error": "", "floor": current_floor, "tick": current_tick, "summary": actual_summary}


func _begin_continue_sfx_suppression() -> void:
	_continue_fast_forwarding = true
	if sound_manager == null or _continue_sfx_suppression_active:
		return
	_continue_prev_sfx_suppressed = bool(sound_manager.is_gameplay_sfx_suppressed())
	_continue_sfx_suppression_active = true
	sound_manager.set_gameplay_sfx_suppressed(true)


func _restore_continue_sfx_suppression() -> void:
	_continue_fast_forwarding = false
	if not _continue_sfx_suppression_active:
		return
	_continue_sfx_suppression_active = false
	if sound_manager != null:
		sound_manager.set_gameplay_sfx_suppressed(_continue_prev_sfx_suppressed)


func _finish_continue_replay_to_live() -> void:
	_exit_replay_mode_safely()
	if run_manager != null and run_manager.current_run.get("status", "") == "in_progress":
		run_manager.current_run["tick_count"] = current_tick
	_maybe_open_level_up()


func _exit_replay_mode_safely() -> void:
	_replay_mode = false
	_restore_continue_sfx_suppression()
	_replay_inputs_by_tick.clear()
	_replay_actions.clear()
	_next_replay_action = 0
	if run_manager != null:
		run_manager.replay_source_record = {}
		# Replay metadata is only needed for verification; exiting replay returns to Live.
		if run_manager.current_run.get("status", "") == "in_progress":
			run_manager.current_run["replay_source_run_id"] = ""
	_attack_blocked_until_release = Input.is_action_pressed("attack")
	clear_tick_input()
	if player != null and is_instance_valid(player):
		player.set_replay_aim_locked(false)
		if is_instance_valid(settings_ui):
			player.set_auto_target_enabled(settings_ui.is_auto_aim_enabled())
			player.set_aim_assist_mode(settings_ui.get_aim_assist_mode())


func replay_last_run() -> Dictionary:
	if run_manager == null:
		return {"ok": false, "error": "Production composition is not ready"}
	return run_manager.replay_last_run()


func _on_result_popup_replay_requested() -> void:
	if is_instance_valid(result_popup):
		ScreenTransitionScript.run_covered(get_tree(), _replay_from_result)


func _replay_from_result() -> void:
	var replay_result: Dictionary = replay_last_run()
	if not bool(replay_result.get("ok", false)):
		result_popup.set_error(String(replay_result.get("error", "Replay failed")))


func _on_result_popup_new_run_requested() -> void:
	if is_instance_valid(result_popup):
		ScreenTransitionScript.run_covered(get_tree(), _new_run_from_result)


func _new_run_from_result() -> void:
	var play_again_seed := 0
	var finished_run := {}
	if run_manager != null:
		finished_run = run_manager.current_run if not run_manager.current_run.is_empty() else run_manager.last_run
		play_again_seed = int(finished_run.get("seed", 0))
	if not SeedUtilsScript.is_valid_seed(play_again_seed):
		result_popup.set_error("No completed run seed available")
		return
	var discard_current := not _pending_run_result.is_empty()
	var new_run_result: Dictionary = run_manager.start_new_run(play_again_seed,
		PlayerCharacters.with_character(DEFAULT_RUN_CONFIG.merged(NEW_RUN_OPTIONS, true), PlayerCharacters.from_config(finished_run.get("config", {}))),
		discard_current)
	if not bool(new_run_result.get("ok", false)):
		result_popup.set_error(String(new_run_result.get("error", "Could not start Play Again")))


func _on_result_popup_back_to_menu_requested() -> void:
	if not is_instance_valid(result_popup):
		return
	var leave_result: Dictionary = _leave_run_to_main_menu()
	if not bool(leave_result.get("ok", false)):
		result_popup.set_error(str(leave_result.get("error", "Could not leave the run")))


func register_item_definition(definition: ItemData) -> Dictionary:
	if item_database == null:
		return {"ok": false, "error": "Production composition is not ready"}
	return item_database.register_definition(definition)


func _target_covers_cell(target: Variant, target_cell: Vector2i) -> bool:
	if not _is_node_living_occupant(target):
		return false
	return Projectile.target_cells(target as Node).has(target_cell)


func _get_attack_target_at_cell(target_cell: Vector2i) -> Node:
	var occupant := _get_grid_occupant_at_cell(target_cell)
	if occupant != null:
		return occupant
	if _target_covers_cell(boss, target_cell):
		return boss
	for fighter in _combat_group:
		if _target_covers_cell(fighter, target_cell):
			return fighter
	return null


func _get_grid_occupant_at_cell(target_cell: Vector2i) -> Node:
	var target: Variant = _combat_targets_by_cell.get(target_cell, null)
	if _is_node_living_occupant(target):
		return target
	if _is_node_living_occupant(boss) and boss.get_cell() == target_cell:
		return boss
	for fighter in _combat_group:
		if _is_node_living_occupant(fighter) and fighter.get_cell() == target_cell:
			return fighter
	return null


func _is_projectile_boundary_passable(origin_cell: Vector2i, target_cell: Vector2i) -> bool:
	if room_controller == null:
		return true
	return room_controller.can_projectile_cross_cell(origin_cell, target_cell)


func _get_auto_target_candidates() -> Array:
	var candidates: Array = []
	var seen_ids: Dictionary = {}
	for target in _combat_targets_by_cell.values():
		if target == null or not is_instance_valid(target):
			continue
		if target.has_method("is_alive") and not bool(target.is_alive()):
			continue
		var target_id: int = target.get_instance_id()
		if not seen_ids.has(target_id):
			seen_ids[target_id] = true
			candidates.append(target)
	for target in _combat_group:
		if target == null or not is_instance_valid(target):
			continue
		if target.has_method("is_alive") and not bool(target.is_alive()):
			continue
		var target_id: int = target.get_instance_id()
		if not seen_ids.has(target_id):
			seen_ids[target_id] = true
			candidates.append(target)
	if boss != null and is_instance_valid(boss) and boss.is_alive():
		var boss_id: int = boss.get_instance_id()
		if not seen_ids.has(boss_id):
			seen_ids[boss_id] = true
			candidates.append(boss)
	return candidates


func _refresh_player_lock_on() -> void:
	if player != null and is_instance_valid(player):
		player.update_aim()
		player.queue_redraw()


func _is_target_in_explored_area(target: Node) -> bool:
	if room_controller == null:
		return true
	var target_cell := Vector2i(-1, -1)
	if target.has_method("get_cell"):
		var val: Variant = target.get_cell()
		if val is Vector2i:
			target_cell = val
	elif "cell" in target:
		var prop: Variant = target.get("cell")
		if prop is Vector2i:
			target_cell = prop
	if not dungeon_grid.in_bounds(target_cell):
		return false
	var room_index: int = room_controller.room_at(target_cell)
	return room_index == -1 or room_controller.has_visited_room(room_index)


func get_combat_group() -> Array:
	return _combat_group.duplicate()


func is_combat_end_countdown_active() -> bool:
	return _combat_end_countdown_active


func get_combat_end_timer() -> float:
	return _combat_end_timer


func _is_cell_occupied_for_enemy(target_cell: Vector2i) -> bool:
	if room_controller != null and room_controller.is_cell_locked(target_cell):
		return true
	if player != null and target_cell == player.cell:
		return true
	return _get_grid_occupant_at_cell(target_cell) != null


func _is_cell_occupied_for_boss(target_cell: Vector2i) -> bool:
	if room_controller != null and room_controller.is_cell_locked(target_cell):
		return true
	var target: Variant = _combat_targets_by_cell.get(target_cell, null)
	return _is_node_living_occupant(target)


func spawn_enemy(
	target_cell: Vector2i,
	initial_hp: int = EnemyScript.DEFAULT_MAX_HP
) -> Dictionary:
	return _spawn_enemy_for_archetype(target_cell, initial_hp, EnemyScript.Archetype.CRAWLER)


func _spawn_enemy_for_archetype(
	target_cell: Vector2i,
	initial_hp: int,
	archetype: EnemyScript.Archetype,
	room_index: int = -1
) -> Dictionary:
	if dungeon_grid == null or dungeon_renderer == null:
		return {
			"ok": false,
			"error": "Production composition is not ready",
			"enemy": null,
		}
	if player != null and target_cell == player.cell:
		return {
			"ok": false,
			"error": "cell_occupied_by_player",
			"enemy": null,
		}
	if _get_grid_occupant_at_cell(target_cell) != null:
		return {
			"ok": false,
			"error": "cell_already_occupied",
			"enemy": null,
		}
	if room_index != -1 and (room_controller == null or room_controller.room_at(target_cell) != room_index):
		return {"ok": false, "error": "cell_outside_spawn_room", "enemy": null}

	var enemy := EnemyScript.new()
	var setup_result: Dictionary = enemy.setup(dungeon_grid, target_cell, initial_hp)
	if not setup_result.get("ok", false):
		enemy.free()
		return {
			"ok": false,
			"error": str(setup_result.get("error", "Enemy setup failed")),
			"enemy": null,
		}

	enemy._set_archetype(archetype)
	enemy.set_fixed_tick_managed(true)
	enemy.died.connect(_on_enemy_died_effects.bind(enemy))
	enemy.died.connect(_on_combat_target_died.bind(target_cell, enemy))
	enemy.exploded.connect(_on_enemy_exploded)
	enemy.damaged.connect(_on_target_damaged.bind(enemy))
	enemy.aggro_entered.connect(_on_enemy_aggro_entered)
	enemy.moved.connect(_on_enemy_moved.bind(enemy))
	enemy.tree_exiting.connect(_on_combat_target_tree_exiting.bind(enemy))
	enemy.setup_ai(player, combat_manager, _is_cell_occupied_for_enemy)
	_combat_targets_by_cell[target_cell] = enemy
	_register_room_enemy(enemy, room_index)
	dungeon_renderer.add_child(enemy)
	if sound_manager != null:
		sound_manager.watch_enemy(enemy)
		sound_manager.play("enemy_spawn")
	CombatVfxScript.spawn(
		dungeon_renderer,
		&"enemy_spawn",
		enemy.global_position,
		Vector2.UP,
		float(int(archetype) + 1)
	)
	return {
		"ok": true,
		"error": "",
		"enemy": enemy,
	}


func _register_room_enemy(enemy: Enemy, room_index: int = -1) -> void:
	if room_controller == null:
		return
	if room_index == -1:
		room_index = room_controller.room_at(enemy.get_cell())
	if room_index < 0 or room_index >= room_controller.rooms.size():
		return

	if not enemy is BossScript:
		enemy.room_bounds = room_controller.get_room_rect(room_index)
	room_controller.register_enemy(enemy.get_instance_id(), room_index)
	if not _enemies_by_room.has(room_index):
		_enemies_by_room[room_index] = []
	_enemies_by_room[room_index].append(enemy)
	if room_enemy_counter != null and room_enemy_counter.room_index == room_index and not enemy is BossScript:
		room_enemy_counter.add_enemy(enemy)
	if is_room_grid_run() and room_controller.get_state(room_index) == RoomControllerScript.State.UNVISITED:
		enemy.hide()
		enemy.process_mode = Node.PROCESS_MODE_DISABLED


func spawn_boss(
	target_cell: Vector2i,
	initial_hp: int = BossScript.BOSS_MAX_HP,
	encounter_seed: int = 0
) -> Dictionary:
	if dungeon_grid == null or dungeon_renderer == null:
		return {
			"ok": false,
			"error": "Production composition is not ready",
			"boss": null,
		}
	if boss != null and is_instance_valid(boss) and boss.is_alive():
		return {
			"ok": false,
			"error": "boss_already_spawned",
			"boss": null,
		}
	if player != null and target_cell == player.cell:
		return {
			"ok": false,
			"error": "cell_occupied_by_player",
			"boss": null,
		}
	if _get_grid_occupant_at_cell(target_cell) != null:
		return {
			"ok": false,
			"error": "cell_already_occupied",
			"boss": null,
		}

	var new_boss: Boss = FloorRosterScript.new_boss(current_floor)
	var setup_result: Dictionary = new_boss.setup(dungeon_grid, target_cell, initial_hp)
	if not setup_result.get("ok", false):
		new_boss.free()
		return {
			"ok": false,
			"error": str(setup_result.get("error", "Boss setup failed")),
			"boss": null,
		}

	new_boss.set_encounter_seed(encounter_seed)
	if room_controller != null:
		var boss_room_idx: int = room_controller.room_at(target_cell)
		if boss_room_idx >= 0:
			new_boss.set_room_bounds(room_controller.get_room_rect(boss_room_idx))
	new_boss.set_fixed_tick_managed(true)
	new_boss.died.connect(_on_enemy_died_effects.bind(new_boss))
	new_boss.died.connect(_on_boss_died)
	new_boss.damaged.connect(_on_target_damaged.bind(new_boss))
	new_boss.aggro_entered.connect(_on_enemy_aggro_entered)
	new_boss.summon_minions_requested.connect(_on_boss_summon_minions_requested.bind(new_boss))
	new_boss.ground_slam_impacted.connect(_on_boss_slam)
	new_boss.charge_stunned.connect(_on_boss_charge_stunned)
	new_boss.tree_exiting.connect(_on_boss_tree_exiting.bind(new_boss))
	new_boss.setup_ai(player, combat_manager, _is_cell_occupied_for_boss)
	boss = new_boss
	_register_room_enemy(new_boss)
	dungeon_renderer.add_child(new_boss)
	if sound_manager != null:
		sound_manager.watch_boss(new_boss)
	if hud != null and hud.has_method("bind_boss"):
		var boss_name: String = FloorRosterScript.value(current_floor, "boss_name")
		hud.bind_boss(new_boss, L10nScript.t(boss_name) if not boss_name.is_empty() else "BOSS")
	return {
		"ok": true,
		"error": "",
		"boss": new_boss,
	}


func get_boss_minions() -> Array:
	var living: Array = []
	for minion in _boss_minions:
		if _is_node_living_occupant(minion):
			living.append(minion)
	return living


func _on_boss_summon_minions_requested(
	spawn_cells: Array[Vector2i],
	seed_value: int,
	boss_node: Boss
) -> void:
	if dungeon_grid == null or dungeon_renderer == null or room_controller == null:
		return
	if not is_instance_valid(boss_node) or not boss_node.is_alive():
		return

	var boss_room_bounds := boss_node.get_room_bounds()
	if not boss_room_bounds.has_area():
		return
	var boss_room_idx: int = room_controller.room_at(boss_room_bounds.position)
	if boss_room_idx < 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 1
	# Roll the types before looking at the room, so they depend on the seed only.
	var archetypes: Array[EnemyScript.Archetype] = []
	for i in BossScript.BOSS_PHASE2_MINION_COUNT:
		archetypes.append(FloorRosterScript.roll_minion(current_floor, rng))

	var candidate_cells: Array[Vector2i] = []
	for c in spawn_cells:
		if not candidate_cells.has(c):
			candidate_cells.append(c)

	if room_controller.has_variable_shapes or candidate_cells.size() < BossScript.BOSS_PHASE2_MINION_COUNT:
		# The spawn loop below skips blocked and repeated cells.
		candidate_cells.append_array(SeedUtilsScript.shuffled_cells(
			room_controller.get_room_rect(boss_room_idx), rng))

	var spawned_count := 0
	for spawn_cell in candidate_cells:
		if spawned_count >= BossScript.BOSS_PHASE2_MINION_COUNT:
			break
		if room_controller.room_at(spawn_cell) != boss_room_idx:
			continue
		if not dungeon_grid.is_walkable(spawn_cell):
			continue
		if player != null and spawn_cell == player.cell:
			continue
		if room_controller.has_variable_shapes and not _is_safe_room_spawn(spawn_cell, boss_room_idx):
			continue
		if _get_grid_occupant_at_cell(spawn_cell) != null:
			continue
		var archetype: EnemyScript.Archetype = archetypes[spawned_count]
		var initial_hp: int = EnemyScript.get_archetype_base_hp(archetype)
		if current_floor > 1:
			initial_hp = int(ceil(initial_hp * get_floor_hp_multiplier()))
		var res: Dictionary = _spawn_enemy_for_archetype(
			spawn_cell,
			initial_hp,
			archetype,
			boss_room_idx
		)
		if not res.get("ok", false) or res.get("enemy") == null:
			continue
		var minion: Enemy = res["enemy"] as Enemy
		CombatVfxScript.spawn(
			dungeon_renderer,
			&"phase_portal",
			minion.global_position,
			Vector2.UP,
			1.0
		)
		if current_floor > 1:
			minion._damage_multiplier *= get_floor_damage_multiplier()
			minion._pool_damage_multiplier *= get_floor_damage_multiplier()
		_boss_minions.append(minion)
		if is_room_grid_run():
			if room_controller.get_state(boss_room_idx) == RoomControllerScript.State.IN_COMBAT:
				minion.show()
				minion.process_mode = Node.PROCESS_MODE_INHERIT
				minion.set_room_lock_aggro(true, true)
			elif boss_node.visible or (boss_node.has_method("is_aggro") and bool(boss_node.is_aggro())):
				if boss_node.visible:
					minion.show()
					minion.process_mode = Node.PROCESS_MODE_INHERIT
				minion._enter_aggro()
		else:
			minion.show()
			minion.process_mode = Node.PROCESS_MODE_INHERIT
			minion._enter_aggro()
		spawned_count += 1


func spawn_dungeon_enemies(_dungeon_seed: int, _dungeon: Dictionary) -> Array:
	# Room-grid enemies are intentionally not populated here. Eligible rooms
	# start two waves from _on_room_entered() to avoid startup/dormant overlap.
	return []


func _is_wave_combat_room(room_index: int) -> bool:
	if room_controller == null or room_index < 0 or room_index >= room_controller.rooms.size():
		return false
	if room_index >= room_types.size():
		return false
	if room_types[room_index] != RoomTypesScript.Type.COMBAT:
		return false
	var rect: Rect2i = room_controller.get_room_rect(room_index)
	if dungeon_grid != null:
		if rect.has_point(dungeon_grid.start_cell):
			return false
		if rect.has_point(_floor_boss_cell):
			return false
	return true


func _wave_rng_seed(room_index: int, wave_number: int) -> int:
	var h: int = (
		_wave_run_seed
		^ (room_index * WAVE_RNG_SALT)
		^ (wave_number * 0x45D9F3B)
	) & SeedUtilsScript.MAX_SEED
	h = (((h >> 16) ^ h) * 0x45D9F3B) & SeedUtilsScript.MAX_SEED
	h = (((h >> 16) ^ h) * 0x45D9F3B) & SeedUtilsScript.MAX_SEED
	h = (h >> 16) ^ h
	return h & SeedUtilsScript.MAX_SEED


func _start_room_wave(room_index: int) -> Dictionary:
	if not _is_wave_combat_room(room_index):
		return {"ok": false, "error": "room_not_eligible", "spawned": 0}
	if _wave_states_by_room.has(room_index):
		return _retry_pending_room_wave(room_index)
	if room_controller == null:
		return {"ok": false, "error": "room_controller_missing", "spawned": 0}

	room_controller.hold_room_clear(room_index)
	var state := {
		"phase": 1,
		"wave1_remaining": 0,
		"wave2_remaining": 0,
		"wave1_ids": {},
		"wave2_ids": {},
		"wave1_pending": false,
		"wave2_pending": false,
		"pending_error": "",
	}
	_wave_states_by_room[room_index] = state
	var wave_result: Dictionary = _spawn_room_wave(room_index, 1)
	state["wave1_remaining"] = int(wave_result.get("spawned", 0))
	for enemy in wave_result.get("enemies", []):
		if is_instance_valid(enemy):
			state["wave1_ids"][enemy.get_instance_id()] = true
	if not wave_result.get("ok", false):
		state["wave1_pending"] = true
		state["pending_error"] = str(wave_result.get("error", "wave_spawn_failed"))
		_wave_states_by_room[room_index] = state
		return {
			"ok": false,
			"error": str(wave_result.get("error", "wave_spawn_failed")),
			"spawned": 0,
		}
	_wave_states_by_room[room_index] = state
	return {"ok": true, "error": "", "spawned": state["wave1_remaining"]}


func _spawn_room_wave(room_index: int, wave_number: int) -> Dictionary:
	if room_controller == null or dungeon_grid == null or dungeon_renderer == null:
		return {"ok": false, "error": "composition_missing", "spawned": 0, "enemies": []}
	if not _is_wave_combat_room(room_index):
		return {"ok": false, "error": "room_not_eligible", "spawned": 0, "enemies": []}

	var rect: Rect2i = room_controller.get_room_rect(room_index)
	var rng := RandomNumberGenerator.new()
	rng.seed = _wave_rng_seed(room_index, wave_number)
	var count: int = mini(rng.randi_range(2, 4) + FLOOR_EXTRA_ENEMIES * maxi(current_floor - 1, 0), 6)
	if room_controller.has_variable_shapes:
		# Scale gently by usable floor area without collapsing Floor 2+ waves back to 2.
		var min_count: int = 2 if current_floor <= 1 else 3
		count = clampi(roundi(count * _room_floor_area(rect) / 117.0), min_count, count)
	# Roll the types before looking at the room, so they depend on the seed only.
	var archetypes: Array[EnemyScript.Archetype] = []
	for i in count:
		archetypes.append(_roll_enemy_archetype(rng))
	var candidates: Array[Vector2i] = []
	var near_doors: Array[Vector2i] = []
	for cell in SeedUtilsScript.shuffled_cells(rect, rng):
		if not _can_spawn_wave_enemy(cell, room_index):
			continue
		# Wave 1 starts while the player stands in a doorway. Keeping clear of
		# every door, not just that one, gives the same cells from any of them.
		if wave_number == 1 and room_controller.is_near_door(cell, room_index):
			near_doors.append(cell)
		else:
			candidates.append(cell)
	# Only for rooms too small to keep clear of all their doors.
	candidates.append_array(near_doors)
	if candidates.size() < 2:
		return {"ok": false, "error": "not_enough_spawn_cells", "spawned": 0, "enemies": []}

	var spawned: Array = []
	var spawn_count: int = mini(count, candidates.size())
	var boss_room: int = -1
	if _floor_boss_cell != Vector2i(-1, -1):
		boss_room = room_controller.room_at(_floor_boss_cell)
	var boss_adjacent: bool = (
		boss_room != -1
		and room_controller.get_neighbors(room_index).has(boss_room)
	)

	for idx in range(spawn_count):
		var archetype: EnemyScript.Archetype = archetypes[idx]
		var initial_hp: int = _get_archetype_initial_hp(archetype, boss_adjacent)
		if current_floor > 1:
			initial_hp = int(ceil(initial_hp * get_floor_hp_multiplier()))
		var res: Dictionary = _spawn_enemy_for_archetype(
			candidates[idx],
			initial_hp,
			archetype,
			room_index
		)
		if not res.get("ok", false) or res.get("enemy") == null:
			continue
		var enemy: Node = res["enemy"]
		enemy.loot_index = room_index * 12 + (wave_number - 1) * 6 + idx
		enemy.resurrection_seed = SeedUtilsScript.floor_seed(int(run_manager.get_current_seed()) if run_manager != null and run_manager.has_method("get_current_seed") else 0, current_floor)
		if boss_adjacent:
			enemy._damage_multiplier = 1.25
			enemy._pool_damage_multiplier = 1.25
		if current_floor > 1:
			enemy._damage_multiplier *= get_floor_damage_multiplier()
			enemy._pool_damage_multiplier *= get_floor_damage_multiplier()
		spawned.append(enemy)

	if spawned.size() != spawn_count:
		_abort_partial_wave_spawn(spawned, room_index)
		return {
			"ok": false,
			"error": "wave_registration_failed",
			"spawned": 0,
			"enemies": [],
		}

	if room_enemy_counter != null and room_enemy_counter.room_index == room_index:
		room_enemy_counter.set_wave(wave_number, _enemies_by_room.get(room_index, []))
	return {
		"ok": true,
		"error": "",
		"spawned": spawned.size(),
		"enemies": spawned,
	}


## Floor cells of a room, not counting cells that started with an obstacle.
## Breaking crates must not change it: the enemy count depends on it.
func _room_floor_area(rect: Rect2i) -> int:
	var area := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if dungeon_grid.is_floor(Vector2i(x, y)):
				area += 1
	for entry in room_obstacles:
		if rect.has_point(entry["cell"]):
			area -= 1
	return area


func _can_spawn_wave_enemy(cell: Vector2i, room_index: int) -> bool:
	if not dungeon_grid.is_walkable(cell):
		return false
	# A broken crate must not open a new spawn cell.
	if room_obstacles.any(func(entry: Dictionary) -> bool: return entry["cell"] == cell):
		return false
	if player != null and cell == player.cell:
		return false
	if cell == _floor_boss_cell:
		return false
	if boss != null and is_instance_valid(boss) and cell == boss.get_cell():
		return false
	if _get_grid_occupant_at_cell(cell) != null:
		return false
	if room_controller.has_variable_shapes:
		return _is_safe_room_spawn(cell, room_index)
	for door in room_controller.room_doors[room_index]:
		if absi(cell.x - door.x) + absi(cell.y - door.y) <= 3:
			return false
	return true


## Leave two clear tiles around the player and keep the immediate door
## approach free. A pending wave retries when the player moves.
func _is_safe_room_spawn(cell: Vector2i, room_index: int) -> bool:
	var player_cell := player.cell if player != null else Vector2i(-999, -999)
	return room_controller.has_spawn_clearance(cell, room_index, player_cell) \
		and (spike_traps == null or not spike_traps.has_trap(cell))


func _abort_partial_wave_spawn(spawned: Array, room_index: int) -> void:
	for enemy in spawned:
		if not is_instance_valid(enemy):
			continue
		if room_enemy_counter != null and room_enemy_counter.room_index == room_index:
			room_enemy_counter.discard_enemy(enemy.get_instance_id())
		if enemy.has_method("get_cell"):
			var enemy_cell: Vector2i = enemy.get_cell()
			if _combat_targets_by_cell.get(enemy_cell, null) == enemy:
				_combat_targets_by_cell.erase(enemy_cell)
		if room_controller != null:
			room_controller.on_enemy_died(enemy.get_instance_id())
		_remove_from_combat_group(enemy)
		if _enemies_by_room.has(room_index):
			var room_enemies: Array = _enemies_by_room[room_index]
			room_enemies.erase(enemy)
			_enemies_by_room[room_index] = room_enemies
		enemy.queue_free()


func _retry_pending_room_wave(room_index: int) -> Dictionary:
	if not _wave_states_by_room.has(room_index):
		return {"ok": false, "error": "wave_state_missing", "spawned": 0}
	if room_controller == null:
		return {"ok": false, "error": "room_controller_missing", "spawned": 0}

	var state: Dictionary = _wave_states_by_room[room_index]
	if int(state.get("phase", 0)) == 1 and bool(state.get("wave1_pending", false)):
		var wave1_result: Dictionary = _spawn_room_wave(room_index, 1)
		if not wave1_result.get("ok", false):
			state["pending_error"] = str(wave1_result.get("error", "wave_spawn_failed"))
			_wave_states_by_room[room_index] = state
			return {"ok": false, "error": state["pending_error"], "spawned": 0}
		state["wave1_pending"] = false
		state["pending_error"] = ""
		state["wave1_remaining"] = int(wave1_result.get("spawned", 0))
		state["wave1_ids"].clear()
		for enemy in wave1_result.get("enemies", []):
			if is_instance_valid(enemy):
				state["wave1_ids"][enemy.get_instance_id()] = true
		_wave_states_by_room[room_index] = state
		_set_room_lock_aggro(room_index, true, true)
		return {"ok": true, "error": "", "spawned": state["wave1_remaining"]}

	if int(state.get("phase", 0)) == 2 and bool(state.get("wave2_pending", false)):
		var wave2_result: Dictionary = _spawn_room_wave(room_index, 2)
		if not wave2_result.get("ok", false):
			state["pending_error"] = str(wave2_result.get("error", "wave_spawn_failed"))
			_wave_states_by_room[room_index] = state
			return {"ok": false, "error": state["pending_error"], "spawned": 0}
		state["wave2_pending"] = false
		state["pending_error"] = ""
		state["wave2_remaining"] = int(wave2_result.get("spawned", 0))
		state["wave2_ids"].clear()
		for enemy in wave2_result.get("enemies", []):
			if is_instance_valid(enemy):
				state["wave2_ids"][enemy.get_instance_id()] = true
		_wave_states_by_room[room_index] = state
		_set_room_lock_aggro(room_index, true, true)
		room_controller.release_room_clear(room_index)
		return {"ok": true, "error": "", "spawned": state["wave2_remaining"]}

	return {"ok": false, "error": "wave_not_pending", "spawned": 0}


func _retry_pending_room_waves() -> void:
	for room_index in _wave_states_by_room.keys():
		var state: Dictionary = _wave_states_by_room[room_index]
		if bool(state.get("wave1_pending", false)) or bool(state.get("wave2_pending", false)):
			_retry_pending_room_wave(int(room_index))


func _find_enemy_room_index(target: Node) -> int:
	if target == null:
		return -1
	for room_index in _enemies_by_room:
		var enemies: Array = _enemies_by_room[room_index]
		if enemies.has(target):
			return int(room_index)
	return -1


func _remove_enemy_from_room_tracking(target: Node) -> void:
	if target == null:
		return
	for room_index in _enemies_by_room.keys():
		var room_enemies: Array = _enemies_by_room[room_index]
		var removed := false
		for index in range(room_enemies.size() - 1, -1, -1):
			if room_enemies[index] == target:
				room_enemies.remove_at(index)
				removed = true
		if removed:
			if room_enemies.is_empty():
				_enemies_by_room.erase(room_index)
			else:
				_enemies_by_room[room_index] = room_enemies


func _advance_room_wave(room_index: int, target_id: int) -> void:
	if room_controller == null:
		return
	if not _wave_states_by_room.has(room_index):
		return

	var state: Dictionary = _wave_states_by_room[room_index]
	if int(state.get("phase", 0)) == 1:
		if not state["wave1_ids"].has(target_id):
			_wave_states_by_room[room_index] = state
			return
		state["wave1_ids"].erase(target_id)
		state["wave1_remaining"] = maxi(
			int(state.get("wave1_remaining", 0)) - 1,
			0
		)
		if int(state["wave1_remaining"]) == 0:
			var wave2_result: Dictionary = _spawn_room_wave(room_index, 2)
			state["phase"] = 2
			state["wave2_remaining"] = int(wave2_result.get("spawned", 0))
			state["wave2_ids"].clear()
			for enemy in wave2_result.get("enemies", []):
				if is_instance_valid(enemy):
					state["wave2_ids"][enemy.get_instance_id()] = true
			if not wave2_result.get("ok", false) or int(state["wave2_remaining"]) <= 0:
				state["wave2_pending"] = true
				state["pending_error"] = str(wave2_result.get("error", "wave_spawn_failed"))
				state["wave2_remaining"] = 0
			else:
				state["wave2_pending"] = false
			_wave_states_by_room[room_index] = state
			_set_room_lock_aggro(room_index, true, true)
			if not bool(state["wave2_pending"]):
				room_controller.release_room_clear(room_index)
		else:
			_wave_states_by_room[room_index] = state
	elif int(state.get("phase", 0)) == 2:
		if not state["wave2_ids"].has(target_id):
			_wave_states_by_room[room_index] = state
			return
		state["wave2_ids"].erase(target_id)
		state["wave2_remaining"] = maxi(
			int(state.get("wave2_remaining", 0)) - 1,
			0
		)
		if int(state["wave2_remaining"]) == 0:
			state["phase"] = 3
		_wave_states_by_room[room_index] = state


func _roll_room_enemy_count(_room_size: Vector2i, rng: RandomNumberGenerator) -> int:
	return rng.randi_range(2, 4)


func _find_boss_adjacent_room_indices(
	dungeon: Dictionary,
	boss_cell: Vector2i
) -> Dictionary:
	var adjacent: Dictionary = {}
	var rooms: Array = dungeon.get("rooms", [])
	var tiles: Array = dungeon.get("tiles", [])
	var room_rects: Array[Rect2i] = []
	var boss_index: int = -1
	for i in rooms.size():
		var room: Variant = rooms[i]
		if not (room is Dictionary):
			room_rects.append(Rect2i())
			continue
		var rect := Rect2i(
			room.get("position", Vector2i.ZERO),
			room.get("size", Vector2i.ZERO)
		)
		room_rects.append(rect)
		if rect.has_point(boss_cell):
			boss_index = i

	if boss_index == -1:
		return adjacent

	var room_neighbors: Variant = dungeon.get("room_neighbors")
	if room_neighbors is Array \
			and room_neighbors.size() == rooms.size() \
			and boss_index >= 0 \
			and boss_index < room_neighbors.size():
		for neighbor_index in room_neighbors[boss_index]:
			if typeof(neighbor_index) == TYPE_INT \
					and neighbor_index >= 0 \
					and neighbor_index < rooms.size():
				adjacent[neighbor_index] = true
		return adjacent

	if room_controller != null:
		for neighbor_index in room_controller.get_neighbors(boss_index):
			if typeof(neighbor_index) == TYPE_INT \
					and neighbor_index >= 0 \
					and neighbor_index < rooms.size():
				adjacent[neighbor_index] = true
		if not adjacent.is_empty():
			return adjacent

	var boss_rect: Rect2i = room_rects[boss_index]
	for candidate_index in rooms.size():
		if candidate_index == boss_index:
			continue
		var candidate_rect: Rect2i = room_rects[candidate_index]
		if _rooms_share_edge(boss_rect, candidate_rect) \
				or _rooms_connected_by_direct_path(
					boss_rect,
					candidate_rect,
					room_rects,
					boss_index,
					candidate_index,
					tiles
				):
			adjacent[candidate_index] = true
	return adjacent


func _rooms_share_edge(a: Rect2i, b: Rect2i) -> bool:
	var horizontal: bool = (
		a.position.x == b.end.x
		or b.position.x == a.end.x
	) and (
		a.position.y < b.end.y
		and b.position.y < a.end.y
	)
	var vertical: bool = (
		a.position.y == b.end.y
		or b.position.y == a.end.y
	) and (
		a.position.x < b.end.x
		and b.position.x < a.end.x
	)
	return horizontal or vertical


func _rooms_connected_by_direct_path(
	boss_rect: Rect2i,
	candidate_rect: Rect2i,
	room_rects: Array[Rect2i],
	boss_index: int,
	candidate_index: int,
	tiles: Array
) -> bool:
	var boss_center: Vector2i = boss_rect.position + boss_rect.size / 2
	var queue: Array[Dictionary] = [{"cell": boss_center, "bad": false}]
	var head: int = 0
	var visited_good: Dictionary = {}
	var visited_bad: Dictionary = {}

	while head < queue.size():
		var state: Dictionary = queue[head]
		head += 1
		var cell: Vector2i = state["cell"]
		var bad: bool = bool(state["bad"])
		if bad:
			if visited_bad.has(cell):
				continue
			visited_bad[cell] = true
		else:
			if visited_good.has(cell):
				continue
			visited_good[cell] = true

		if candidate_rect.has_point(cell) and cell != boss_center:
			if not bad:
				return true

		for step in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next_cell: Vector2i = cell + step
			if next_cell.y < 0 or next_cell.y >= tiles.size():
				continue
			if next_cell.x < 0 or next_cell.x >= tiles[next_cell.y].size():
				continue
			if tiles[next_cell.y][next_cell.x] != DungeonGrid.FLOOR:
				continue
			if candidate_rect.has_point(next_cell) and not bad:
				return true

			var next_bad: bool = bad
			if not candidate_rect.has_point(next_cell) \
					and not boss_rect.has_point(next_cell):
				for i in room_rects.size():
					if i == boss_index or i == candidate_index:
						continue
					if room_rects[i].has_point(next_cell):
						next_bad = true
						break
			queue.append({"cell": next_cell, "bad": next_bad})
	return false


func _roll_enemy_archetype(rng: RandomNumberGenerator) -> EnemyScript.Archetype:
	return FloorRosterScript.roll_enemy(current_floor, rng)


func _get_archetype_initial_hp(
	archetype: EnemyScript.Archetype,
	boss_adjacent: bool = false
) -> int:
	var base_hp: int = EnemyScript.get_archetype_base_hp(archetype)
	if boss_adjacent:
		return int(floor(float(base_hp) * 1.25))
	return base_hp


func spawn_test_target(target_cell: Vector2i, initial_hp: int = 30) -> Node:
	if dungeon_grid == null or not dungeon_grid.is_walkable(target_cell):
		return null
	if _get_grid_occupant_at_cell(target_cell) != null:
		return null
	var dummy := CombatDummyScript.new()
	dungeon_renderer.add_child(dummy)
	dummy.setup(target_cell, dungeon_grid, initial_hp)
	_combat_targets_by_cell[target_cell] = dummy
	dummy.died.connect(_on_combat_target_died.bind(target_cell, dummy))
	dummy.damaged.connect(_on_target_damaged.bind(dummy))
	return dummy


func toggle_test_target_in_front() -> Node:
	if not _can_toggle_test_target() or not is_instance_valid(player):
		return null
	var target_cell: Vector2i = player.cell + player.facing_direction
	var existing: Node = _get_grid_occupant_at_cell(target_cell)
	if existing is CombatDummy:
		_combat_targets_by_cell.erase(target_cell)
		existing.queue_free()
	if existing != null:
		return null
	return spawn_test_target(target_cell)


func _can_toggle_test_target() -> bool:
	return (
		OS.is_debug_build() and not _replay_mode and is_instance_valid(run_manager)
		and run_manager.current_run.get("status") == "in_progress"
	)


func _on_enemy_moved(old_cell: Vector2i, new_cell: Vector2i, enemy: Node) -> void:
	if _combat_targets_by_cell.get(old_cell, null) == enemy:
		_combat_targets_by_cell.erase(old_cell)
	if not is_instance_valid(enemy):
		return
	# Repair stale duplicate registrations from the same enemy before applying
	# the destination update.
	for key in _combat_targets_by_cell.keys():
		if key != new_cell and _combat_targets_by_cell[key] == enemy:
			_combat_targets_by_cell.erase(key)
	# A charging Rusher can pass through another entity; keep that entity registered.
	var occupant: Variant = _combat_targets_by_cell.get(new_cell, null)
	if occupant != enemy and _is_node_living_occupant(occupant):
		# Not in the cell map any more, but it must keep receiving ticks or it
		# freezes mid-charge.
		_overlapping_enemies[enemy] = true
		return
	_overlapping_enemies.erase(enemy)
	_combat_targets_by_cell[new_cell] = enemy


func _on_enemy_aggro_entered(enemy: Node) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	if enemy.has_method("is_alive") and not bool(enemy.is_alive()):
		return
	if not _combat_group.has(enemy):
		_combat_group.append(enemy)
	if _combat_end_countdown_active:
		_combat_end_countdown_active = false
		_combat_end_timer = 0.0
	if player != null and not player.is_in_combat():
		player.start_combat()


func _remove_from_combat_group(enemy: Node) -> void:
	var idx: int = _combat_group.find(enemy)
	if idx == -1:
		return
	_combat_group.remove_at(idx)
	if _combat_group.is_empty() and player != null and player.is_in_combat():
		_combat_end_countdown_active = true
		_combat_end_timer = COMBAT_END_GRACE_PERIOD


## --- Hit feedback (visual only) -----------------------------------------------
## Reseeds the visual RNGs and clears effects from the previous floor.
func _reset_hit_effects(floor_seed: int) -> void:
	if hit_effects != null:
		hit_effects.setup(HitEffectsScript.effects_rng(floor_seed))
	for effect in get_tree().get_nodes_in_group(&"combat_vfx"):
		if is_instance_valid(effect) and effect.get_parent() == dungeon_renderer:
			effect.queue_free()
	camera_director.reset(floor_seed)
	screen_shake = camera_director.shake


## A defeated enemy fades out where it stood, with a puff of dust.
func _on_enemy_died_effects(source: Node, enemy: Node) -> void:
	if hit_effects == null or not is_instance_valid(enemy) \
			or not enemy.has_method("get_death_visual"):
		return
	var visual: Dictionary = enemy.get_death_visual(source)
	# Empty for an Exploder: its blast has its own dust (_on_enemy_exploded).
	if visual.is_empty():
		return
	hit_effects.spawn_death(visual["position"], visual)
	var archetype_index := int(enemy.get_archetype()) if enemy.has_method("get_archetype") else 0
	CombatVfxScript.spawn(
		dungeon_renderer,
		&"enemy_death",
		visual["position"],
		Vector2.UP,
		float(archetype_index) + 1.0
	)


func _on_enemy_exploded(world_position: Vector2) -> void:
	if hit_effects != null:
		hit_effects.spawn_dust(world_position, HitEffectsScript.EXPLOSION_DUST_COUNT)
	CombatVfxScript.spawn(dungeon_renderer, &"explosion", world_position, Vector2.UP, 1.25)
	if screen_shake != null:
		var direction := player.global_position - world_position
		screen_shake.add_impact(Vector2.DOWN if direction.is_zero_approx() else direction, ScreenShakeScript.EXPLOSION_TRAUMA)
	_trigger_heavy_hitstop_in_tick()


## Moves the camera by this frame's shake offset. The offset is in screen pixels,
## the camera offset in world units, hence the zoom division.
func _update_screen_shake(delta: float) -> void:
	if dungeon_camera == null or screen_shake == null:
		return
	camera_director.update_shake(delta)


func _on_combat_target_died(_source: Node, target_cell: Vector2i, target: Node) -> void:
	_trigger_heavy_hitstop_in_tick()
	_overlapping_enemies.erase(target)
	var current_cell: Vector2i = target_cell
	if is_instance_valid(target) and target.has_method("get_cell"):
		current_cell = target.get_cell()
	if _combat_targets_by_cell.get(current_cell, null) == target:
		_combat_targets_by_cell.erase(current_cell)
	if _combat_targets_by_cell.get(target_cell, null) == target:
		_combat_targets_by_cell.erase(target_cell)
	if is_instance_valid(target) and target is Enemy \
			and not target is Boss and not target is CombatDummy:
		var enemy_id: int = target.get_instance_id()
		if not _counted_enemy_death_ids.has(enemy_id):
			_counted_enemy_death_ids[enemy_id] = true
			enemies_defeated += 1
	if target is Enemy and room_reward_manager != null:
		var player_kill: bool = _source == player or (_source is Projectile and _source.owner_actor == player)
		var eligible: bool = player_kill and not _boss_minions.has(target)
		room_reward_manager.drop_enemy_loot(current_cell, target.get_archetype(), eligible, target.loot_index)
	_remove_from_combat_group(target)
	_boss_minions.erase(target)
	var wave_room_index: int = _find_enemy_room_index(target)
	if room_enemy_counter != null and room_enemy_counter.room_index == wave_room_index and target != null:
		room_enemy_counter.mark_removed(target.get_instance_id())
	if room_controller != null and target != null:
		room_controller.on_enemy_died(target.get_instance_id())
	if wave_room_index != -1:
		_advance_room_wave(wave_room_index, target.get_instance_id())
	_remove_enemy_from_room_tracking(target)
	if is_instance_valid(target):
		target.queue_free()


func _on_combat_target_tree_exiting(target: Node) -> void:
	_overlapping_enemies.erase(target)
	if _clearing_combat_targets:
		return
	if target != null and target.has_method("get_cell"):
		var current_cell: Vector2i = target.get_cell()
		if _combat_targets_by_cell.get(current_cell, null) == target:
			_combat_targets_by_cell.erase(current_cell)
	var stale_keys: Array = []
	for key in _combat_targets_by_cell:
		if _combat_targets_by_cell[key] == target:
			stale_keys.append(key)
	for key in stale_keys:
		_combat_targets_by_cell.erase(key)
	_boss_minions.erase(target)
	_remove_from_combat_group(target)
	var room_index := _find_enemy_room_index(target)
	_remove_enemy_from_room_tracking(target)
	if room_index != -1:
		_defer_unregistered_enemy(target, room_index)


func _on_boss_tree_exiting(target: Node) -> void:
	if _clearing_combat_targets:
		return
	if boss == target:
		boss = null
	if _pending_defeated_boss == target:
		_pending_defeated_boss = null
	_remove_from_combat_group(target)
	_defer_unregistered_enemy(target)


func _defer_unregistered_enemy(target: Node, room_index: int = -1) -> void:
	if room_controller != null:
		# External removals can happen while the scene is shutting down.
		# Normal enemy deaths update the count immediately in their fixed tick.
		_on_room_enemy_removed.call_deferred(
			target.get_instance_id(), room_controller.get_instance_id(), room_index
		)


func _on_room_enemy_removed(enemy_id: int, controller_id: int, room_index: int) -> void:
	if is_inside_tree() and room_controller != null and room_controller.get_instance_id() == controller_id:
		if room_enemy_counter != null and room_enemy_counter.room_index == room_index:
			room_enemy_counter.mark_removed(enemy_id)
		room_controller.on_enemy_died(enemy_id)
		if room_index != -1:
			_advance_room_wave(room_index, enemy_id)


func _reset_combat_state() -> void:
	if room_enemy_counter != null:
		room_enemy_counter.reset()
	if hud != null:
		hud.clear_locked_door_hint()
	if hitstop_controller != null:
		hitstop_controller.reset()
	_clear_combat_targets()
	_combat_group.clear()
	_arrow_poison_by_target.clear()
	_arrow_rain_zones.clear()
	_combat_end_countdown_active = false
	_combat_end_timer = 0.0
	_pending_boss_victory_retry = false
	_boss_victory_retry_timer = 0.0
	_wave_states_by_room.clear()
	_clear_poison_pools()
	if player != null:
		player.end_combat()
		player.reset_active_skill_cooldowns()


func _clear_poison_pools() -> void:
	# Pools live under whatever node their enemy had, so find them by group, not by parent.
	if is_inside_tree():
		for pool in get_tree().get_nodes_in_group(PoisonPoolScript.GROUP_NAME):
			if is_instance_valid(pool) and pool.has_method("clear_and_free"):
				pool.clear_and_free()
		for lava in get_tree().get_nodes_in_group(LavaZoneScript.GROUP_NAME):
			if is_instance_valid(lava) and lava.has_method("clear_and_free"):
				lava.clear_and_free()
		for orb in get_tree().get_nodes_in_group(MoltenOrbScript.GROUP_NAME):
			if is_instance_valid(orb) and orb.has_method("clear_and_free"):
				orb.clear_and_free()
	if player != null and is_instance_valid(player):
		player.clear_all_movement_slows()
		if player.has_method("clear_burn"):
			player.clear_burn()


func _clear_combat_targets() -> void:
	_clearing_combat_targets = true
	var targets_to_free: Array = []
	var seen_ids: Dictionary = {}
	var collect_target := func(node: Variant) -> void:
		if node == null or not is_instance_valid(node):
			return
		if node is Node and (node as Node).is_queued_for_deletion():
			return
		var id: int = (node as Object).get_instance_id()
		if seen_ids.has(id):
			return
		seen_ids[id] = true
		targets_to_free.append(node)

	for target in _combat_targets_by_cell.values():
		collect_target.call(target)
	for minion in _boss_minions:
		collect_target.call(minion)
	for room_enemies in _enemies_by_room.values():
		if room_enemies is Array:
			for room_enemy in room_enemies:
				collect_target.call(room_enemy)
	for combat_member in _combat_group:
		collect_target.call(combat_member)

	_combat_targets_by_cell.clear()
	_boss_minions.clear()
	_enemies_by_room.clear()
	_combat_group.clear()

	for target in targets_to_free:
		if is_instance_valid(target):
			target.queue_free()
	_combat_targets_by_cell.clear()
	for room_enemies in _enemies_by_room.values():
		for enemy in room_enemies:
			if is_instance_valid(enemy):
				enemy.queue_free()
	for enemy in _combat_group:
		if is_instance_valid(enemy):
			enemy.queue_free()
	for overlapping in _overlapping_enemies.keys():
		if is_instance_valid(overlapping):
			overlapping.queue_free()
	_overlapping_enemies.clear()
	if is_instance_valid(boss):
		boss.queue_free()
	boss = null
	if hud != null and hud.has_method("hide_boss_health_bar"):
		hud.hide_boss_health_bar()
	_free_pending_defeated_boss()
	_clearing_combat_targets = false
	if is_inside_tree():
		for projectile in get_tree().get_nodes_in_group(EnemyScript.ENEMY_PROJECTILE_GROUP):
			if is_ancestor_of(projectile):
				projectile.queue_free()


## Spawns a purely visual floating damage/heal number at [param world_position].
func spawn_damage_number(
	amount: int,
	world_position: Vector2,
	display_color: Color = DamageNumberScript.ENEMY_HIT_COLOR,
	prefix: String = "-"
) -> Node:
	if dungeon_renderer == null or amount <= 0:
		return null
	var indicator := DamageNumberScript.new()
	indicator.setup(
		amount,
		world_position,
		display_color,
		DamageNumberScript.DEFAULT_LIFETIME,
		DamageNumberScript.DEFAULT_FLOAT_DISTANCE,
		prefix
	)
	dungeon_renderer.add_child(indicator)
	_damage_numbers.append(indicator)
	return indicator


## Returns currently alive floating damage number nodes (excluding freed/queued ones).
func get_active_damage_numbers() -> Array:
	var active: Array = []
	for node in _damage_numbers:
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			active.append(node)
	_damage_numbers = active.duplicate()
	return active


func _clear_damage_numbers() -> void:
	for node in _damage_numbers:
		if is_instance_valid(node):
			node.queue_free()
	_damage_numbers.clear()


func _trigger_heavy_hitstop_in_tick() -> void:
	if _in_fixed_tick and hitstop_controller != null:
		hitstop_controller.trigger_hit(true)


func _trigger_hitstop_from_damage_in_tick(amount: int, is_kill: bool) -> void:
	if _in_fixed_tick and hitstop_controller != null:
		hitstop_controller.trigger_hit_from_damage(amount, is_kill)


func _on_player_healed(amount: int) -> void:
	if player == null or not is_instance_valid(player) or amount <= 0:
		return
	spawn_damage_number(amount, player.position, DamageNumberScript.HEAL_COLOR, "+")


func _on_player_damaged(amount: int, source: Node) -> void:
	if player == null or not is_instance_valid(player):
		return
	spawn_damage_number(amount, player.position, DamageNumberScript.PLAYER_HIT_COLOR)
	if player.is_damage_over_time and player.is_alive():
		return  # Burn and lava ticks are not blows: no camera shake.
	if screen_shake != null:
		screen_shake.add_impact(_impact_direction(source, player), ScreenShakeScript.PLAYER_HIT_TRAUMA)
	if amount >= HitstopControllerScript.HEAVY_HIT_DAMAGE_THRESHOLD or not player.is_alive():
		_trigger_heavy_hitstop_in_tick()


func _on_target_damaged(amount: int, source: Node, target: Node) -> void:
	if target == null or not is_instance_valid(target):
		return
	spawn_damage_number(amount, target.position, DamageNumberScript.ENEMY_HIT_COLOR)
	if _applying_poison_damage:
		return  # Poison ticks are not blows: no hitstop and no camera kick.
	var is_kill: bool = target.has_method("is_alive") and not bool(target.is_alive())
	_trigger_hitstop_from_damage_in_tick(amount, is_kill)
	if screen_shake != null and (source == player or (source is Projectile and source.owner_actor == player)):
		var is_heavy := is_kill or amount >= HitstopControllerScript.HEAVY_HIT_DAMAGE_THRESHOLD
		screen_shake.add_impact(_impact_direction(source, target),
			ScreenShakeScript.ENEMY_HEAVY_HIT_TRAUMA if is_heavy else ScreenShakeScript.ENEMY_HIT_TRAUMA)
		if is_heavy:
			camera_director.punch()


func _impact_direction(source: Node, target: Node2D) -> Vector2:
	if source is Projectile:
		return source.velocity_dir
	return target.global_position - source.global_position if is_instance_valid(source) and source is Node2D else Vector2.ZERO


func _on_boss_slam(center_cell: Vector2i, _hit_player: bool, _damage: int) -> void:
	if screen_shake != null:
		var direction := player.position - dungeon_grid.cell_center(center_cell)
		screen_shake.add_impact(Vector2.DOWN if direction.is_zero_approx() else direction, ScreenShakeScript.SLAM_TRAUMA)


func _on_boss_charge_stunned(stop_cell: Vector2i, obstacle_cell: Vector2i, _stun_ticks: int) -> void:
	if screen_shake != null:
		var direction := Vector2(obstacle_cell - stop_cell)
		screen_shake.add_impact(Vector2.DOWN if direction.is_zero_approx() else direction, ScreenShakeScript.SLAM_TRAUMA)
	_collapse_boss_charge_obstacle(obstacle_cell)


## Authoritative owner of Boss charge obstacle collapse during live runs:
## updates obstacle state, frees the grid cell, and refreshes rubble rendering.
func _collapse_boss_charge_obstacle(obstacle_cell: Vector2i) -> void:
	var entry: Variant = _obstacle_at.get(obstacle_cell)
	if entry != null:
		if int(entry.get("kind", -1)) == RoomObstaclesScript.Kind.CRATE:
			damage_obstacle(obstacle_cell, maxi(int(entry.get("hits", RoomObstaclesScript.CRATE_HITS)), 1))
			return
		entry["collapsed"] = true
		_obstacle_at.erase(obstacle_cell)
	if dungeon_grid != null and dungeon_grid.is_cell_solid(obstacle_cell):
		dungeon_grid.set_cell_solid(obstacle_cell, false)
	if dungeon_renderer != null:
		dungeon_renderer.refresh_obstacles()
		dungeon_renderer.queue_redraw()


func _ensure_interact_input_action() -> void:
	if not InputMap.has_action("interact"):
		InputMap.add_action("interact")
	for existing in InputMap.action_get_events("interact"):
		if existing is InputEventKey:
			var key_ev := existing as InputEventKey
			if key_ev.keycode == KEY_F or key_ev.physical_keycode == KEY_F:
				return
	var ev := InputEventKey.new()
	ev.keycode = KEY_F
	ev.physical_keycode = KEY_F
	InputMap.action_add_event("interact", ev)


func _clear_treasure_chests() -> void:
	for chest in treasure_chests:
		if is_instance_valid(chest):
			if chest.get_parent() != null:
				chest.get_parent().remove_child(chest)
			chest.queue_free()
	treasure_chests.clear()
	if dungeon_renderer != null:
		dungeon_renderer.managed_chest_cells.clear()


func _spawn_treasure_chests(
	run_seed: int,
	dungeon: Dictionary,
	grid: DungeonGrid
) -> void:
	_clear_treasure_chests()
	if dungeon_renderer == null or grid == null:
		return
	var rooms_var: Variant = dungeon.get("rooms", [])
	if not (rooms_var is Array):
		return
	# Records from before the combat boons have an older GAMEPLAY_VERSION and are
	# rejected, so every playable record uses the full offer pool.
	var include_combat_boons := true
	for room_index in rooms_var.size():
		if room_index >= room_types.size() or room_types[room_index] != RoomTypesScript.Type.TREASURE:
			continue
		var room: Variant = rooms_var[room_index]
		if not (room is Dictionary):
			continue
		if typeof(room.get("position")) != TYPE_VECTOR2I or typeof(room.get("size")) != TYPE_VECTOR2I:
			continue
		var rect := Rect2i(room["position"], room["size"])
		var chest_cell: Vector2i = TreasureChestScript.get_chest_cell_for_room(rect, grid)
		if chest_cell.x < 0 or chest_cell.y < 0:
			continue
		var chest := TreasureChestScript.new()
		chest.name = "TreasureChest_%d" % room_index
		dungeon_renderer.add_child(chest)
		chest.setup(room_index, chest_cell, run_seed, dungeon_renderer.tileset, include_combat_boons,
			PlayerCharacters.find(player.player_class)["excluded_offers"])
		if _core_chests_enabled():
			chest.hold_core()
		if is_room_grid_run() and not room_controller.has_visited_room(room_index):
			chest.hide()
		dungeon_renderer.managed_chest_cells[chest_cell] = true
		treasure_chests.append(chest)
	dungeon_renderer.queue_redraw()


func get_treasure_chests() -> Array[TreasureChest]:
	return treasure_chests.duplicate()


func get_adjacent_unopened_chest() -> TreasureChest:
	if player == null or not is_instance_valid(player):
		return null
	for chest in treasure_chests:
		if is_instance_valid(chest) and not chest.is_opened() and chest.can_interact(player.cell):
			return chest
	return null


func get_adjacent_chest() -> TreasureChest:
	if player == null or not is_instance_valid(player):
		return null
	for chest in treasure_chests:
		if is_instance_valid(chest) and chest.can_interact(player.cell):
			return chest
	return null


func try_interact_with_chest() -> Dictionary:
	if _replay_mode:
		return {"ok": false, "error": "replay_active", "items": []}
	if player == null or not is_instance_valid(player) or not player.is_alive():
		return {"ok": false, "error": "player_unavailable", "items": []}
	if (is_inside_tree() and get_tree().paused) or camera_director.intro_active:
		return {"ok": false, "error": "paused", "items": []}
	if is_instance_valid(inventory_ui) and inventory_ui.is_inventory_open():
		return {"ok": false, "error": "inventory_open", "items": []}

	var chest := get_adjacent_chest()
	if chest == null:
		return {"ok": false, "error": "no_chest_in_range", "items": []}

	if chest.holds_core:
		return _open_core_chest_cards(chest)

	var result: Dictionary = chest.open_chest(player.cell)
	if bool(result.get("ok", false)):
		if is_instance_valid(chest_loot_ui):
			chest_loot_ui.open_chest(chest)
		_update_chest_prompt()
	return result


## Changes made between ticks are recorded against the tick that runs next.
func _on_run_action_done(action: Dictionary) -> void:
	if _replay_mode or run_manager == null or not _pending_run_result.is_empty():
		return
	run_manager.record_action(current_tick, action)


func _apply_replay_actions(tick: int) -> void:
	while _next_replay_action < _replay_actions.size():
		var action: Dictionary = _replay_actions[_next_replay_action]
		if int(action["tick"]) != tick:
			break
		_next_replay_action += 1
		_applying_replay_action = true
		_apply_replay_action(action)
		_applying_replay_action = false


func _apply_replay_action(action: Dictionary) -> void:
	match action["type"]:
		"use":
			inventory_manager.use_item(action["item"], player)
		"queue_use":
			inventory_manager.queue_consumable_use(action["item"], player)
		"flush_uses":
			inventory_manager.flush_deferred_effects(player)
		"drop":
			inventory_manager.remove_item(action["item"], int(action["amount"]))
		"equip":
			equipment_manager.equip_item(action["item"], action["slot"])
		"unequip":
			equipment_manager.unequip_item(action["slot"])
		"hotbar_assign":
			hotbar_ui.assign_item(int(action["slot"]), action["item"])
		"hotbar_use":
			hotbar_ui.use_slot(int(action["slot"]), action["deferred"])
		"buy":
			apply_shop_action(action)
		"core":
			apply_core_action(action)
		_:
			apply_chest_action(action)


## Repeats a recorded chest action on the chest model, without opening the UI.
## Returns the chest's result, or {"ok": false, "error": ...}.
func apply_chest_action(action: Dictionary) -> Dictionary:
	var chest: TreasureChest = null
	for candidate in treasure_chests:
		if is_instance_valid(candidate) and candidate.room_index == int(action.get("chest", -1)):
			chest = candidate
			break
	if chest == null:
		return {"ok": false, "error": "no_chest"}
	if chest.holds_core:
		return _take_chest_core(chest, action)
	if player != null and is_instance_valid(player):
		chest.open_chest(player.cell)
	var index := int(action.get("index", -1))
	var res: Dictionary
	match str(action.get("type", "")):
		"offer":
			res = chest.choose_offer(index, {
				"inventory_manager": inventory_manager,
				"player": player,
				"reward_manager": room_reward_manager,
			})
		"take":
			res = chest.take_item(index, inventory_manager)
		"take_all":
			res = chest.take_all(inventory_manager)
		_:
			res = {"ok": false, "error": "unknown_action"}
	_update_chest_prompt()
	if bool(res.get("ok", false)):
		match str(action.get("type", "")):
			"take":
				items_collected += maxi(int(res.get("added", 0)), 0)
				_auto_assign_consumable(res["item_id"])
			"take_all":
				items_collected += _count_taken_items(res.get("taken", []))
				for entry in res.get("taken", []):
					_auto_assign_consumable(entry["item_id"])
			"offer":
				var offer_id := str(res.get("offer_id", ""))
				var offer: Dictionary = TreasureChoiceScript.get_offer(offer_id)
				if str(offer.get("kind", "")) == "item":
					items_collected += maxi(int(offer.get("amount", 0)), 0)
					_auto_assign_consumable(offer["item_id"])
	return res


func _update_chest_prompt() -> void:
	if hud == null or not hud.has_method("set_interaction_prompt"):
		return
	if _is_shop_adjacent():
		hud.set_interaction_prompt(L10nScript.t("hud.prompt_shop"))
		return
	var chest := get_adjacent_chest()
	if chest != null and chest.visible:
		if not chest.is_opened() or not chest.is_empty():
			hud.set_interaction_prompt(L10nScript.t("hud.prompt_chest"))
		else:
			hud.set_interaction_prompt(L10nScript.t("hud.prompt_chest_empty"))
	else:
		hud.set_interaction_prompt("")


## Legacy economy flag: controls drops, coin sweeps and hotbar auto-assignment.
func _shops_enabled() -> bool:
	return bool(run_manager.current_run.get("config", {}).get("shop_rooms", false))


func _merchants_enabled() -> bool:
	return bool(run_manager.current_run.get("config", {}).get("merchants", true))


func _equipment_enabled() -> bool:
	return bool(run_manager.current_run.get("config", {}).get("equipment", true))


## Without gear a treasure chest is one free core instead of an item.
func _core_chests_enabled() -> bool:
	return player.cores_enabled and not _equipment_enabled()


func _non_pausable_loot_modal_open() -> bool:
	return (is_instance_valid(chest_loot_ui) and chest_loot_ui.is_chest_open()) \
		or (is_instance_valid(shop_ui) and shop_ui.is_shop_open())


func _loot_modal_open() -> bool:
	return _non_pausable_loot_modal_open() \
		or (is_instance_valid(level_up_ui) and level_up_ui.is_open())


func _can_choose_core() -> bool:
	return player.cores_enabled and player.is_alive() and level_progress.pending > 0 \
		and not _player_defeat_handled and not _boss_victory_recorded \
		and _pending_run_result.is_empty() and run_manager.current_run.get("status", "") == "in_progress"


func _core_offers() -> Array[String]:
	return UpgradeCores.roll(get_current_seed(), level_progress.level - level_progress.pending + 1,
		player.player_class, player.get_core_levels())


func _maybe_open_level_up() -> void:
	if _replay_mode or not _can_choose_core() or not is_instance_valid(level_up_ui):
		return
	if level_up_ui.is_open() or _core_slowdown >= 0.0:
		return
	if sound_manager != null:
		sound_manager.play("level_up")
	if _frame_driven:
		_core_slowdown = 0.0
	else:
		_open_level_up_cards()


func _open_level_up_cards() -> void:
	if not _can_choose_core() or level_up_ui.is_open():
		return
	level_up_ui.open_choices(level_progress.level - level_progress.pending + 1,
		_core_offers(), player.get_core_levels(), "", level_progress.pending > 1)


func apply_core_action(action: Dictionary) -> Dictionary:
	if not _can_choose_core():
		return {"ok": false, "error": "no_pending_core"}
	var raw_index: Variant = action.get("index")
	if not RunManagerScript._is_whole_number(raw_index):
		return {"ok": false, "error": "invalid_index"}
	var offers := _core_offers()
	var index := int(raw_index)
	if index < 0 or index >= offers.size():
		return {"ok": false, "error": "invalid_index"}
	var result := _apply_core_card(offers[index])
	if not result["ok"]:
		return result
	level_progress.consume_pending()
	_on_run_action_done({"type": "core", "index": index})
	if not _replay_mode:
		_attack_blocked_until_release = true
		_attack_pressed_pending = false
		if level_progress.pending > 0:
			if sound_manager != null:
				sound_manager.play("level_up")
			level_up_ui.open_choices(level_progress.level - level_progress.pending + 1,
				_core_offers(), player.get_core_levels(), "", level_progress.pending > 1)
		else:
			level_up_ui.close_choices()
			_core_speedup_left = CORE_SPEEDUP_SECONDS
	return {"ok": true, "error": ""}


func _apply_core_card(id: String) -> Dictionary:
	if id == UpgradeCores.HEAL_CARD:
		player.heal(UpgradeCores.HEAL_CARD_HP)
		return {"ok": true, "error": ""}
	return player.gain_core(id)


func _on_core_card_selected(index: int) -> void:
	if not is_instance_valid(_open_core_chest):
		apply_core_action({"type": "core", "index": index})
		return
	var action := {"type": "offer", "chest": _open_core_chest.room_index, "index": index}
	if not apply_chest_action(action)["ok"]:
		return
	_on_run_action_done(action)
	_open_core_chest = null
	_attack_blocked_until_release = true
	_attack_pressed_pending = false
	level_up_ui.close_choices()
	_core_speedup_left = CORE_SPEEDUP_SECONDS


## Cards of a core chest. They depend only on the run seed, the floor, the room
## and the cores owned right now, so a replay rolls the same ones when it
## reaches the recorded choice.
func _chest_core_offers(chest: TreasureChest) -> Array[String]:
	return UpgradeCores.roll(get_current_seed(), chest.room_index, player.player_class,
		player.get_core_levels(), "treasure_chest_%d" % current_floor)


func _open_core_chest_cards(chest: TreasureChest) -> Dictionary:
	if not chest.get_chosen_offer_id().is_empty():
		return {"ok": false, "error": "already_chosen", "items": []}
	var result: Dictionary = chest.open_chest(player.cell)
	if result["ok"]:
		_open_core_chest = chest
		if sound_manager != null:
			sound_manager.play("level_up")
		level_up_ui.open_choices(0, _chest_core_offers(chest), player.get_core_levels(), "core.chest")
	return result


func _take_chest_core(chest: TreasureChest, action: Dictionary) -> Dictionary:
	if str(action.get("type", "")) != "offer":
		return {"ok": false, "error": "choose_one"}
	if not chest.get_chosen_offer_id().is_empty():
		return {"ok": false, "error": "already_chosen"}
	if not chest.can_interact(player.cell):
		return {"ok": false, "error": "out_of_range"}
	var offers := _chest_core_offers(chest)
	var index := int(action.get("index", -1))
	if index < 0 or index >= offers.size():
		return {"ok": false, "error": "invalid_index"}
	var result := _apply_core_card(offers[index])
	if result["ok"]:
		chest.open_chest(player.cell)
		chest.take_core(offers[index])
		_update_chest_prompt()
	return result


func _setup_shop_ui(layer: CanvasLayer) -> void:
	shop_ui = ShopUIScene.instantiate()
	layer.add_child(shop_ui)
	shop_ui.reward_manager = room_reward_manager
	shop_ui.player = player
	shop_ui.purchase = apply_shop_action
	shop_ui.action_done.connect(_on_run_action_done)
	shop_ui.closed_ui.connect(_update_chest_prompt)
	UISoundControllerScript.bind_root(shop_ui, sound_manager)


func _spawn_shop(floor_seed: int, grid: DungeonGrid) -> void:
	if is_instance_valid(shop_ui):
		shop_ui.close_shop()
	if is_instance_valid(shop_merchant):
		dungeon_renderer.remove_child(shop_merchant)
		shop_merchant.queue_free()
		shop_merchant = null
	var index := room_types.find(RoomTypesScript.Type.SHOP)
	if index < 0:
		return
	var cell := ShopMerchant.merchant_cell(room_controller.get_room_rect(index), grid)
	if cell.x < 0:
		return
	shop_merchant = ShopMerchant.new()
	shop_merchant.name = "ShopMerchant"
	dungeon_renderer.add_child(shop_merchant)
	shop_merchant.setup(index, cell, floor_seed, current_floor,
		PlayerCharacters.find(player.player_class)["excluded_offers"])
	grid.set_cell_solid(cell, true)
	shop_merchant.visible = room_controller.has_visited_room(index)


func _is_shop_adjacent() -> bool:
	return is_instance_valid(shop_merchant) and shop_merchant.visible \
		and is_instance_valid(player) and room_controller.room_at(player.cell) == shop_merchant.room_index \
		and shop_merchant.can_interact(player.cell)


func try_interact_with_shop() -> Dictionary:
	if _replay_mode or not _pending_run_result.is_empty() or _result_reveal_pending \
			or get_tree().paused or camera_director.intro_active or camera_director.defeat_remaining > 0.0:
		return {"ok": false, "error": "unavailable"}
	if not _is_shop_adjacent() or not player.is_alive():
		return {"ok": false, "error": "out_of_range"}
	shop_ui.open_shop(shop_merchant)
	return {"ok": true, "error": ""}


func apply_shop_action(action: Dictionary) -> Dictionary:
	if not _is_shop_adjacent() or shop_merchant.room_index != int(action.get("shop", -1)):
		return {"ok": false, "error": "out_of_range"}
	var result := shop_merchant.buy(int(action.get("index", -1)), player, inventory_manager, room_reward_manager)
	if result.get("ok", false):
		items_collected += int(result.get("items_collected", 0))
		var entry: Dictionary = shop_merchant.goods[int(action["index"])]
		if not entry.get("offer", false):
			_auto_assign_consumable(entry["id"])
		if sound_manager != null:
			sound_manager.play("coin")
	return result


func _on_chest_items_taken(taken_items: Array) -> void:
	if taken_items.is_empty():
		return
	items_collected += _count_taken_items(taken_items)
	for entry in taken_items:
		_auto_assign_consumable(entry["item_id"])
	if hud != null and hud.has_method("show_loot_status"):
		hud.show_loot_status(_format_loot_status(taken_items))


func _count_taken_items(taken_items: Array) -> int:
	var count := 0
	for entry in taken_items:
		if entry is Dictionary:
			count += maxi(int(entry.get("amount", 0)), 0)
	return count


## Boon offers do not go to the Inventory, so the HUD line is built here;
## item offers already got a "Looted:" line from items_taken.
func _on_chest_offer_taken(offer_id: String) -> void:
	var offer: Dictionary = TreasureChoiceScript.get_offer(offer_id)
	if offer.is_empty():
		return
	if sound_manager != null:
		sound_manager.play("heal" if str(offer.get("boon", "")) == "full_heal" else "coin")
	if str(offer.get("kind", "")) == "boon" and hud != null and hud.has_method("show_loot_status"):
		var info := TreasureChoiceScript.display_info(offer_id, player, true)
		hud.show_loot_status("%s · %s" % [info[0], info[1]])


func _format_loot_status(items: Array) -> String:
	var parts: Array[String] = []
	for entry in items:
		var item_id: String = str(entry.get("item_id", ""))
		var amount: int = int(entry.get("amount", 0))
		var display_name := item_id
		if item_database != null:
			var lookup: Dictionary = item_database.get_item_definition(item_id)
			if bool(lookup.get("ok", false)) and lookup.get("definition") != null:
				display_name = HudIcons.item_info(item_id, lookup["definition"])[0]
		parts.append("+%d %s" % [amount, display_name])
	if parts.is_empty():
		return "Đã mở rương"
	return "Nhận %s" % ", ".join(parts)
