extends Node2D

const GRID_SCENE := preload("res://grid.tscn")
const COIN_TEX := preload("res://assets/icons/coin.png")
const GAME_FONT := preload("res://assets/game_font.tres")
const EXPLORE_COST := 5
const EXPLORE_COST_INC := 2
# Distance of the nearest explorable ring, just outside the start region.
const EXPLORE_COST_BASE_DISTANCE := Grid.START_RADIUS + 1
const TOOLTIP_OFFSET := Vector2(16, 16)
const GOLD_COLOR := Color(0.949, 0.761, 0.051, 1)
const NO_GOLD_COLOR := Color(0.9, 0.25, 0.25, 1)
const YIELD_GAIN_COLOR := Color(0.45, 0.9, 0.45, 1)
const YIELD_LOSS_COLOR := Color(0.95, 0.4, 0.4, 1)
const YIELD_ICON_SIZE := 16.0
const YIELD_ENTRY_GAP := 8.0  # px between one resource's "+ (icon) n" and the next
const RESOURCE_ICONS: Dictionary = preload("res://card.gd").UPKEEP_ICONS  # by card data key
const CARD_SCRIPT := preload("res://card.gd")
# Dragging a building with workers this far (screen px) takes one of them out.
const DRAG_THRESHOLD := 4.0
# A worker dragged out of a building goes back to the hand when released over it, or within
# this far of the bottom of the screen.
const HAND_RETURN_ZONE := 60.0

var _hand: HandManager
var _top_layer: CanvasLayer
var _grid: Grid
var _explore_tooltip: PanelContainer
var _explore_cost_label: Label
# "+ (icon) n" per resource a dragged building would add to the town's yields, where it'd go.
var _yield_tooltip: PanelContainer
var _yield_row: HBoxContainer
var _yield_shown := {}  # the yield change _yield_row was built for
# Stats panels for the selection, one shown at a time: a building, or an empty cell.
var _panel: BuildingPanel
var _cell_panel: CellPanel
var _leaving := false
# A press on a building with workers (screen position): becomes a worker drag once it moves.
var _press_cell := Grid.NO_CELL
var _press_pos := Vector2.ZERO
# A worker dragged out of a building: the building, and the card shown for it (a bare sprite
# over the map, the whole card over the hand). The building already shows one worker fewer.
var _worker_from := Grid.NO_CELL
var _worker_card: Node2D = null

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
	_finish_chops()
	_build_explore_tooltip()
	_build_yield_tooltip()
	_panel = BuildingPanel.new()
	_panel.grid = _grid
	_panel.below = $UI/GoldRow
	_panel.worker_add_requested.connect(_on_worker_add_requested)
	_panel.worker_remove_requested.connect(_on_worker_remove_requested)
	$UI.add_child(_panel)
	_cell_panel = CellPanel.new()
	_cell_panel.grid = _grid
	_cell_panel.below = $UI/GoldRow
	_cell_panel.chop_requested.connect(_on_chop_requested)
	$UI.add_child(_cell_panel)

# Hand drop handler: a card released over an empty grid cell becomes a tile, if the town's
# resources cover its upkeep; otherwise it flashes red and returns to the hand. A worker card
# released over a building with a free worker slot goes in it, on the same terms.
func _on_card_dropped(card: Node2D) -> bool:
	_grid.highlight_cell = Grid.NO_CELL
	var c := _drop_cell(card)
	if c == Grid.NO_CELL:
		return false
	return place_card(card, c)

