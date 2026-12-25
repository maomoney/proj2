extends Node2D

const GRID_SCENE := preload("res://grid.tscn")
const COIN_TEX := preload("res://assets/icons/coin.png")
const GAME_FONT := preload("res://assets/game_font.tres")
const EXPLORE_COST := 10
const EXPLORE_COST_INC := 5
# Distance of the nearest explorable ring, just outside the start region.
const EXPLORE_COST_BASE_DISTANCE := Grid.START_RADIUS + 1
const TOOLTIP_OFFSET := Vector2(16, 16)
const GOLD_COLOR := Color(0.949, 0.761, 0.051, 1)
const NO_GOLD_COLOR := Color(0.9, 0.25, 0.25, 1)

var _hand: HandManager
var _top_layer: CanvasLayer
var _grid: Grid
var _explore_tooltip: PanelContainer
var _explore_cost_label: Label
var _leaving := false

func _ready() -> void:
	_grid = GRID_SCENE.instantiate()
	_grid.explore_cost_fn = _explore_cost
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
	_grid.load_explored(GameState.explored)
	_grid.load_tiles(GameState.tiles)
	# Saves from before exploration existed: cells with tiles count as explored.
	for c in _grid.tiles:
		_grid.explore(c)
	GameState.explored = _grid.explored_to_state()
	# Terrain is generated when a new game starts (main menu); this covers saves from before
	# that, after the tiles so it keeps clear of them.
	if GameState.town_elevation.size() != Grid.GRID_COLS * Grid.GRID_ROWS:
		_grid.generate_terrain()
		GameState.town_elevation = _grid.elevation.duplicate()
		GameState.town_water = _grid.water_to_state()
		GameState.town_trees = _grid.trees_to_state()
	else:
		_grid.set_elevation(GameState.town_elevation)
		_grid.load_water(GameState.town_water)
		_grid.load_trees(GameState.town_trees)
	_build_explore_tooltip()

# Hand drop handler: a card released over an empty grid cell becomes a tile, if the town's
# resources cover its upkeep; otherwise it flashes red and returns to the hand.
func _on_card_dropped(card: Node2D) -> bool:
	_grid.highlight_cell = Grid.NO_CELL
	var c := _drop_cell(card)
	if c == Grid.NO_CELL:
		return false
	var lacking := GameState.lacking_resources(card.card_id, c)
	if not lacking.is_empty():
		_hand.flash_reject(card)
		$UI/GoldRow.flash_resources(lacking)
		return false
	_grid.place_tile(c, card.card_id)
	_hand.remove_card(card)
	GameState.tiles = _grid.tiles_to_state()
	return true

# Buildable grid cell under the card (explored, empty, dry, no tree), or Grid.NO_CELL if it can't be placed there.
# Uses the sprite (centered on the cursor) once the card is stripped, else the card's center.
func _drop_cell(card: Node2D) -> Vector2i:
	var point: Vector2
	if card.is_chrome_visible():
		point = card.global_position + card.card_size * card.scale / 2.0
	else:
		point = card.to_global(card.drag_offset)
	var c := _grid.cell_at(point)
	if c == Grid.NO_CELL or not _grid.can_build(c):
		return Grid.NO_CELL
	return c

func _process(_delta: float) -> void:
	_hand.process_drag()
	var dragging := _hand._hand_card_dragging
	var explore_cell := Grid.NO_CELL
	_update_effect_area(dragging if is_instance_valid(dragging) else null)
	if is_instance_valid(dragging):
		_grid.highlight_cell = _drop_cell(dragging)
		# Stripped sprite matches a grid cell on screen, following zoom.
		dragging.strip_sprite_screen_size = Grid.CELL_SIZE * _grid.scale.x
	else:
		explore_cell = _explore_cell()
		_grid.highlight_cell = explore_cell
	_grid.show_lines = is_instance_valid(dragging)
	_update_explore_tooltip(explore_cell)

# Explorable cell (unexplored, next to explored ground) under the mouse, or Grid.NO_CELL.
func _explore_cell() -> Vector2i:
	if get_viewport().gui_get_hovered_control() != null or _hand.hand_card_hovered != null:
		return Grid.NO_CELL
	var c := _grid.cell_at(get_global_mouse_position())
	if c == Grid.NO_CELL or not _grid.can_explore(c):
		return Grid.NO_CELL
	return c

