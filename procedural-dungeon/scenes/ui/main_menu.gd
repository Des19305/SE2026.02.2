extends Control
class_name MainMenu

const SeedUtils := preload("res://scripts/generation/seed_utils.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const SoundManagerScript := preload("res://scripts/audio/sound_manager.gd")
const SettingsUIScene := preload("res://scenes/ui/settings_ui.tscn")
const SettingsUIScript := preload("res://scenes/ui/settings_ui.gd")
const MusicLibraryScript := preload("res://scripts/audio/music_library.gd")
const UISoundControllerScript := preload("res://scripts/ui/ui_sound_controller.gd")
const ScreenTransitionScript := preload("res://scripts/ui/screen_transition.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")
const UIPanelStackScript := preload("res://scripts/ui/ui_panel_stack.gd")

const REQUIRED_SUMMARY_KEYS := ["floor", "hp", "coins", "seed"]

var records_dir: String = "user://runs"
var auto_refresh_continue_state: bool = true
var continue_info_provider: Callable = Callable()
var settings_path: String = SettingsUIScript.DEFAULT_SETTINGS_PATH

@onready var background: Control = $Background
@onready var center_panel: PanelContainer = $CenterPanel
@onready var title_label: Label = $CenterPanel/MarginContainer/VBoxContainer/TitleLabel
@onready var subtitle_label: Label = $CenterPanel/MarginContainer/VBoxContainer/SubtitleLabel
@onready var start_button: Button = $CenterPanel/MarginContainer/VBoxContainer/PrimaryActions/StartButton
@onready var continue_button: Button = $CenterPanel/MarginContainer/VBoxContainer/PrimaryActions/ContinueButton
@onready var settings_button: Button = $CenterPanel/MarginContainer/VBoxContainer/PrimaryActions/SettingsButton
@onready var quit_button: Button = $CenterPanel/MarginContainer/VBoxContainer/PrimaryActions/QuitButton
@onready var continue_summary_panel: PanelContainer = $CenterPanel/MarginContainer/VBoxContainer/ContinueSummaryPanel
@onready var summary_title_label: Label = $CenterPanel/MarginContainer/VBoxContainer/ContinueSummaryPanel/SummaryVBox/SummaryTitle
@onready var summary_floor_label: Label = $CenterPanel/MarginContainer/VBoxContainer/ContinueSummaryPanel/SummaryVBox/SummaryFloorLabel
@onready var summary_hp_label: Label = $CenterPanel/MarginContainer/VBoxContainer/ContinueSummaryPanel/SummaryVBox/SummaryHpLabel
@onready var summary_coins_label: Label = $CenterPanel/MarginContainer/VBoxContainer/ContinueSummaryPanel/SummaryVBox/SummaryCoinsLabel
@onready var summary_seed_label: Label = $CenterPanel/MarginContainer/VBoxContainer/ContinueSummaryPanel/SummaryVBox/SummarySeedLabel
@onready var error_label: Label = $CenterPanel/MarginContainer/VBoxContainer/ErrorLabel

@onready var seed_entry_overlay: ColorRect = $SeedEntryOverlay
@onready var seed_title_label: Label = $SeedEntryOverlay/SeedPanel/MarginContainer/SeedVBox/SeedTitleLabel
@onready var seed_subtitle_label: Label = $SeedEntryOverlay/SeedPanel/MarginContainer/SeedVBox/SeedSubtitleLabel
@onready var seed_hint_label: Label = $SeedEntryOverlay/SeedPanel/MarginContainer/SeedVBox/SeedHintLabel
@onready var seed_input: LineEdit = $SeedEntryOverlay/SeedPanel/MarginContainer/SeedVBox/SeedInput
@onready var seed_error_label: Label = $SeedEntryOverlay/SeedPanel/MarginContainer/SeedVBox/SeedErrorLabel
@onready var seed_back_button: Button = $SeedEntryOverlay/SeedPanel/MarginContainer/SeedVBox/SeedButtons/BackButton
@onready var seed_start_button: Button = $SeedEntryOverlay/SeedPanel/MarginContainer/SeedVBox/SeedButtons/StartRunButton

@onready var confirm_new_game_overlay: ColorRect = $ConfirmNewGameOverlay
@onready var confirm_title_label: Label = $ConfirmNewGameOverlay/ConfirmPanel/ConfirmVBox/ConfirmTitle
@onready var confirm_message_label: Label = $ConfirmNewGameOverlay/ConfirmPanel/ConfirmVBox/ConfirmMessage
@onready var cancel_new_game_button: Button = $ConfirmNewGameOverlay/ConfirmPanel/ConfirmVBox/ConfirmButtons/CancelNewGameButton
@onready var confirm_new_game_button: Button = $ConfirmNewGameOverlay/ConfirmPanel/ConfirmVBox/ConfirmButtons/ConfirmNewGameButton

@onready var continue_loading_overlay: ColorRect = $ContinueLoadingOverlay
@onready var loading_title_label: Label = $ContinueLoadingOverlay/LoadingPanel/LoadingVBox/LoadingTitle
@onready var loading_status_label: Label = $ContinueLoadingOverlay/LoadingPanel/LoadingVBox/LoadingStatusLabel
@onready var loading_progress_bar: ProgressBar = $ContinueLoadingOverlay/LoadingPanel/LoadingVBox/LoadingProgressBar

var sound_manager: Node = null
var settings_ui: SettingsUIScript = null
var _panel_stack = UIPanelStackScript.new()
var _has_unfinished_run: bool = false
var _continue_summary: Dictionary = {}
var _is_continue_loading: bool = false
var _is_starting_new_game: bool = false
## Character of the next new run; read by the New Game flow.
var selected_character: String = PlayerCharacters.DEFAULT_ID
var character_title_label: Label = null
var character_description_label: Label = null
var character_buttons: Dictionary = {}

## Optional backend hook for starting a new run.
var new_game_handler: Callable = Callable()

## Optional backend hook for continuing an unfinished run (async lifecycle).
var continue_handler: Callable = Callable()


func _ready() -> void:
	error_label.text = ""
	seed_error_label.text = ""
	seed_entry_overlay.visible = false
	confirm_new_game_overlay.visible = false
	continue_loading_overlay.visible = false
	_panel_stack.set_root_panel(center_panel)

	_build_character_picker()
	seed_input.text_changed.connect(_on_seed_text_changed)
	seed_input.text_submitted.connect(_on_seed_text_submitted)

	sound_manager = SoundManagerScript.new()
	add_child(sound_manager)

	settings_ui = SettingsUIScene.instantiate() as SettingsUIScript
	add_child(settings_ui)
	var is_headless := DisplayServer.get_name() == "headless"
	settings_ui.settings_path = "" if (is_headless and settings_path == SettingsUIScript.DEFAULT_SETTINGS_PATH) else settings_path
	settings_ui.setup(null, not is_headless, sound_manager)
	settings_ui.panel_toggled.connect(_on_settings_panel_toggled)
	settings_ui.reduced_motion_changed.connect(_on_reduced_motion_changed)
	if is_instance_valid(background):
		background.set_reduced_motion(settings_ui.is_reduced_motion_enabled())
	if not is_headless:
		MusicLibraryScript.prepare_all()
		sound_manager.set_ui_sound_enabled(settings_ui.is_ui_sound_enabled())
	if not settings_ui.ui_sound_changed.is_connected(sound_manager.set_ui_sound_enabled):
		settings_ui.ui_sound_changed.connect(sound_manager.set_ui_sound_enabled)

	UISoundControllerScript.bind_root(self, sound_manager)

	L10nScript.connect_locale_changed(_on_locale_changed)
	_refresh_localized_texts()

	if auto_refresh_continue_state:
		refresh_continue_state()
	else:
		_refresh_continue_ui()


func _exit_tree() -> void:
	L10nScript.disconnect_locale_changed(_on_locale_changed)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_ESCAPE:
		if is_instance_valid(settings_ui) and settings_ui.is_panel_open():
			get_viewport().set_input_as_handled()
			close_settings()
		elif confirm_new_game_overlay.visible:
			get_viewport().set_input_as_handled()
			_on_cancel_new_game_pressed()
		elif seed_entry_overlay.visible:
			get_viewport().set_input_as_handled()
			close_seed_entry()


## Character row on top of the New Game panel, one toggle per PlayerCharacters entry.
func _build_character_picker() -> void:
	var box := seed_subtitle_label.get_parent() as VBoxContainer
	character_title_label = Label.new()
	character_title_label.theme_type_variation = &"PixelSectionLabel"
	character_title_label.add_theme_font_size_override("font_size", 20)
	character_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.name = "CharacterRow"
	row.add_theme_constant_override("separation", 10)
	var group := ButtonGroup.new()
	for id in PlayerCharacters.IDS:
		var portrait := AtlasTexture.new()
		portrait.atlas = PlayerCharacters.Atlas.get_texture()
		portrait.region = PlayerCharacters.portrait_region(id)
		var button := Button.new()
		button.name = id.capitalize() + "Button"
		button.toggle_mode = true
		button.button_group = group
		button.icon = portrait
		button.expand_icon = true
		button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		button.custom_minimum_size = Vector2(0, 68)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 20)
		button.pressed.connect(select_character.bind(id))
		row.add_child(button)
		character_buttons[id] = button
	character_description_label = Label.new()
	character_description_label.theme_type_variation = &"PixelSubtleLabel"
	character_description_label.add_theme_font_size_override("font_size", 16)
	character_description_label.custom_minimum_size = Vector2(0, 40)
	character_description_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	character_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var at := seed_subtitle_label.get_index()
	for node in [character_title_label, row, character_description_label]:
		box.add_child(node)
		box.move_child(node, at)
		at += 1
	select_character(selected_character)


