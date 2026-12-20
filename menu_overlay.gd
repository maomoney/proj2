extends Control

const RESOLUTIONS := [Vector2i(640, 360), Vector2i(756, 474), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3024, 1898), Vector2i(3840, 2160)]
const MENU_BUTTON_HOVER_ALPHA := 0.5

func _ready() -> void:
	$Modal.hide()
	$SettingsModal.hide()
	GameState.input_blocked = false

	var res_dropdown: OptionButton = $SettingsModal/MarginContainer/VBox/TabContainer/Graphics/ResolutionOption
	for r in RESOLUTIONS:
		res_dropdown.add_item("%d × %d" % [r.x, r.y])
	var current := DisplayServer.window_get_size()
	for i in RESOLUTIONS.size():
		if RESOLUTIONS[i] == current:
			res_dropdown.selected = i
			break

func _on_menu_button_pressed() -> void:
	$Modal.show()
	$Blocker.show()
	GameState.input_blocked = true

func _on_menu_button_mouse_entered() -> void:
	$MenuButton.modulate.a = MENU_BUTTON_HOVER_ALPHA

func _on_menu_button_mouse_exited() -> void:
	$MenuButton.modulate.a = 1.0

func _on_modal_close_pressed() -> void:
	$Modal.hide()
	$Blocker.hide()
	GameState.input_blocked = false

func _on_modal_save_exit_pressed() -> void:
	var scene := get_tree().current_scene
	if scene.has_method("quick_save"):
		scene.quick_save()
	GameState.input_blocked = false
	get_tree().change_scene_to_file("res://main.tscn")

func _on_settings_button_pressed() -> void:
	$Modal.hide()
	$SettingsModal.show()

func _on_settings_close_pressed() -> void:
	$SettingsModal.hide()
	$Modal.show()

func _on_resolution_selected(index: int) -> void:
	var res: Vector2i = RESOLUTIONS[index]
	get_tree().root.content_scale_size = res
	get_window().move_to_center()
