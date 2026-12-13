class_name ResultPopup
extends Control

signal replay_requested
signal new_run_requested

const SeedUtilsScript := preload(
	"res://scripts/generation/seed_utils.gd"
)

var _won := false
var _reason := ""
var _seed := 0
var _play_time_seconds := 0.0
var _enemies_defeated := 0
var _items_collected := 0


func _ready() -> void:
	var replay_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/ReplayButton") as Button
	if replay_button != null:
		replay_button.pressed.connect(_on_replay_pressed)

	var new_run_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/NewRunButton") as Button
	if new_run_button != null:
		new_run_button.pressed.connect(_on_new_run_pressed)

	_refresh_ui()
	visible = false


func setup(
	won: bool,
	reason: String,
	run_seed: int,
	play_time_seconds: float = 0.0,
	enemies_defeated: int = 0,
	items_collected: int = 0
) -> void:
	_won = won
	_reason = reason
	_seed = run_seed
	_play_time_seconds = maxf(play_time_seconds, 0.0)
	_enemies_defeated = maxi(enemies_defeated, 0)
	_items_collected = maxi(items_collected, 0)
	_refresh_ui()


func show_result(
	won: bool,
	reason: String,
	run_seed: int,
	play_time_seconds: float = 0.0,
	enemies_defeated: int = 0,
	items_collected: int = 0
) -> void:
	setup(won, reason, run_seed, play_time_seconds, enemies_defeated, items_collected)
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


func _refresh_ui() -> void:
	var title_label := get_node_or_null("PanelContainer/VBoxContainer/TitleLabel") as Label
	if title_label != null:
		title_label.text = "Victory" if _won else "Defeat"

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

	set_error("")


func _on_replay_pressed() -> void:
	replay_requested.emit()


func _on_new_run_pressed() -> void:
	new_run_requested.emit()