func select_character(id: String) -> void:
	selected_character = id if PlayerCharacters.has(id) else PlayerCharacters.DEFAULT_ID
	for button_id in character_buttons:
		var button: Button = character_buttons[button_id]
		button.set_pressed_no_signal(button_id == selected_character)
		button.modulate = Color.WHITE if button_id == selected_character else Color(0.6, 0.6, 0.6)
	character_description_label.text = L10nScript.t(PlayerCharacters.find(selected_character)["description_key"])


func _on_locale_changed(_new_locale: String) -> void:
	_refresh_localized_texts()
	_refresh_continue_ui()


func _on_reduced_motion_changed(enabled: bool) -> void:
	if is_instance_valid(background):
		background.set_reduced_motion(enabled)


func _refresh_localized_texts() -> void:
	title_label.text = L10nScript.t("main_menu.title")
	subtitle_label.text = L10nScript.t("main_menu.subtitle")
	start_button.text = L10nScript.t("main_menu.new_game")
	continue_button.text = L10nScript.t("main_menu.continue")
	settings_button.text = L10nScript.t("main_menu.settings")
	quit_button.text = L10nScript.t("main_menu.quit")
	summary_title_label.text = L10nScript.t("main_menu.unfinished_title")

	seed_title_label.text = L10nScript.t("seed_entry.title")
	character_title_label.text = L10nScript.t("character.title")
	for id in character_buttons:
		character_buttons[id].text = L10nScript.t(PlayerCharacters.find(id)["name_key"])
	select_character(selected_character)
	seed_subtitle_label.text = L10nScript.t("seed_entry.subtitle")
	seed_hint_label.text = L10nScript.t("seed_entry.hint", [SeedUtils.MAX_SEED])
	seed_input.placeholder_text = L10nScript.t("seed_entry.placeholder", [SeedUtils.MAX_SEED])
	seed_back_button.text = L10nScript.t("seed_entry.back")
	seed_start_button.text = L10nScript.t("seed_entry.start")

	confirm_title_label.text = L10nScript.t("main_menu.confirm_title")
	confirm_message_label.text = L10nScript.t("main_menu.confirm_message")
	cancel_new_game_button.text = L10nScript.t("main_menu.confirm_cancel")
	confirm_new_game_button.text = L10nScript.t("main_menu.confirm_accept")

	loading_title_label.text = L10nScript.t("main_menu.loading_title")
	if not _is_continue_loading:
		loading_status_label.text = L10nScript.t("main_menu.loading_status")