# Gold cost to explore a cell: the base cost for the nearest ring, plus an increment for each
# additional tile of distance from the center beyond that, less the "exploreDiscount" of every
# building in town (e.g. Scout Camps), down to 0.
func _explore_cost(c: Vector2i) -> int:
	var extra_dist := _grid.distance_from_center(c) - EXPLORE_COST_BASE_DISTANCE
	var cost := EXPLORE_COST + EXPLORE_COST_INC * maxi(0, extra_dist)
	return maxi(0, cost - GameState.building_bonus("exploreDiscount"))

func _build_explore_tooltip() -> void:
	_explore_tooltip = PanelContainer.new()
	_explore_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_explore_tooltip.visible = false
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	_explore_tooltip.add_child(row)
	var title := _tooltip_label("Explore", Color.WHITE)
	row.add_child(title)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(8, 0)
	row.add_child(spacer)
	var icon := TextureRect.new()
	icon.texture = COIN_TEX
	icon.custom_minimum_size = Vector2(16, 16)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	_explore_cost_label = _tooltip_label(str(EXPLORE_COST), GOLD_COLOR)
	row.add_child(_explore_cost_label)
	$UI.add_child(_explore_tooltip)

func _tooltip_label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", GAME_FONT)
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	return label

func _update_explore_tooltip(c: Vector2i) -> void:
	_explore_tooltip.visible = c != Grid.NO_CELL
	if not _explore_tooltip.visible:
		return
	var cost := _explore_cost(c)
	var affordable := GameState.gold >= cost
	_explore_cost_label.text = str(cost)
	_explore_cost_label.add_theme_color_override("font_color", GOLD_COLOR if affordable else NO_GOLD_COLOR)
	# Keep the tooltip on screen near the cursor.
	var mouse := get_viewport().get_mouse_position()
	var size := _explore_tooltip.get_combined_minimum_size()
	var view := get_viewport_rect().size
	var pos := mouse + TOOLTIP_OFFSET
	pos.x = minf(pos.x, view.x - size.x)
	pos.y = minf(pos.y, view.y - size.y)
	_explore_tooltip.position = pos
	_explore_tooltip.size = size

# Adjacency bonuses while a building card is dragged: for a bonus building (e.g. Granary), the
# cells around where it would go, marking the buildings there it would boost; for a building
# that gets bonuses (e.g. Farm), the cells around each bonus building that would boost it,
# marking those. Hidden otherwise.
func _update_effect_area(card: Node2D) -> void:
	var cells := {}
	var marks := {}
	if card != null and CardData.get_type(card.card_id) == "Building":
		var all := CardData.get_all()
		var bonus: Dictionary = all[card.card_id].get("adjacentBonus", {})
		var c := _drop_cell(card)
		if not bonus.is_empty() and c != Grid.NO_CELL:
			for d in GameState.ADJACENT_DIRS:
				cells[c + d] = true
				if _grid.tiles.has(c + d) and bonus["targets"].has(_grid.tiles[c + d].card_id):
					marks[c + d] = true
		for t: Vector2i in _grid.tiles:
			if all.get(_grid.tiles[t].card_id, {}).get("adjacentBonus", {}).get("targets", []).has(card.card_id):
				marks[t] = true
				for d in GameState.ADJACENT_DIRS:
					cells[t + d] = true
	_grid.set_effect_area(cells, marks)

# A click on an explorable cell spends gold to reveal it.
func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if is_instance_valid(_hand._hand_card_dragging):
		return
	var c := _explore_cell()
	if c == Grid.NO_CELL:
		return
	var cost := _explore_cost(c)
	if GameState.gold < cost:
		return
	GameState.gold -= cost
	$UI/GoldRow/GoldLabel.text = str(GameState.gold)
	_grid.explore(c)
	GameState.explored = _grid.explored_to_state()
	FloatText.spawn(_top_layer, _grid.cell_screen_center(c), -cost, false)
	get_viewport().set_input_as_handled()

func _on_done_button_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	GameState.hand_cards.assign(_hand.hand_cards)
	# Slide non-unit cards off-screen and bring units up before switching scenes
	await _hand.set_filter(HandManager.battle_filter).finished
	GameState.town_view = _grid.get_view()  # the battlefield starts from this view
	GameState.swap_scene("res://battlefield.tscn")

func quick_save() -> void:
	GameState.hand_cards.assign(_hand.hand_cards)
	GameState.save_game([], _hand.hand_cards, GameState.gold, GameState.science, "town")
