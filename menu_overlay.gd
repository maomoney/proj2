extends Control

const RESOLUTIONS := [Vector2i(640, 360), Vector2i(756, 474), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3024, 1898), Vector2i(3840, 2160)]
const MENU_BUTTON_HOVER_ALPHA := 0.5
# The tech tree button, left of the menu button (same size, TECH_BUTTON_GAP px apart): a
# pixel icon of a small tree of three boxes (researched gold, available light, locked gray).
const TECH_BUTTON_GAP := 4.0
const ICON_OUTLINE := Color("2b1d0e")
const ICON_RESEARCHED := Color(0.949, 0.761, 0.051)
const ICON_AVAILABLE := Color(0.97, 0.92, 0.78)
const ICON_LOCKED := Color(0.55, 0.55, 0.55)
# The policies button, left of the tech tree button: a pixel scroll (parchment between two
# rollers, lines of text, a red seal).
const ICON_SEAL := Color(0.72, 0.16, 0.12)

var _tech_tree: TechTreePanel
var _policies: PoliciesPanel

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
	_build_tech_tree()
	_build_policies()

# The tech tree button beside the menu button, and the tree it opens (see TechTreePanel).
func _build_tech_tree() -> void:
	var menu: TextureButton = $MenuButton
	var button := TextureButton.new()
	button.name = "TechTreeButton"
	button.tooltip_text = "Tech Tree"
	button.texture_normal = _tech_icon()
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_CENTERED
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.offset_right = menu.offset_left - TECH_BUTTON_GAP
	button.offset_left = button.offset_right - (menu.offset_right - menu.offset_left)
	button.offset_top = menu.offset_top
	button.offset_bottom = menu.offset_bottom
	button.pressed.connect(_open_tech_tree)
	button.mouse_entered.connect(func() -> void: button.modulate.a = MENU_BUTTON_HOVER_ALPHA)
	button.mouse_exited.connect(func() -> void: button.modulate.a = 1.0)
	add_child(button)
	move_child(button, menu.get_index() + 1)
	_tech_tree = TechTreePanel.new()
	_tech_tree.closed.connect(func() -> void: GameState.input_blocked = false)
	add_child(_tech_tree)

# The policies button left of the tech tree button, and the list it opens (see PoliciesPanel).
func _build_policies() -> void:
	var tech: TextureButton = $TechTreeButton
	var button := TextureButton.new()
	button.name = "PoliciesButton"
	button.tooltip_text = "Policies"
	button.texture_normal = _policies_icon()
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_CENTERED
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.offset_right = tech.offset_left - TECH_BUTTON_GAP
	button.offset_left = button.offset_right - (tech.offset_right - tech.offset_left)
	button.offset_top = tech.offset_top
	button.offset_bottom = tech.offset_bottom
	button.pressed.connect(func() -> void:
		GameState.input_blocked = true
		_policies.open())
	button.mouse_entered.connect(func() -> void: button.modulate.a = MENU_BUTTON_HOVER_ALPHA)
	button.mouse_exited.connect(func() -> void: button.modulate.a = 1.0)
	add_child(button)
	move_child(button, tech.get_index() + 1)
	_policies = PoliciesPanel.new()
	_policies.closed.connect(func() -> void: GameState.input_blocked = false)
	add_child(_policies)

# Opens the tree with the techs researched so far: the shop's own list while shopping (it
# only reaches GameState on leaving), else GameState's.
func _open_tech_tree() -> void:
	var scene := get_tree().current_scene
	var researched: Array = GameState.techs_researched
	if scene != null and "techs_researched" in scene:
		researched = scene.get("techs_researched")
	GameState.input_blocked = true
	_tech_tree.open(researched)

# 16x16: a box on the left linked to two on the right, each outlined.
func _tech_icon() -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var line := func(from: Vector2i, to: Vector2i) -> void:
		for x in range(mini(from.x, to.x), maxi(from.x, to.x) + 1):
			for y in range(mini(from.y, to.y), maxi(from.y, to.y) + 1):
				img.set_pixel(x, y, ICON_OUTLINE)
	line.call(Vector2i(5, 8), Vector2i(7, 8))
	line.call(Vector2i(7, 3), Vector2i(7, 12))
	line.call(Vector2i(7, 3), Vector2i(10, 3))
	line.call(Vector2i(7, 12), Vector2i(10, 12))
	for box: Array in [[Vector2i(0, 5), ICON_RESEARCHED], [Vector2i(10, 0), ICON_AVAILABLE], [Vector2i(10, 9), ICON_LOCKED]]:
		var at: Vector2i = box[0]
		img.fill_rect(Rect2i(at, Vector2i(6, 6)), ICON_OUTLINE)
		img.fill_rect(Rect2i(at + Vector2i.ONE, Vector2i(4, 4)), box[1])
	return ImageTexture.create_from_image(img)

# 16x16: a parchment sheet between a roller at top and bottom, three lines of text, a seal.
func _policies_icon() -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(2, 1, 12, 14), ICON_OUTLINE)
	img.fill_rect(Rect2i(3, 3, 10, 10), ICON_AVAILABLE)
	for y in [1, 13]:  # the rollers, wider than the sheet
		img.fill_rect(Rect2i(1, y, 14, 2), ICON_OUTLINE)
		img.fill_rect(Rect2i(2, y, 12, 1), ICON_RESEARCHED)
	for y in [5, 7, 9]:
		img.fill_rect(Rect2i(5, y, 6 if y < 9 else 3, 1), ICON_OUTLINE)
	img.fill_rect(Rect2i(9, 9, 3, 3), ICON_SEAL)
	return ImageTexture.create_from_image(img)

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