## Queries backend Continue availability and summary via continue_info_provider
## (if assigned) or RunManager.get_continue_info() reading records_dir.
func refresh_continue_state() -> void:
	var info: Variant = {}
	if continue_info_provider.is_valid():
		info = continue_info_provider.call()
	else:
		var rm := RunManagerScript.new()
		rm.records_dir = records_dir
		info = rm.get_continue_info()
		rm.free()
	if info is Dictionary and bool(info.get("available", false)) and info.get("summary") is Dictionary:
		set_unfinished_run_state(true, info["summary"])
	else:
		clear_unfinished_run_state()


func is_seed_entry_open() -> bool:
	return seed_entry_overlay.visible


func open_seed_entry() -> void:
	if _is_continue_loading or _is_starting_new_game:
		return
	if is_instance_valid(settings_ui) and settings_ui.is_panel_open():
		return
	seed_error_label.text = ""
	error_label.text = ""
	_panel_stack.push_panel(seed_entry_overlay)
	seed_input.grab_focus()


func close_seed_entry() -> void:
	if _panel_stack.is_panel_active(seed_entry_overlay):
		_panel_stack.pop_panel()
	else:
		seed_entry_overlay.visible = false
		center_panel.visible = true
	seed_error_label.text = ""
	start_button.grab_focus()


