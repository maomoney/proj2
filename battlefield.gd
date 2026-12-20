extends Node2D

const ENEMIES := preload("res://enemies.gd")

var _hand: HandManager
var _top_layer: CanvasLayer
@onready var _grid: BattleGrid = $BattleGrid

func _ready() -> void:
	_top_layer = CanvasLayer.new()
	_top_layer.layer = 10
	add_child(_top_layer)

	_hand = HandManager.new()
	_hand.show_sell_value = false
	_hand.card_filter = HandManager.battle_filter
	_hand.preview_left = true
	_hand.strip_card_above_hand = true
	_hand.setup(self, _top_layer)
	_hand.drop_handler = _on_card_dropped
	_hand.hand_cards.assign(GameState.hand_cards)
	_hand.spawn()
	_grid.load_units(GameState.battle_units)
	# Enemies spawn once per battle; a saved battle keeps its enemies where they were.
	if GameState.battle_enemies.is_empty():
		_grid.spawn_enemies(ENEMIES.get_enemies(GameState.turn))
		GameState.battle_enemies = _grid.units_to_state(true)
	else:
		_grid.load_units(GameState.battle_enemies, true)

func _process(_delta: float) -> void:
	_hand.process_drag()
	var dragging := _hand._hand_card_dragging
	var is_dragging := is_instance_valid(dragging)
	_grid.show_lines = is_dragging
	_grid.highlight_cell = _drop_cell(dragging) if is_dragging else BattleGrid.NO_CELL
	if is_dragging:
		# Stripped sprite matches a placed Unit on screen (1:1 with the grid), following zoom.
		dragging.strip_sprite_screen_scale = _grid.scale.x

# Hand drop handler: a unit card released over an empty cell is placed there.
func _on_card_dropped(card: Node2D) -> bool:
	_grid.highlight_cell = BattleGrid.NO_CELL
	var c := _drop_cell(card)
	if c == BattleGrid.NO_CELL:
		return false
	_grid.place_unit(c, card.card_id)
	_hand.remove_card(card)
	GameState.battle_units = _grid.units_to_state()
	return true

# Empty player-side cell under the card, or NO_CELL. Uses the sprite (centered on the cursor)
# once the card is stripped, else the card's center.
func _drop_cell(card: Node2D) -> Vector2i:
	var point: Vector2
	if card.is_chrome_visible():
		point = card.global_position + card.card_size * card.scale / 2.0
	else:
		point = card.to_global(card.drag_offset)
	var c := _grid.cell_at(point)
	if c == BattleGrid.NO_CELL or _grid.has_unit(c) or not _grid.is_player_side(c):
		return BattleGrid.NO_CELL
	return c

func quick_save() -> void:
	GameState.hand_cards.assign(_hand.hand_cards)
	GameState.save_game([], _hand.hand_cards, GameState.gold, GameState.science, "battlefield")

func _on_done_button_pressed() -> void:
	GameState.hand_cards.assign(_hand.hand_cards)
	GameState.turn += 1
	GameState.battle_enemies.clear()
	get_tree().change_scene_to_file("res://shop.tscn")