# Puts hand card `card` on cell c (one _drop_cell allows): a worker into the building there, a
# building as a new tile, if the town's resources cover the upkeep; otherwise it flashes red.
# Returns whether it was placed (the card has left the hand).
func place_card(card: Node2D, c: Vector2i) -> bool:
	if CardData.get_type(card.card_id) == "Worker":
		if not _change_workers({c: 1}):
			_hand.flash_reject(card)
			return false
		_hand.remove_card(card)
		GameState.hand_cards.assign(_hand.hand_cards)
		return true
	var lacking := GameState.lacking_resources(card.card_id, c)
	if not lacking.is_empty():
		_hand.flash_reject(card)
		$UI/GoldRow.flash_resources(lacking)
		return false
	_grid.place_tile(c, card.card_id)
	_hand.remove_card(card)
	GameState.tiles = _grid.tiles_to_state()
	return true

# Grid cell the card would go on, or Grid.NO_CELL if it can't be placed there: for a worker, a
# building with a free worker slot; for anything else, a cell it can be built on (explored, empty,
# dry, no tree, and its "placement", see Grid.can_build). Uses the sprite (centered on the cursor)
# once the card is stripped, else the card's center.
func _drop_cell(card: Node2D) -> Vector2i:
	var point: Vector2
	if card.is_chrome_visible():
		point = card.global_position + card.card_size * card.scale / 2.0
	else:
		point = card.to_global(card.drag_offset)
	var c := _grid.cell_at(point)
	if c == Grid.NO_CELL:
		return Grid.NO_CELL
	if CardData.get_type(card.card_id) == "Worker":
		return c if _grid.has_worker_slot(c) else Grid.NO_CELL
	return c if _grid.can_build(c, card.card_id) else Grid.NO_CELL

func _process(_delta: float) -> void:
	_hand.process_drag()
	_update_press()
	_hand.external_drag = _worker_card != null
	var dragging := _hand._hand_card_dragging
	var is_dragging := is_instance_valid(dragging)
	var explore_cell := Grid.NO_CELL
	var delta := {}  # the yield change shown by the tooltip
	_update_effect_area(dragging if is_dragging else null)
	if _worker_card != null:
		delta = _update_worker_drag()
	elif is_dragging:
		var c := _drop_cell(dragging)
		_grid.highlight_cell = c
		if CardData.get_type(dragging.card_id) == "Worker":
			# Stripped sprite matches a placed Unit on screen (1:1 with the grid), following zoom.
			dragging.strip_sprite_screen_scale = _grid.scale.x
			if c != Grid.NO_CELL:
				delta = GameState.workers_yield_delta({c: 1})
		else:
			# Stripped sprite matches a grid cell on screen, following zoom.
			dragging.strip_sprite_screen_size = Grid.CELL_SIZE * _grid.scale.x
			if c != Grid.NO_CELL and CardData.get_type(dragging.card_id) == "Building":
				delta = GameState.yield_delta(dragging.card_id, c)
	else:
		explore_cell = _explore_cell()
		_grid.highlight_cell = explore_cell
	_grid.show_lines = is_dragging or _worker_card != null
	_grid.lines_build_card = dragging.card_id if is_dragging and CardData.get_type(dragging.card_id) == "Building" else ""
	_panel.can_add_worker = _worker_in_hand() != null
	_update_explore_tooltip(explore_cell)
	_update_yield_tooltip(delta)

# A worker card in the hand (not being dragged), or null if there's none.
func _worker_in_hand() -> Node2D:
	for i in range(_hand.hand_nodes.size() - 1, -1, -1):
		var card := _hand.hand_nodes[i]
		if card.card_id == CardData.WORKER_ID and not card.dragging:
			return card
	return null

# Changes the workers in town by `changes` ({cell: +n or -n}), if the town's resources still
# cover every upkeep afterwards; otherwise flashes the resources that would run short.
# Returns whether the change was made.
func _change_workers(changes: Dictionary) -> bool:
	var lacking := GameState.workers_lacking(changes)
	if not lacking.is_empty():
		$UI/GoldRow.flash_resources(lacking)
		return false
	for c: Vector2i in changes:
		_grid.set_workers(c, _grid.workers_at(c) + changes[c])
	GameState.tiles = _grid.tiles_to_state()
	return true

