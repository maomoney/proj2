extends Node2D

const GRID_SCENE := preload("res://grid.tscn")

var _hand: HandManager
var _top_layer: CanvasLayer
var _grid: Grid

func _ready() -> void:
	_grid = GRID_SCENE.instantiate()
	add_child(_grid)
	_top_layer = CanvasLayer.new()
	_top_layer.layer = 10
	add_child(_top_layer)

	_hand = HandManager.new()
	_hand.show_sell_value = false
	_hand.card_filter = HandManager.town_filter
	_hand.preview_left = true
	_hand.strip_card_above_hand = true
	_hand.setup(self, _top_layer)
	_hand.drop_handler = _on_card_dropped
	_hand.hand_cards.assign(GameState.hand_cards)
	_hand.spawn()
	_grid.load_tiles(GameState.tiles)

	$UI/GoldRow/GoldLabel.text    = str(GameState.gold)
	$UI/GoldRow/ScienceLabel.text = str(GameState.science)

	const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
	var res_dropdown: OptionButton = $UI/SettingsModal/MarginContainer/VBox/TabContainer/Graphics/ResolutionOption
	for r in RESOLUTIONS:
		res_dropdown.add_item("%d × %d" % [r.x, r.y])
	var current := DisplayServer.window_get_size()
	for i in RESOLUTIONS.size():
		if RESOLUTIONS[i] == current:
			res_dropdown.selected = i
			break

# Hand drop handler: a card released over an empty grid cell becomes a tile.
func _on_card_dropped(card: Node2D) -> bool:
	_grid.highlight_cell = Grid.NO_CELL
	var c := _drop_cell(card)
	if c == Grid.NO_CELL:
		return false
	_grid.place_tile(c, card.card_id)
	_hand.remove_card(card)
	GameState.tiles = _grid.tiles_to_state()
	return true

# Empty grid cell under the card, or Grid.NO_CELL if it can't be placed there.
# Uses the sprite (centered on the cursor) once the card is stripped, else the card's center.
func _drop_cell(card: Node2D) -> Vector2i:
	var point: Vector2
	if card.is_chrome_visible():
		point = card.global_position + card.card_size * card.scale / 2.0
	else:
		point = card.to_global(card.drag_offset)
	var c := _grid.cell_at(point)
	if c == Grid.NO_CELL or _grid.has_tile(c):
		return Grid.NO_CELL
	return c

func _process(_delta: float) -> void:
	_hand.process_drag()
	var dragging := _hand._hand_card_dragging
	_grid.highlight_cell = _drop_cell(dragging) if is_instance_valid(dragging) else Grid.NO_CELL
	_grid.show_lines = is_instance_valid(dragging)
	if is_instance_valid(dragging):
		# Stripped sprite matches a grid cell on screen, following zoom.
		dragging.strip_sprite_screen_size = Grid.CELL_SIZE * _grid.scale.x

func _on_shop_button_pressed() -> void:
	GameState.hand_cards.assign(_hand.hand_cards)
	get_tree().change_scene_to_file("res://shop.tscn")

func _on_menu_button_pressed() -> void:
	$UI/Modal.open()

func _on_close_button_pressed() -> void:
	$UI/Modal.close()

func _on_settings_button_pressed() -> void:
	$UI/Modal.close()
	$UI/SettingsModal.show()

func _on_settings_close_pressed() -> void:
	$UI/SettingsModal.hide()
	$UI/Modal.open()

func _on_resolution_selected(index: int) -> void:
	const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
	var res: Vector2i = RESOLUTIONS[index]
	get_window().size = res
	get_window().move_to_center()

func _on_save_exit_pressed() -> void:
	GameState.hand_cards.assign(_hand.hand_cards)
	GameState.save_game([], _hand.hand_cards, GameState.gold, GameState.science, "town")
	get_tree().change_scene_to_file("res://main.tscn")
