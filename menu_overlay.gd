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
	_build_battle_speed()

# Battle speed under the resolution: a label, then a slider over GameState.BATTLE_SPEEDS with
# the speed ("2x") after it.
func _build_battle_speed() -> void:
	var graphics: VBoxContainer = $SettingsModal/MarginContainer/VBox/TabContainer/Graphics
	var res_label: Label = graphics.get_node("ResolutionLabel")
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	graphics.add_child(spacer)
	var label := Label.new()
	label.text = "Battle speed"
	label.label_settings = res_label.label_settings
	graphics.add_child(label)
	var row := HBoxContainer.new()
	graphics.add_child(row)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = GameState.BATTLE_SPEEDS.size() - 1
	slider.step = 1
	slider.tick_count = GameState.BATTLE_SPEEDS.size()
	slider.ticks_on_borders = true
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value = maxi(0, GameState.BATTLE_SPEEDS.find(GameState.battle_speed))
	row.add_child(slider)
	var value := Label.new()
	value.label_settings = res_label.label_settings
	value.custom_minimum_size = Vector2(40, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	var update := func(v: float) -> void:
		GameState.battle_speed = GameState.BATTLE_SPEEDS[int(v)]
		value.text = "%sx" % str(GameState.battle_speed).trim_suffix(".0")
	slider.value_changed.connect(update)
	update.call(slider.value)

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