func open_settings() -> void:
	if _is_continue_loading or _is_starting_new_game:
		return
	if is_instance_valid(settings_ui):
		settings_ui.open_panel_from(SettingsUIScript.Origin.MAIN_MENU)


func close_settings() -> void:
	if is_instance_valid(settings_ui) and settings_ui.is_panel_open():
		settings_ui.close_panel()


func _on_settings_panel_toggled(is_open: bool) -> void:
	center_panel.visible = not is_open
	if not is_open and is_instance_valid(settings_button):
		settings_button.grab_focus()


func has_valid_unfinished_run() -> bool:
	return _has_unfinished_run and _is_valid_summary(_continue_summary)


func is_continue_loading() -> bool:
	return _is_continue_loading


func set_unfinished_run_state(has_unfinished: bool, summary: Dictionary = {}) -> void:
	if has_unfinished and _is_valid_summary(summary):
		_has_unfinished_run = true
		_continue_summary = summary.duplicate(true)
	else:
		_has_unfinished_run = false
		_continue_summary = {}
	_refresh_continue_ui()


func clear_unfinished_run_state() -> void:
	_has_unfinished_run = false
	_continue_summary = {}
	_refresh_continue_ui()


## Validates the current Seed Input state and queues the seed on Main.
## Empty or whitespace-only input uses Main.RANDOM_SEED.
func validate_and_queue_seed() -> bool:
	var resolved := _resolve_start_seed()
	if not bool(resolved["ok"]):
		seed_error_label.text = str(resolved["error"])
		error_label.text = str(resolved["error"])
		return false
	seed_error_label.text = ""
	error_label.text = ""
	Main.queue_start_seed(int(resolved["seed"]), selected_character)
	return true


func set_continue_loading(loading: bool, status_text: String = "", progress: float = -1.0) -> void:
	_is_continue_loading = loading
	if loading:
		confirm_new_game_overlay.visible = false
		seed_entry_overlay.visible = false
		_panel_stack.set_root_panel(center_panel)
		_panel_stack.push_panel(continue_loading_overlay)
		_release_menu_focus()
	else:
		if _panel_stack.is_panel_active(continue_loading_overlay):
			_panel_stack.pop_panel()
		else:
			continue_loading_overlay.visible = false
			center_panel.visible = true
	_set_menu_interactable(not loading)

	if not status_text.is_empty():
		loading_status_label.text = status_text
	elif loading:
		loading_status_label.text = L10nScript.t("main_menu.loading_status")

	if progress >= 0.0:
		loading_progress_bar.indeterminate = false
		loading_progress_bar.show_percentage = true
		loading_progress_bar.value = clampf(progress, 0.0, 100.0)
	else:
		loading_progress_bar.indeterminate = true
		loading_progress_bar.show_percentage = false
		loading_progress_bar.value = 0.0


func finish_continue_loading(success: bool, error_message: String = "") -> void:
	set_continue_loading(false)
	if success:
		error_label.text = ""
		clear_unfinished_run_state()
	else:
		error_label.text = error_message if not error_message.is_empty() else L10nScript.t("main_menu.err_continue_failed")
		_refresh_continue_ui()


func _on_start_pressed() -> void:
	if _is_continue_loading or _is_starting_new_game or confirm_new_game_overlay.visible:
		return
	open_seed_entry()


func _on_settings_pressed() -> void:
	open_settings()


