class_name ResultPopup
extends Control

signal replay_requested
signal retry_save_requested
signal new_run_requested
signal back_to_menu_requested

const SeedUtilsScript := preload(
	"res://scripts/generation/seed_utils.gd"
)
const PixelUIThemeScript := preload("res://scripts/ui/pixel_ui_theme.gd")

var _won := false
var _reason := ""
var _seed := 0
var _save_error := ""
var _discard_confirmation_pending := false
var _play_time_seconds := 0.0
var _enemies_defeated := 0
var _items_collected := 0
var _coins := 0


func _ready() -> void:
	var replay_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/ReplayButton") as Button
	if replay_button != null:
		replay_button.pressed.connect(_on_replay_pressed)

	var new_run_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/NewRunButton") as Button
	if new_run_button != null:
		new_run_button.pressed.connect(_on_new_run_pressed)

	var back_to_menu_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/BackToMenuButton") as Button
	if back_to_menu_button != null:
		back_to_menu_button.pressed.connect(_on_back_to_menu_pressed)

	_refresh_ui()
	visible = false


func setup(
	won: bool,
	reason: String,
	run_seed: int,
	play_time_seconds: float = 0.0,
	enemies_defeated: int = 0,
	items_collected: int = 0,
	coins: int = 0
) -> void:
	_won = won
	_reason = reason
	_seed = run_seed
	_play_time_seconds = maxf(play_time_seconds, 0.0)
	_enemies_defeated = maxi(enemies_defeated, 0)
	_items_collected = maxi(items_collected, 0)
	_coins = maxi(coins, 0)
	_refresh_ui()


func show_result(
	won: bool,
	reason: String,
	run_seed: int,
	play_time_seconds: float = 0.0,
	enemies_defeated: int = 0,
	items_collected: int = 0,
	coins: int = 0
) -> void:
	setup(won, reason, run_seed, play_time_seconds, enemies_defeated, items_collected, coins)
	visible = true


func hide_result() -> void:
	visible = false


func get_display_state() -> Dictionary:
	return {
		"won": _won,
		"outcome": "Victory" if _won else "Defeat",
		"reason": _reason,
		"seed": SeedUtilsScript.format_seed(_seed),
		"play_time": format_play_time(_play_time_seconds),
		"play_time_seconds": _play_time_seconds,
		"play_time_text": format_play_time(_play_time_seconds),
		"enemies_defeated": _enemies_defeated,
		"items_collected": _items_collected,
		"coins": _coins,
		"visible": visible,
	}


func get_play_time_seconds() -> float:
	return _play_time_seconds


func get_play_time_text() -> String:
	return format_play_time(_play_time_seconds)


func get_enemies_defeated() -> int:
	return _enemies_defeated


func get_items_collected() -> int:
	return _items_collected


func get_result_stats() -> Dictionary:
	return {
		"play_time_seconds": _play_time_seconds,
		"play_time": format_play_time(_play_time_seconds),
		"enemies_defeated": _enemies_defeated,
		"items_collected": _items_collected,
	}


static func format_play_time(seconds: float) -> String:
	var whole_seconds := maxi(int(floor(maxf(seconds, 0.0))), 0)
	var hours := int(whole_seconds / 3600)
	var minutes := int((whole_seconds % 3600) / 60)
	var remainder := whole_seconds % 60
	if hours > 0:
		return "%02d:%02d:%02d" % [hours, minutes, remainder]
	return "%02d:%02d" % [minutes, remainder]


func set_error(error: String) -> void:
	var error_label := get_node_or_null("PanelContainer/VBoxContainer/ErrorLabel") as Label
	if error_label == null:
		return
	error_label.text = error
	error_label.visible = not error.is_empty()


func set_save_error(error: String) -> void:
	_save_error = error
	if _save_error.is_empty():
		_discard_confirmation_pending = false
	_refresh_save_state()


func _refresh_save_state() -> void:
	var save_retry_pending := not _save_error.is_empty()
	set_error("Discard this unsaved result?" if _discard_confirmation_pending else _save_error)
	var replay_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/ReplayButton") as Button
	if replay_button != null:
		replay_button.text = "Retry Save" if save_retry_pending else "Watch Replay"
	var new_run_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/NewRunButton") as Button
	if new_run_button != null:
		new_run_button.text = "Discard & Play Again" if save_retry_pending else "Play Again"
		if _discard_confirmation_pending:
			new_run_button.text = "Confirm Discard"


func _refresh_ui() -> void:
	var title_label := get_node_or_null("PanelContainer/VBoxContainer/TitleLabel") as Label
	if title_label != null:
		title_label.text = "Victory" if _won else "Defeat"
		title_label.add_theme_color_override(
			"font_color",
			PixelUIThemeScript.COLOR_VICTORY if _won else PixelUIThemeScript.COLOR_DANGER
		)

	var reason_label := get_node_or_null("PanelContainer/VBoxContainer/ReasonLabel") as Label
	if reason_label != null:
		reason_label.text = "Reason: %s" % _reason

	var seed_label := get_node_or_null("PanelContainer/VBoxContainer/SeedLabel") as Label
	if seed_label != null:
		seed_label.text = "Seed: %s" % SeedUtilsScript.format_seed(_seed)

	var play_time_label := get_node_or_null("PanelContainer/VBoxContainer/PlayTimeLabel") as Label
	if play_time_label != null:
		play_time_label.text = "Play Time: %s" % format_play_time(_play_time_seconds)

	var enemies_label := get_node_or_null("PanelContainer/VBoxContainer/EnemiesDefeatedLabel") as Label
	if enemies_label != null:
		enemies_label.text = "Enemies Defeated: %d" % _enemies_defeated

	var items_label := get_node_or_null("PanelContainer/VBoxContainer/ItemsCollectedLabel") as Label
	if items_label != null:
		items_label.text = "Items Collected: %d" % _items_collected

	var coins_label := get_node_or_null("PanelContainer/VBoxContainer/CoinsLabel") as Label
	if coins_label != null:
		coins_label.text = "Coins: %d" % _coins

	set_save_error("")


func _on_replay_pressed() -> void:
	if not _save_error.is_empty():
		_discard_confirmation_pending = false
		_refresh_save_state()
		retry_save_requested.emit()
	else:
		replay_requested.emit()


func _on_new_run_pressed() -> void:
	if not _save_error.is_empty():
		_discard_confirmation_pending = not _discard_confirmation_pending
		_refresh_save_state()
		if _discard_confirmation_pending:
			return
	new_run_requested.emit()


func _on_back_to_menu_pressed() -> void:
	back_to_menu_requested.emit()