# The panel's + button: a worker card from the hand goes into the building at c.
func _on_worker_add_requested(c: Vector2i) -> void:
	var card := _worker_in_hand()
	if card == null or not _grid.has_worker_slot(c) or not _change_workers({c: 1}):
		return
	_hand.remove_card(card)
	GameState.hand_cards.assign(_hand.hand_cards)

# The panel's - button: a worker comes out of the building at c, back to the hand as a card.
func _on_worker_remove_requested(c: Vector2i) -> void:
	if _grid.workers_at(c) <= 0 or not _change_workers({c: -1}):
		return
	_hand.add_card(CardData.WORKER_ID)
	GameState.hand_cards.assign(_hand.hand_cards)

# A press on a building with workers takes one out once the mouse moves far enough (see
# _pick_up_worker); a release before that leaves it a click (the building stays selected).
func _update_press() -> void:
	if _press_cell == Grid.NO_CELL:
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or _grid.workers_at(_press_cell) <= 0:
		_press_cell = Grid.NO_CELL
	elif get_viewport().get_mouse_position().distance_to(_press_pos) > DRAG_THRESHOLD:
		_pick_up_worker(_press_cell)
		_press_cell = Grid.NO_CELL

# Takes a worker out of the building at c and starts dragging it, shown as a stripped worker
# card at the cursor. The town's state keeps it in the building until it's dropped somewhere
# else (see _drop_worker); the selection clears meanwhile, as the panel would show it there.
func _pick_up_worker(c: Vector2i) -> void:
	_grid.set_workers(c, _grid.workers_at(c) - 1)
	_worker_from = c
	_select_cell(Grid.NO_CELL)
	_worker_card = CARD_SCRIPT.new()
	_worker_card.card_id = CardData.WORKER_ID
	_worker_card.visible = false  # until it's placed at the cursor (see _update_worker_drag)
	_top_layer.add_child(_worker_card)
	# Start stripped (bare sprite), with the cursor at the card's center.
	_worker_card.chrome_alpha = 0.0
	_worker_card.set_chrome_visible(false)
	_worker_card.drag_offset = _worker_card.scaled_size() / 2.0

# While a worker is dragged out of a building: the card follows the cursor, growing its frame
# over the hand and fading back to the bare sprite off it; the building it would go to is
# highlighted. Drops it when the mouse is released. Returns the yield change it would make.
func _update_worker_drag() -> Dictionary:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_drop_worker()
		return {}
	var over_hand := _over_hand()
	_worker_card.set_chrome_visible(over_hand)
	_worker_card.strip_sprite_screen_scale = _grid.scale.x
	_worker_card.position = get_viewport().get_mouse_position() - _worker_card.drag_offset
	_worker_card.visible = true
	var to := Grid.NO_CELL if over_hand else _worker_target()
	_grid.highlight_cell = to
	var changes := _worker_changes(over_hand, to)
	return GameState.workers_yield_delta(changes) if not changes.is_empty() else {}

# Building with a free worker slot under the cursor, or Grid.NO_CELL.
func _worker_target() -> Vector2i:
	var c := _grid.cell_at(get_global_mouse_position())
	return c if c != Grid.NO_CELL and _grid.has_worker_slot(c) else Grid.NO_CELL

# How dropping the dragged worker would change the town's workers: out of its building, into
# the hand (over_hand) or the building at `to`; nothing for anywhere else, or its own building.
func _worker_changes(over_hand: bool, to: Vector2i) -> Dictionary:
	if over_hand:
		return {_worker_from: -1}
	if to != Grid.NO_CELL and to != _worker_from:
		return {_worker_from: -1, to: 1}
	return {}