func _on_seed_back_pressed() -> void:
	if _is_starting_new_game:
		return
	close_seed_entry()


func _on_seed_start_pressed() -> void:
	if _is_continue_loading or _is_starting_new_game or confirm_new_game_overlay.visible:
		return
	var resolved := _resolve_start_seed()
	if not bool(resolved["ok"]):
		seed_error_label.text = str(resolved["error"])
		return
	seed_error_label.text = ""
	error_label.text = ""

	if _has_unfinished_run:
		_panel_stack.push_panel(confirm_new_game_overlay)
		cancel_new_game_button.grab_focus()
		return

	_start_new_game_confirmed(int(resolved["seed"]))


func _on_cancel_new_game_pressed() -> void:
	if _panel_stack.is_panel_active(confirm_new_game_overlay):
		_panel_stack.pop_panel()
	else:
		confirm_new_game_overlay.visible = false
	if seed_entry_overlay.visible:
		seed_start_button.grab_focus()
	else:
		start_button.grab_focus()


func _on_confirm_new_game_pressed() -> void:
	if _is_continue_loading or _is_starting_new_game:
		return
	if _panel_stack.is_panel_active(confirm_new_game_overlay):
		_panel_stack.pop_panel()
	else:
		confirm_new_game_overlay.visible = false
	var resolved := _resolve_start_seed()
	if not bool(resolved["ok"]):
		seed_error_label.text = str(resolved["error"])
		error_label.text = str(resolved["error"])
		return
	seed_error_label.text = ""
	error_label.text = ""
	_start_new_game_confirmed(int(resolved["seed"]))


func _start_new_game_confirmed(seed_value: int) -> void:
	if _is_starting_new_game:
		return
	_is_starting_new_game = true
	seed_start_button.disabled = true

	if new_game_handler.is_valid():
		var result: Variant = new_game_handler.call(seed_value)
		_is_starting_new_game = false
		seed_start_button.disabled = false
		if result is bool:
			if result:
				seed_entry_overlay.visible = false
				clear_unfinished_run_state()
			else:
				var msg := L10nScript.t("main_menu.err_new_game_failed")
				seed_error_label.text = msg
				error_label.text = msg
			return
		if result is Dictionary:
			if bool(result.get("ok", false)):
				seed_entry_overlay.visible = false
				clear_unfinished_run_state()
			else:
				var err := str(result.get("error", ""))
				var msg := err if not err.is_empty() else L10nScript.t("main_menu.err_new_game_failed")
				seed_error_label.text = msg
				error_label.text = msg
			return
		var invalid_msg := L10nScript.t("main_menu.err_new_game_invalid")
		seed_error_label.text = invalid_msg
		error_label.text = invalid_msg
		return

	Main.queue_start_seed(seed_value, selected_character)
	var change_error: Error = ScreenTransitionScript.change_scene_with_fade(
		get_tree(),
		"res://main.tscn"
	)
	if change_error != OK:
		Main.take_queued_start_seed()
		_is_starting_new_game = false
		seed_start_button.disabled = false
		var open_msg := L10nScript.t("main_menu.err_open_scene")
		seed_error_label.text = open_msg
		error_label.text = open_msg
	else:
		seed_entry_overlay.visible = false
		clear_unfinished_run_state()


func _on_continue_pressed() -> void:
	if _is_continue_loading or _is_starting_new_game or confirm_new_game_overlay.visible:
		return
	if not has_valid_unfinished_run():
		error_label.text = L10nScript.t("main_menu.err_continue_unavailable")
		_refresh_continue_ui()
		return

	error_label.text = ""
	if not continue_handler.is_valid():
		set_continue_loading(true, L10nScript.t("main_menu.loading_status"), -1.0)
		Main.queue_continue(records_dir)
		var change_error: Error = ScreenTransitionScript.change_scene_with_fade(
			get_tree(),
			"res://main.tscn"
		)
		if change_error != OK:
			Main.take_queued_continue()
			finish_continue_loading(false, L10nScript.t("main_menu.err_open_scene_continue"))
		return

	set_continue_loading(true, L10nScript.t("main_menu.loading_status"), -1.0)
	var result: Variant = continue_handler.call()
	if not (result is Dictionary) or not result.has("ok") or typeof(result["ok"]) != TYPE_BOOL:
		finish_continue_loading(false, L10nScript.t("main_menu.err_continue_invalid"))
		return
	if not bool(result["ok"]):
		finish_continue_loading(false, str(result.get("error", "")))
		return
	if not result.has("completed") or typeof(result["completed"]) != TYPE_BOOL:
		finish_continue_loading(false, L10nScript.t("main_menu.err_continue_invalid"))
		return
	if bool(result["completed"]):
		finish_continue_loading(true)


