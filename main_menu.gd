extends Node2D

const GRID_SCENE := preload("res://grid.tscn")
const GAME_FONT := preload("res://assets/game_font.tres")
# The start picker (see _build_start_picker): one option per GameState.START_PACKAGES entry.
const PICKER_TITLE := "Choose your start"
const PICKER_TITLE_SIZE := 24
const OPTION_NAME_SIZE := 20
const OPTION_TEXT_SIZE := 16
const OPTION_WIDTH := 190.0
const OPTION_GAP := 12
const OPTION_PAD := 10
const OPTION_BG := Color(0.0, 0.0, 0.0, 0.45)
const PLAN_COLOR := Color(0.85, 0.85, 0.85)
const DETAIL_COLOR := Color(0.65, 0.65, 0.65)

var _picker: Control

# Background gradient, top to bottom (see GradientBackground): night sky to dusk.
const BG_TOP := Color(0.11, 0.13, 0.24)
const BG_BOTTOM := Color(0.33, 0.24, 0.36)

func _ready() -> void:
	GradientBackground.add_to(self, BG_TOP, BG_BOTTOM)
	$UI/VBox/LoadButton.disabled = not GameState.has_save()
	_build_start_picker()

func _on_start_button_pressed() -> void:
	if GameState.has_save():
		$UI/ConfirmDialog.popup_centered()
	else:
		_show_start_picker()

func _on_confirm_dialog_confirmed() -> void:
	_show_start_picker()

func _show_start_picker() -> void:
	$UI/VBox.hide()
	_picker.show()

func _on_picker_back_pressed() -> void:
	_picker.hide()
	$UI/VBox.show()

# The start picker, hidden: a title, a column per opening (name, plan, what it starts with,
# a Choose button that starts the game with it), and Back to the menu.
func _build_start_picker() -> void:
	_picker = CenterContainer.new()
	_picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picker.hide()
	$UI.add_child(_picker)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", OPTION_GAP)
	_picker.add_child(outer)
	var title := _label(PICKER_TITLE, PICKER_TITLE_SIZE, Color.WHITE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", OPTION_GAP)
	outer.add_child(row)
	for id: String in GameState.START_PACKAGES:
		row.add_child(_start_option(id))
	var back := Button.new()
	back.text = "Back"
	back.add_theme_font_override("font", GAME_FONT)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_on_picker_back_pressed)
	outer.add_child(back)

func _start_option(id: String) -> Control:
	var pkg: Dictionary = GameState.START_PACKAGES[id]
	var panel := PanelContainer.new()
	var bg := StyleBoxFlat.new()
	bg.bg_color = OPTION_BG
	bg.set_content_margin_all(OPTION_PAD)
	panel.add_theme_stylebox_override("panel", bg)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = OPTION_WIDTH
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(_label(pkg["name"], OPTION_NAME_SIZE, Color.WHITE))
	box.add_child(_label(pkg["plan"], OPTION_TEXT_SIZE, PLAN_COLOR))
	for line in start_package_lines(id):
		box.add_child(_label(line, OPTION_TEXT_SIZE, DETAIL_COLOR))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	var choose := Button.new()
	choose.text = "Choose"
	choose.add_theme_font_override("font", GAME_FONT)
	choose.pressed.connect(func() -> void:
		_picker.hide()
		_start_new_game(id))
	box.add_child(choose)
	return panel

# What an opening starts with, a line each: its hand ("Hand: Bowman x2, Clubman, Farm"), its
# researched techs, and its extra resources ("+2 Food").
static func start_package_lines(id: String) -> Array[String]:
	var pkg: Dictionary = GameState.START_PACKAGES[id]
	var all := CardData.get_all()
	var counts := {}
	for card_id: String in pkg["hand"]:
		counts[card_id] = int(counts.get(card_id, 0)) + 1
	var cards: Array[String] = []
	for card_id: String in counts:
		var card_name: String = all.get(card_id, {}).get("name", card_id)
		cards.append(card_name + (" x%d" % counts[card_id] if counts[card_id] > 1 else ""))
	var lines: Array[String] = ["Hand: " + ", ".join(cards)]
	if not pkg["techs"].is_empty():
		var techs: Array[String] = []
		for t: String in pkg["techs"]:
			techs.append(all.get(t, {}).get("name", t))
		lines.append("Researched: " + ", ".join(techs))
	for r: String in pkg["resources"]:
		lines.append("+%d %s" % [int(pkg["resources"][r]), r.capitalize()])
	return lines

func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", GAME_FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

# Starts a new run with the opening package_id (a GameState.START_PACKAGES key): generates the
# map, then starts turn 1 in town (the shop first opens after the first battle).
func _start_new_game(package_id: String) -> void:
	var pkg: Dictionary = GameState.START_PACKAGES[package_id]
	GameState.should_load_save = false
	GameState.gold = GameState.STARTING_GOLD
	GameState.science = GameState.STARTING_SCIENCE
	GameState.hp = GameState.STARTING_HP
	GameState.run_stats = GameState.NEW_RUN_STATS.duplicate()
	GameState.launch_progress = 0
	GameState.offers_taken = 0
	GameState.offer_skipped = {}
	GameState.policies.clear()
	GameState.upgrades.clear()
	GameState.pending_policy = -1
	GameState.run_won = false
	GameState.hand_cards.assign(pkg["hand"])
	GameState.techs_researched.assign(pkg["techs"])
	GameState.tiles.clear()
	GameState.explored.clear()
	GameState.town_elevation.clear()
	GameState.town_trees.clear()
	GameState.town_features.clear()
	GameState.features_placed = false
	GameState.town_water.clear()
	GameState.battle_units.clear()
	GameState.battle_enemies.clear()
	GameState.turn = 1
	GameState.run_seed = GameState.new_run_seed()
	GameState.shop_roll = 0
	GameState.resources = GameState.available_resources()  # every resource key, each set below
	for r: String in GameState.resources:
		GameState.resources[r] = int(GameState.STARTING_RESOURCES.get(r, 0)) + int(pkg["resources"].get(r, 0))
	await _generate_map()
	get_tree().change_scene_to_file("res://town.tscn")

# Generates the town map's terrain into GameState on an offscreen grid, with a progress bar
# in place of the menu.
func _generate_map() -> void:
	$UI/VBox.hide()
	$UI/Generating.show()
	var bar: ProgressBar = $UI/Generating/ProgressBar
	bar.value = 0.0
	var grid: Grid = GRID_SCENE.instantiate()
	grid.visible = false
	grid.process_mode = Node.PROCESS_MODE_DISABLED  # no input or animation; it's never shown
	add_child(grid)
	await get_tree().process_frame  # show the bar before the first step's work
	await grid.generate_terrain(func(f: float) -> void: bar.value = f)
	GameState.town_elevation = grid.elevation.duplicate()
	GameState.town_water = grid.water_to_state()
	GameState.town_trees = grid.trees_to_state()
	grid.queue_free()

func _on_load_button_pressed() -> void:
	var state := GameState.load_game()  # also sets saved_scene and techs
	if GameState.saved_scene in ["town", "battlefield"]:
		GameState.gold = state.get("gold", GameState.gold)
		GameState.science = state.get("science", GameState.science)
		GameState.hand_cards.assign(state.get("hand_cards", []))
		get_tree().change_scene_to_file("res://%s.tscn" % GameState.saved_scene)
	else:
		GameState.should_load_save = true
		get_tree().change_scene_to_file("res://shop.tscn")
