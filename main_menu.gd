extends Node2D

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
	GameState.gold = 1000
	GameState.science = 200
	GameState.hand_cards.clear()
	GameState.techs_researched.clear()
	GameState.tiles.clear()
	GameState.explored.clear()
	GameState.town_elevation.clear()
	GameState.town_trees.clear()
	GameState.town_water.clear()
	GameState.battle_units.clear()
	GameState.battle_enemies.clear()
	GameState.battle_elevation.clear()
	GameState.battle_trees.clear()
	GameState.battle_water.clear()
	GameState.turn = 1
	get_tree().change_scene_to_file("res://shop.tscn")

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