func _on_quit_pressed() -> void:
	if _is_continue_loading or _is_starting_new_game:
		return
	get_tree().quit()


func _on_seed_text_changed(_text: String) -> void:
	if not seed_error_label.text.is_empty():
		seed_error_label.text = ""
	if not error_label.text.is_empty():
		error_label.text = ""


func _on_seed_text_submitted(_text: String) -> void:
	_on_seed_start_pressed()


func _resolve_start_seed() -> Dictionary:
	var text := seed_input.text
	if text.strip_edges().is_empty():
		return {"ok": true, "seed": Main.RANDOM_SEED, "error": ""}

	var parsed: Dictionary = SeedUtils.parse_seed(text)
	if not bool(parsed["ok"]):
		return {"ok": false, "seed": 0, "error": _localize_seed_error(str(parsed["error"]))}

	return {"ok": true, "seed": int(parsed["seed"]), "error": ""}


static func _localize_seed_error(raw_error: String) -> String:
	if raw_error == SeedUtils.ERR_EMPTY:
		return L10nScript.t("seed_entry.err_empty")
	if raw_error == SeedUtils.ERR_NOT_DIGITS:
		return L10nScript.t("seed_entry.err_not_digits")
	if raw_error == SeedUtils.ERR_TOO_LARGE:
		return L10nScript.t("seed_entry.err_too_large", [SeedUtils.MAX_SEED])
	return raw_error


func _refresh_continue_ui() -> void:
	var can_continue := has_valid_unfinished_run()
	continue_button.disabled = not can_continue or _is_continue_loading
	continue_summary_panel.visible = can_continue

	if can_continue:
		summary_floor_label.text = L10nScript.t("main_menu.summary_floor", [str(int(_continue_summary["floor"]))])
		summary_hp_label.text = L10nScript.t("main_menu.summary_hp", [str(int(_continue_summary["hp"]))])
		summary_coins_label.text = L10nScript.t("main_menu.summary_coins", [str(int(_continue_summary["coins"]))])
		summary_seed_label.text = L10nScript.t("main_menu.summary_seed", [str(int(_continue_summary["seed"]))])
	else:
		summary_floor_label.text = L10nScript.t("main_menu.summary_floor", ["-"])
		summary_hp_label.text = L10nScript.t("main_menu.summary_hp", ["-"])
		summary_coins_label.text = L10nScript.t("main_menu.summary_coins", ["-"])
		summary_seed_label.text = L10nScript.t("main_menu.summary_seed", ["-"])


func _set_menu_interactable(interactable: bool) -> void:
	start_button.disabled = not interactable
	continue_button.disabled = (not interactable) or (not has_valid_unfinished_run())
	settings_button.disabled = not interactable
	quit_button.disabled = not interactable
	seed_input.editable = interactable
	seed_back_button.disabled = not interactable
	seed_start_button.disabled = not interactable
	cancel_new_game_button.disabled = not interactable
	confirm_new_game_button.disabled = not interactable


func _release_menu_focus() -> void:
	var viewport := get_viewport()
	if viewport != null:
		viewport.gui_release_focus()


func _is_valid_summary(summary: Dictionary) -> bool:
	if summary.is_empty():
		return false
	for key in REQUIRED_SUMMARY_KEYS:
		if not summary.has(key) or not _is_whole_number(summary[key]):
			return false
	if int(summary["floor"]) < 1:
		return false
	if int(summary["hp"]) < 0:
		return false
	if int(summary["coins"]) < 0:
		return false
	if not SeedUtils.is_valid_seed(int(summary["seed"])):
		return false
	return true


static func _is_whole_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	return typeof(value) == TYPE_FLOAT and is_finite(float(value)) and absf(float(value)) <= 9_007_199_254_740_991.0 and float(value) == floorf(float(value))
