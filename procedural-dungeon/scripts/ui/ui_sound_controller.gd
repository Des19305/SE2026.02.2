class_name UISoundController
extends RefCounted
## Centralized UI click sound binder (Issue #129).
##
## Connects BaseButton.pressed across a UI subtree (including dynamically added
## slot/offer buttons) to SoundManager.play_ui_click().
## - Plays on button click only; never connects mouse_entered (no hover sound).
## - Prevents duplicate bindings and duplicate audio triggers per interaction.
## - Output-only: never modifies gameplay ticks, RNG, or replay state.

const BOUND_META := &"_pixel_ui_click_bound"
const WATCHED_META := &"_pixel_ui_tree_watched"


static func bind_root(root: Node, sound_manager: Node) -> void:
	if root == null or not is_instance_valid(root) or sound_manager == null or not is_instance_valid(sound_manager):
		return
	_bind_subtree(root, sound_manager)


static func _bind_subtree(node: Node, sound_manager: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is BaseButton:
		_bind_button(node as BaseButton, sound_manager)
	if not node.has_meta(WATCHED_META):
		node.set_meta(WATCHED_META, true)
		node.child_entered_tree.connect(
			func(child: Node) -> void:
				if is_instance_valid(sound_manager):
					_bind_subtree(child, sound_manager)
		)
	for child in node.get_children():
		_bind_subtree(child, sound_manager)


static func _bind_button(button: BaseButton, sound_manager: Node) -> void:
	if button == null or button.has_meta(BOUND_META):
		return
	button.set_meta(BOUND_META, true)
	button.pressed.connect(
		func() -> void:
			if not is_instance_valid(button) or button.disabled:
				return
			if is_instance_valid(sound_manager) and sound_manager.has_method("play_ui_click"):
				sound_manager.play_ui_click()
	)
