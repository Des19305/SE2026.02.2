extends Control
class_name MainMenu

const SeedUtils := preload("res://scripts/generation/seed_utils.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const SoundManagerScript := preload("res://scripts/audio/sound_manager.gd")
const SettingsUIScript := preload("res://scenes/ui/settings_ui.gd")
const UISoundControllerScript := preload("res://scripts/ui/ui_sound_controller.gd")
const ScreenTransitionScript := preload("res://scripts/ui/screen_transition.gd")

const ERR_INVALID_SEED_EMPTY := "Vui lòng nhập seed hoặc tắt nhập seed thủ công."
const ERR_NEW_GAME_FAILED := "Không thể bắt đầu lượt chơi mới."
const ERR_NEW_GAME_HANDLER_INVALID_RESULT := "Backend New Game trả về kết quả không hợp lệ."
const ERR_CONTINUE_UNAVAILABLE := "Chưa có lượt chơi đang dở hợp lệ để tiếp tục."
const ERR_CONTINUE_NOT_CONNECTED := "Chức năng Tiếp tục chưa được kết nối với backend Run Management."
const ERR_CONTINUE_FAILED := "Không thể khôi phục lượt chơi."
const ERR_CONTINUE_HANDLER_INVALID_RESULT := "Backend Continue trả về kết quả không hợp lệ."

const REQUIRED_SUMMARY_KEYS := ["floor", "hp", "coins", "seed"]

var records_dir: String = "user://runs"
var auto_refresh_continue_state: bool = true
var continue_info_provider: Callable = Callable()

@onready var start_button: Button = $Background/CenterPanel/MarginContainer/VBoxContainer/PrimaryActions/StartButton
@onready var continue_button: Button = $Background/CenterPanel/MarginContainer/VBoxContainer/PrimaryActions/ContinueButton
@onready var continue_summary_panel: PanelContainer = $Background/CenterPanel/MarginContainer/VBoxContainer/ContinueSummaryPanel
@onready var summary_floor_label: Label = $Background/CenterPanel/MarginContainer/VBoxContainer/ContinueSummaryPanel/SummaryVBox/SummaryFloorLabel
@onready var summary_hp_label: Label = $Background/CenterPanel/MarginContainer/VBoxContainer/ContinueSummaryPanel/SummaryVBox/SummaryHpLabel
@onready var summary_coins_label: Label = $Background/CenterPanel/MarginContainer/VBoxContainer/ContinueSummaryPanel/SummaryVBox/SummaryCoinsLabel
@onready var summary_seed_label: Label = $Background/CenterPanel/MarginContainer/VBoxContainer/ContinueSummaryPanel/SummaryVBox/SummarySeedLabel
@onready var manual_seed_toggle: CheckBox = $Background/CenterPanel/MarginContainer/VBoxContainer/SeedSection/ManualSeedToggle
@onready var seed_hint_label: Label = $Background/CenterPanel/MarginContainer/VBoxContainer/SeedSection/SeedHintLabel
@onready var seed_input: LineEdit = $Background/CenterPanel/MarginContainer/VBoxContainer/SeedSection/SeedInput
@onready var error_label: Label = $Background/CenterPanel/MarginContainer/VBoxContainer/SeedSection/ErrorLabel
@onready var quit_button: Button = $Background/CenterPanel/MarginContainer/VBoxContainer/Actions/QuitButton
@onready var confirm_new_game_overlay: ColorRect = $ConfirmNewGameOverlay
@onready var cancel_new_game_button: Button = $ConfirmNewGameOverlay/ConfirmPanel/ConfirmVBox/ConfirmButtons/CancelNewGameButton
@onready var confirm_new_game_button: Button = $ConfirmNewGameOverlay/ConfirmPanel/ConfirmVBox/ConfirmButtons/ConfirmNewGameButton
@onready var continue_loading_overlay: ColorRect = $ContinueLoadingOverlay
@onready var loading_status_label: Label = $ContinueLoadingOverlay/LoadingPanel/LoadingVBox/LoadingStatusLabel
@onready var loading_progress_bar: ProgressBar = $ContinueLoadingOverlay/LoadingPanel/LoadingVBox/LoadingProgressBar

var sound_manager: Node = null
var _has_unfinished_run: bool = false
var _continue_summary: Dictionary = {}
var _is_continue_loading: bool = false

## Optional backend hook for starting a new run.
##
## Contract (coordinate with Hùng):
##   Signature: func(seed_value: int) -> Dictionary | bool
##   - seed_value: Main.RANDOM_SEED (-1) when manual seed is disabled, or a
##     validated integer in 0..SeedUtils.MAX_SEED when enabled.
##   - Passed exactly once per confirmed New Game. Main's queued seed is not
##     touched when this handler is assigned.
##   - Responsibility: start the new run (handling any abandon/replace logic on
##     the backend) and own the gameplay scene transition on success.
##   - Return value:
##       {"ok": true} or true                    -> success; UI clears stale
##                                                  unfinished-run state.
##       {"ok": false, "error": String} or false -> failure; UI stays on menu,
##                                                  preserves unfinished-run
##                                                  state, and displays error.
##       Any other value (including null)        -> treated as failure.
##   - When unassigned: UI falls back to queuing seed_value on Main and calling
##     ScreenTransitionScript.change_scene_with_fade(..., "res://main.tscn").
var new_game_handler: Callable = Callable()

## Optional backend hook for continuing an unfinished run (async lifecycle).
##
## Contract (coordinate with Hùng):
##   Signature: func() -> Dictionary
##   - Called at most once while not loading; duplicate requests are blocked.
##   - Return value:
##       {"ok": true, "completed": false} -> async restore started; UI stays
##         locked on the loading overlay (indeterminate progress until backend
##         calls set_continue_loading(true, status_text, progress)). Backend
##         MUST later call finish_continue_loading(true) or
##         finish_continue_loading(false, error_message).
##       {"ok": true, "completed": true}  -> restore finished synchronously;
##         UI calls finish_continue_loading(true) and clears stale menu state.
##       {"ok": false, "error": String}   -> failed to start; UI exits loading,
##         restores menu interaction, and displays error.
##       Any other value (including null, non-bool ok, or missing/non-bool
##       completed when ok is true) -> treated as failure so the UI never
##       remains stuck in the loading state.
##   - Scene transition ownership:
##       When continue_handler is assigned, it owns the gameplay scene transition.
##       When continue_handler is unassigned, MainMenu owns the single scene
##       transition by calling Main.queue_continue(records_dir) and
##       ScreenTransitionScript.change_scene_with_fade(..., "res://main.tscn").
##   - Progress updates: call set_continue_loading(true, text, progress) with
##     progress in 0.0..100.0 (pass < 0.0 for indeterminate).
var continue_handler: Callable = Callable()


func _ready() -> void:
	error_label.text = ""
	manual_seed_toggle.button_pressed = false
	_apply_manual_seed_ui_state(false)
	confirm_new_game_overlay.visible = false
	continue_loading_overlay.visible = false
	if auto_refresh_continue_state:
		refresh_continue_state()
	else:
		_refresh_continue_ui()

	seed_input.text_changed.connect(_on_seed_text_changed)
	seed_input.text_submitted.connect(_on_seed_text_submitted)

	sound_manager = SoundManagerScript.new()
	add_child(sound_manager)
	if DisplayServer.get_name() != "headless":
		sound_manager.set_ui_sound_enabled(SettingsUIScript.read_persisted_ui_sound_enabled())
	UISoundControllerScript.bind_root(self, sound_manager)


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


func is_manual_seed_enabled() -> bool:
	return manual_seed_toggle.button_pressed


func has_valid_unfinished_run() -> bool:
	return _has_unfinished_run and _is_valid_summary(_continue_summary)


func is_continue_loading() -> bool:
	return _is_continue_loading


## Updates unfinished-run state from the backend (or isolated UI test fixtures).
## If summary is missing required fields (floor, hp, coins, seed), Continue is
## kept disabled so invalid or stale data is never shown.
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


## Validates the current Seed Options state and queues the seed on Main.
## When manual seed input is disabled, always uses Main.RANDOM_SEED.
func validate_and_queue_seed() -> bool:
	var resolved := _resolve_start_seed()
	if not bool(resolved["ok"]):
		error_label.text = str(resolved["error"])
		return false
	error_label.text = ""
	Main.queue_start_seed(int(resolved["seed"]))
	return true


## Controls the Continue loading/progress overlay.
## Pass progress < 0.0 for an indeterminate state (no fabricated percentage).
func set_continue_loading(loading: bool, status_text: String = "", progress: float = -1.0) -> void:
	_is_continue_loading = loading
	continue_loading_overlay.visible = loading
	if loading:
		confirm_new_game_overlay.visible = false
		_release_menu_focus()
	_set_menu_interactable(not loading)

	if not status_text.is_empty():
		loading_status_label.text = status_text
	elif loading:
		loading_status_label.text = "Đang khôi phục từ đầu tầng gần nhất..."

	if progress >= 0.0:
		loading_progress_bar.indeterminate = false
		loading_progress_bar.show_percentage = true
		loading_progress_bar.value = clampf(progress, 0.0, 100.0)
	else:
		loading_progress_bar.indeterminate = true
		loading_progress_bar.show_percentage = false
		loading_progress_bar.value = 0.0


## Completes a Continue loading attempt.
## On success: clears stale unfinished-run state and error text before handing
## control to the gameplay transition.
## On failure: hides loading, returns to a safe interactable menu state, and
## displays the provided error message.
func finish_continue_loading(success: bool, error_message: String = "") -> void:
	set_continue_loading(false)
	if success:
		error_label.text = ""
		clear_unfinished_run_state()
	else:
		error_label.text = error_message if not error_message.is_empty() else ERR_CONTINUE_FAILED
		_refresh_continue_ui()


func _on_start_pressed() -> void:
	if _is_continue_loading or confirm_new_game_overlay.visible:
		return
	var resolved := _resolve_start_seed()
	if not bool(resolved["ok"]):
		error_label.text = str(resolved["error"])
		return
	error_label.text = ""

	if _has_unfinished_run:
		confirm_new_game_overlay.visible = true
		cancel_new_game_button.grab_focus()
		return

	_start_new_game_confirmed(int(resolved["seed"]))


func _on_cancel_new_game_pressed() -> void:
	confirm_new_game_overlay.visible = false
	start_button.grab_focus()


func _on_confirm_new_game_pressed() -> void:
	if _is_continue_loading:
		return
	confirm_new_game_overlay.visible = false
	var resolved := _resolve_start_seed()
	if not bool(resolved["ok"]):
		error_label.text = str(resolved["error"])
		return
	error_label.text = ""
	_start_new_game_confirmed(int(resolved["seed"]))


func _start_new_game_confirmed(seed_value: int) -> void:
	if new_game_handler.is_valid():
		var result: Variant = new_game_handler.call(seed_value)
		if result is bool:
			if result:
				clear_unfinished_run_state()
			else:
				error_label.text = ERR_NEW_GAME_FAILED
			return
		if result is Dictionary:
			if bool(result.get("ok", false)):
				clear_unfinished_run_state()
			else:
				var err := str(result.get("error", ""))
				error_label.text = err if not err.is_empty() else ERR_NEW_GAME_FAILED
			return
		error_label.text = ERR_NEW_GAME_HANDLER_INVALID_RESULT
		return

	Main.queue_start_seed(seed_value)
	var change_error: Error = ScreenTransitionScript.change_scene_with_fade(
		get_tree(),
		"res://main.tscn"
	)
	if change_error != OK:
		Main.take_queued_start_seed()
		error_label.text = "Không thể mở màn chơi."
	else:
		clear_unfinished_run_state()


func _on_continue_pressed() -> void:
	if _is_continue_loading or confirm_new_game_overlay.visible:
		return
	if not has_valid_unfinished_run():
		error_label.text = ERR_CONTINUE_UNAVAILABLE
		_refresh_continue_ui()
		return

	error_label.text = ""
	if not continue_handler.is_valid():
		set_continue_loading(true, "Đang khôi phục từ đầu tầng gần nhất...", -1.0)
		Main.queue_continue(records_dir)
		var change_error: Error = ScreenTransitionScript.change_scene_with_fade(
			get_tree(),
			"res://main.tscn"
		)
		if change_error != OK:
			Main.take_queued_continue()
			finish_continue_loading(false, "Không thể mở màn chơi để tiếp tục.")
		return

	set_continue_loading(true, "Đang khôi phục từ đầu tầng gần nhất...", -1.0)
	var result: Variant = continue_handler.call()
	if not (result is Dictionary) or not result.has("ok") or typeof(result["ok"]) != TYPE_BOOL:
		finish_continue_loading(false, ERR_CONTINUE_HANDLER_INVALID_RESULT)
		return
	if not bool(result["ok"]):
		finish_continue_loading(false, str(result.get("error", "")))
		return
	if not result.has("completed") or typeof(result["completed"]) != TYPE_BOOL:
		finish_continue_loading(false, ERR_CONTINUE_HANDLER_INVALID_RESULT)
		return
	if bool(result["completed"]):
		finish_continue_loading(true)


func _on_manual_seed_toggled(button_pressed: bool) -> void:
	error_label.text = ""
	_apply_manual_seed_ui_state(button_pressed)


func _on_quit_pressed() -> void:
	if _is_continue_loading:
		return
	get_tree().quit()


func _on_seed_text_changed(_text: String) -> void:
	if not error_label.text.is_empty():
		error_label.text = ""


func _on_seed_text_submitted(_text: String) -> void:
	_on_start_pressed()


func _apply_manual_seed_ui_state(enabled: bool) -> void:
	seed_input.visible = enabled
	seed_input.editable = enabled
	if enabled:
		seed_hint_label.text = "Số nguyên từ 0 đến %d" % SeedUtils.MAX_SEED
	else:
		seed_hint_label.text = "Mặc định dùng seed ngẫu nhiên"


func _resolve_start_seed() -> Dictionary:
	if not is_manual_seed_enabled():
		return {"ok": true, "seed": Main.RANDOM_SEED, "error": ""}

	var text := seed_input.text
	if text.strip_edges().is_empty():
		return {"ok": false, "seed": 0, "error": ERR_INVALID_SEED_EMPTY}

	var parsed: Dictionary = SeedUtils.parse_seed(text)
	if not bool(parsed["ok"]):
		return {"ok": false, "seed": 0, "error": str(parsed["error"])}

	return {"ok": true, "seed": int(parsed["seed"]), "error": ""}


func _refresh_continue_ui() -> void:
	var can_continue := has_valid_unfinished_run()
	continue_button.disabled = not can_continue or _is_continue_loading
	continue_summary_panel.visible = can_continue

	if can_continue:
		summary_floor_label.text = "Tầng: %d" % int(_continue_summary["floor"])
		summary_hp_label.text = "HP: %d" % int(_continue_summary["hp"])
		summary_coins_label.text = "Xu: %d" % int(_continue_summary["coins"])
		summary_seed_label.text = "Seed: %d" % int(_continue_summary["seed"])
	else:
		summary_floor_label.text = "Tầng: -"
		summary_hp_label.text = "HP: -"
		summary_coins_label.text = "Xu: -"
		summary_seed_label.text = "Seed: -"


func _set_menu_interactable(interactable: bool) -> void:
	start_button.disabled = not interactable
	continue_button.disabled = (not interactable) or (not has_valid_unfinished_run())
	manual_seed_toggle.disabled = not interactable
	seed_input.editable = interactable and is_manual_seed_enabled()
	quit_button.disabled = not interactable
	cancel_new_game_button.disabled = not interactable
	confirm_new_game_button.disabled = not interactable


func _release_menu_focus() -> void:
	var viewport := get_viewport()
	if viewport != null:
		viewport.gui_release_focus()


## Validates UI-level summary shape and types.
## Backend (Hùng) remains responsible for verifying run integrity, checkpoint
## validity, and gameplay version compatibility.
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


## JSON loads numbers as float, so whole floats (e.g. 3.0) are accepted too.
static func _is_whole_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	return typeof(value) == TYPE_FLOAT and is_finite(float(value)) and absf(float(value)) <= 9_007_199_254_740_991.0 and float(value) == floorf(float(value))