# Released over the hand: the worker becomes a card again. Over a building with a free slot:
# it moves there, which is then selected. Anywhere else, or if the town's resources wouldn't
# cover every upkeep after the move (they flash): back to the building it came from.
func _drop_worker() -> void:
	var over_hand := _over_hand()
	var to := Grid.NO_CELL if over_hand else _worker_target()
	var card_pos := _worker_card.position
	_worker_card.queue_free()
	_worker_card = null
	_grid.set_workers(_worker_from, _grid.workers_at(_worker_from) + 1)  # until the move is made
	var changes := _worker_changes(over_hand, to)
	_worker_from = Grid.NO_CELL
	_grid.highlight_cell = Grid.NO_CELL
	if changes.is_empty() or not _change_workers(changes):
		return
	if over_hand:
		# Slide into the hand from where the dragged card was, not from below the screen.
		_hand.add_card(CardData.WORKER_ID, card_pos)
		GameState.hand_cards.assign(_hand.hand_cards)
	else:
		_select_cell(to)

# Cursor is over the hand (or the bottom of the screen when the hand is empty).
func _over_hand() -> bool:
	var zone_top := minf(_hand.hand_top_y(), get_viewport_rect().size.y - HAND_RETURN_ZONE)
	return get_viewport().get_mouse_position().y >= zone_top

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
	_place_tooltip(_explore_tooltip)

# Keeps a tooltip on screen near the cursor.
func _place_tooltip(tip: Control) -> void:
	var mouse := get_viewport().get_mouse_position()
	var tip_size := tip.get_combined_minimum_size()
	var view := get_viewport_rect().size
	var pos := mouse + TOOLTIP_OFFSET
	pos.x = minf(pos.x, view.x - tip_size.x)
	pos.y = minf(pos.y, view.y - tip_size.y)
	tip.position = pos
	tip.size = tip_size

func _build_yield_tooltip() -> void:
	_yield_tooltip = PanelContainer.new()
	_yield_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_yield_tooltip.visible = false
	_yield_row = HBoxContainer.new()
	_yield_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_yield_row.add_theme_constant_override("separation", 4)
	_yield_tooltip.add_child(_yield_row)
	$UI.add_child(_yield_tooltip)

# What a dragged card or worker would change in the town's yields where it'd go: a building
# card its own yield, plus adjacency bonuses it gets or gives; a worker its building's yield
# per worker, bonuses included (less that of the building it leaves). Hidden if nothing.
func _update_yield_tooltip(delta: Dictionary) -> void:
	_yield_tooltip.visible = not delta.is_empty()
	if delta.is_empty():
		return
	if delta != _yield_shown:
		_yield_shown = delta
		for child in _yield_row.get_children():
			_yield_row.remove_child(child)
			child.queue_free()
		for k: String in delta:
			if _yield_row.get_child_count() > 0:
				var gap := Control.new()
				gap.custom_minimum_size = Vector2(YIELD_ENTRY_GAP, 0)
				_yield_row.add_child(gap)
			var amount: int = delta[k]
			var color := YIELD_GAIN_COLOR if amount > 0 else YIELD_LOSS_COLOR
			_yield_row.add_child(_tooltip_label("+" if amount > 0 else "-", color))
			var icon := TextureRect.new()
			icon.texture = RESOURCE_ICONS.get(k)
			icon.custom_minimum_size = Vector2(YIELD_ICON_SIZE, YIELD_ICON_SIZE)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_yield_row.add_child(icon)
			_yield_row.add_child(_tooltip_label(str(absi(amount)), color))
	_place_tooltip(_yield_tooltip)

