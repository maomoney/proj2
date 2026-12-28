extends Node2D

const GRID_SCENE := preload("res://grid.tscn")

func _ready() -> void:
	$UI/VBox/LoadButton.disabled = not GameState.has_save()

func _on_start_button_pressed() -> void:
	if GameState.has_save():
		$UI/ConfirmDialog.popup_centered()
	else:
		_start_new_game()

func _on_confirm_dialog_confirmed() -> void:
	_start_new_game()

func _start_new_game() -> void:
	GameState.should_load_save = false
	GameState.gold = GameState.STARTING_GOLD
	GameState.science = GameState.STARTING_SCIENCE
	GameState.hp = GameState.STARTING_HP
	GameState.run_stats = GameState.NEW_RUN_STATS.duplicate()
	GameState.launch_progress = 0
	GameState.run_won = false
	GameState.hand_cards.assign(GameState.STARTING_HAND)
	GameState.techs_researched.clear()
	GameState.tiles.clear()
	GameState.explored.clear()
	GameState.town_elevation.clear()
	GameState.town_trees.clear()
	GameState.town_water.clear()
	GameState.town_chops.clear()
	GameState.battle_units.clear()
	GameState.battle_enemies.clear()
	GameState.turn = 1
	GameState.run_seed = GameState.new_run_seed()
	GameState.shop_roll = 0
	GameState.resources_looted = {}
	await _generate_map()
	get_tree().change_scene_to_file("res://shop.tscn")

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