# Selects explored town cell c, outlining it and showing the stats panel: the building there,
# or else the cell's terrain and the yield bonuses it offers. Anything else (NO_CELL, a cell
# not explored) clears the selection.
func _select_cell(c: Vector2i) -> void:
	if c == Grid.NO_CELL or not _grid.is_explored(c):
		_grid.selected_cell = Grid.NO_CELL
		_panel.clear()
		_cell_panel.clear()
		return
	_grid.selected_cell = c
	if _grid.tiles.has(c):
		_cell_panel.clear()
		_panel.show_building(_grid.tiles[c].card_id, c)
	else:
		_panel.clear()
		_cell_panel.show_cell(c)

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
			for d in GameState.NEIGHBOR_DIRS:
				var t := c + d
				cells[t] = true
				# Marked if it gains: one of the same kind already next to it doesn't stack.
				if _grid.tiles.has(t) and bonus["targets"].has(_grid.tiles[t].card_id) \
						and not _has_neighbor(t, card.card_id):
					marks[t] = true
		for t: Vector2i in _grid.tiles:
			if all.get(_grid.tiles[t].card_id, {}).get("adjacentBonus", {}).get("targets", []).has(card.card_id):
				marks[t] = true
				for d in GameState.NEIGHBOR_DIRS:
					cells[t + d] = true
	_grid.set_effect_area(cells, marks)

# Whether a building card_id stands on one of the 8 cells around c.
func _has_neighbor(c: Vector2i, card_id: String) -> bool:
	return GameState.NEIGHBOR_DIRS.any(func(d: Vector2i) -> bool:
		return _grid.tiles.has(c + d) and _grid.tiles[c + d].card_id == card_id)

# A click on an explorable cell spends gold to reveal it; on an explored cell, it selects it
# (see _select_cell); anywhere else, it clears the selection.
func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if is_instance_valid(_hand._hand_card_dragging) or _hand.hand_card_hovered != null or _worker_card != null:
		return
	var c := _explore_cell()
	if c == Grid.NO_CELL:
		var at := _grid.cell_at(get_global_mouse_position())
		_select_cell(at)
		if at != Grid.NO_CELL and _grid.workers_at(at) > 0:
			_press_cell = at
			_press_pos = mb.position
		return
	if explore(c):
		get_viewport().set_input_as_handled()

# Spends gold to reveal explorable cell c (see Grid.can_explore). Returns whether it did (false
# if the gold doesn't cover _explore_cost).
func explore(c: Vector2i) -> bool:
	var cost := _explore_cost(c)
	if not _grid.can_explore(c) or GameState.gold < cost:
		return false
	GameState.gold -= cost
	$UI/GoldRow/GoldLabel.text = str(GameState.gold)
	_grid.explore(c)
	GameState.explored = _grid.explored_to_state()
	FloatText.spawn(_top_layer, _grid.cell_screen_center(c), -cost, false)
	return true

func _on_done_button_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	GameState.hand_cards.assign(_hand.hand_cards)
	# Slide non-unit cards off-screen and bring units up before switching scenes
	await _hand.set_filter(HandManager.battle_filter).finished
	GameState.town_view = _grid.get_view()  # the battlefield starts from this view
	GameState.swap_scene("res://battlefield.tscn")

# On entering the town: clears the forests whose chop is due (their gold counted up in the
# gold row and floating up from each), and marks the rest with their turns left.
func _finish_chops() -> void:
	var gold_before := GameState.gold
	var cleared := GameState.finish_chops()
	for c in cleared:
		_grid.remove_tree(c)
	_update_chops()
	if cleared.is_empty():
		return
	GameState.town_trees = _grid.trees_to_state()
	$UI/GoldRow.count_gold(gold_before, GameState.gold, 0.5)
	await get_tree().process_frame  # the grid's view is set by now
	for c in cleared:
		FloatText.spawn(_top_layer, _grid.cell_screen_center(c), GameState.CHOP_GOLD, false)

func _update_chops() -> void:
	var chops := {}
	for t in GameState.town_chops:
		var c := Vector2i(int(t["x"]), int(t["y"]))
		chops[c] = GameState.chop_turns_left(c)
	_grid.chops = chops

func _on_chop_requested(c: Vector2i) -> void:
	GameState.start_chop(c)
	_update_chops()

func quick_save() -> void:
	GameState.hand_cards.assign(_hand.hand_cards)
	GameState.save_game([], _hand.hand_cards, GameState.gold, GameState.science, "town")
