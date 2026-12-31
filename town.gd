extends Node2D

const GRID_SCENE := preload("res://grid.tscn")
const GAME_FONT := preload("res://assets/game_font.tres")
# Exploring a cell costs this much Gold, wherever it is.
const EXPLORE_COST := 5
const COIN_TEX := preload("res://assets/icons/coin.png")
const FEATURE_FLOAT_RISE := 16.0  # px a found feature's reward floats above the explore cost's
const FEATURE_COUNT_T := 0.4       # seconds the gold row counts up a feature's gold, science
const TOOLTIP_OFFSET := Vector2(16, 16)
const LACK_COLOR := Color(0.9, 0.25, 0.25, 1)
# Ending a turn without combat (see _end_turn_without_combat): the gold row counts its yields
# up over PEACE_COUNT_T, their float texts rising from PEACE_TEXT_DROP below the labels, and
# the next shop opens PEACE_SETTLE_T later.
const PEACE_COUNT_T := 0.4
const PEACE_TEXT_DROP := 40.0
const PEACE_SETTLE_T := 1.0
# An offer (see _show_next_offer): its cards, OFFER_CARD_SCALE times hand size and OFFER_GAP
# apart, centered over a dimmed screen under a title ("Choose a unit (10 Food)"), each growing
# by OFFER_HOVER_GROW under the mouse; Skip under them.
const OFFER_LAYER := 12  # above the hand (10), below tooltips (15) and the menu (20)
const OFFER_DIM := Color(0.0, 0.0, 0.0, 0.55)
const OFFER_TITLE_SIZE := 24
const OFFER_CARD_SCALE := 1.5
const OFFER_HOVER_GROW := 1.08
const OFFER_GAP := 24.0
const OFFER_TITLE_GAP := 40.0  # px from the title's bottom to the cards' top
const OFFER_SKIP_GAP := 20.0   # px from the cards' bottom to Skip
const YIELD_GAIN_COLOR := Color(0.45, 0.9, 0.45, 1)
const YIELD_LOSS_COLOR := Color(0.95, 0.4, 0.4, 1)
const YIELD_ICON_SIZE := 16.0
const YIELD_ENTRY_GAP := 8.0  # px between one resource's "+ (icon) n" and the next
const RESOURCE_ICONS: Dictionary = preload("res://card.gd").RESOURCE_ICONS  # by card data key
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
# A deployed unit: its stats panel (when one is selected), the one pressed but not yet dragged
# (a click selects it), and the one being dragged to another cell.
var _unit_panel: UnitPanel
var _unit_press: Unit = null
var _dragged_unit: Unit = null
# The offer while it's open (see _show_next_offer): the resource it's for, its layer, and its
# cards with where each sits unhovered.
var _offer_resource := ""
var _offer: CanvasLayer = null
var _offer_cards: Array[Node2D] = []
var _offer_spots: Array[Vector2] = []
var _offer_upgrades: Array[String] = []  # an upgrade offer's upgrades (see _show_upgrade_offer)
var _offer_track := ""  # a track bonus offer's track (see _show_track_offer)
const UPGRADE_BOX_SIZE := Vector2(150, 80)
# The turn's start (its offers, see _show_next_offer) is done: the town is ready to play.
var _turn_started := false

# Background gradient, top to bottom (see GradientBackground): dawn sky over the valley.
const BG_TOP := Color(0.20, 0.30, 0.38)
const BG_BOTTOM := Color(0.44, 0.55, 0.50)

func _ready() -> void:
	GradientBackground.add_to(self, BG_TOP, BG_BOTTOM)
	_grid = GRID_SCENE.instantiate()
	_grid.explore_cost_fn = _explore_cost
	add_child(_grid)
	_top_layer = CanvasLayer.new()
	_top_layer.layer = 10
	add_child(_top_layer)

	_hand = HandManager.new()
	_hand.show_sell_value = false
	_hand.card_filter = HandManager.show_all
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
	GameState.place_features()  # once per run (and for saves from before features)
	_grid.load_features(GameState.town_features)
	_grid.load_units(GameState.battle_units)  # after the elevation: they stand on raised ground
	_build_explore_tooltip()
	$UI/DoneButton.grow_horizontal = Control.GROW_DIRECTION_BEGIN  # at the right edge: grow leftward
	_update_turn_ui()
	_start_turn.call_deferred()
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
	_cell_panel.harvest_requested.connect(_on_harvest_requested)
	$UI.add_child(_cell_panel)
	_unit_panel = UnitPanel.new()
	_unit_panel.allies_fn = _allies_around
	_unit_panel.below = $UI/GoldRow
	$UI.add_child(_unit_panel)

# Hand drop handler: a card released over an empty grid cell becomes a tile, if the stockpile
# covers its resource cost (spent); otherwise it flashes red and returns to the hand. A worker
# card released over a building with a free worker slot goes in it, and a unit card over
# explored ground is deployed there, on the same terms.
func _on_card_dropped(card: Node2D) -> bool:
	_grid.highlight_cell = Grid.NO_CELL
	var c := _drop_cell(card)
	if c == Grid.NO_CELL:
		return false
	return place_card(card, c)

# Puts hand card `card` on cell c (one _drop_cell allows): a unit deployed there, a worker into
# the building there, a building as a new tile, if the stockpile covers its resource cost (spent); otherwise it flashes red.
# Returns whether it was placed (the card has left the hand).
func place_card(card: Node2D, c: Vector2i) -> bool:
	if CardData.get_type(card.card_id) == "Unit":
		return _deploy(card, c)
	if CardData.get_type(card.card_id) == "Worker":
		if not _change_workers({c: 1}):
			_hand.flash_reject(card)
			return false
		_hand.remove_card(card)
		GameState.hand_cards.assign(_hand.hand_cards)
		return true
	var lacking := GameState.lacking_resources(card.card_id)
	if not lacking.is_empty():
		_hand.flash_reject(card)
		$UI/GoldRow.flash_resources(lacking)
		return false
	GameState.spend_resources(GameState.cost_of(card.card_id))
	_grid.place_tile(c, card.card_id)
	_hand.remove_card(card)
	GameState.tiles = _grid.tiles_to_state()
	return true

# Deploys unit card `card` from the hand on town cell c: onto its free battle cell nearest the
# card (see Grid.deploy_cell), where it stands when the battle comes, if the stockpile covers
# its resource cost (spent); otherwise it flashes red. Deployed units can be moved in town
# (see _update_unit_drag) and on the battlefield. Returns whether it was deployed (the card has
# left the hand).
func _deploy(card: Node2D, c: Vector2i) -> bool:
	var at := _grid.deploy_cell(c, _drop_point(card))
	if at == Grid.NO_CELL:
		return false
	var lacking := GameState.lacking_resources(card.card_id)
	if not lacking.is_empty():
		_hand.flash_reject(card)
		$UI/GoldRow.flash_resources(lacking)
		return false
	GameState.spend_resources(GameState.cost_of(card.card_id))
	GameState.battle_units.append({"x": at.x, "y": at.y, "card_id": card.card_id, "hold": 0.0})
	_grid.load_units(GameState.battle_units)
	_hand.remove_card(card)
	GameState.hand_cards.assign(_hand.hand_cards)
	_select_unit(_grid.units[at])
	return true

# Shows deployed unit u's stats, in place of any other selection.
func _select_unit(u: Unit) -> void:
	_grid.selected_cell = Grid.NO_CELL
	_panel.clear()
	_cell_panel.clear()
	_unit_panel.units = [u]

# Deployed units of the player's on the 8 battle cells around u (for its neighbor bonuses).
func _allies_around(u: Unit) -> Array[Unit]:
	var out: Array[Unit] = []
	for d: Vector2i in GameState.NEIGHBOR_DIRS:
		var o: Unit = _grid.units.get(u.cell + d)
		if o != null:
			out.append(o)
	return out

# A pressed deployed unit becomes a drag once the mouse moves DRAG_THRESHOLD; while dragged it
# follows the cursor (held by its center), the cell it would go to highlighted, and is put
# down on release (see _drop_unit). True while a unit is dragged.
func _update_unit_drag() -> bool:
	if _unit_press != null:
		if not is_instance_valid(_unit_press) or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_unit_press = null
		elif get_viewport().get_mouse_position().distance_to(_press_pos) > DRAG_THRESHOLD:
			_dragged_unit = _unit_press
			_unit_press = null
			_select_cell(Grid.NO_CELL)
	if _dragged_unit == null:
		return false
	var mouse := get_global_mouse_position()
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_drop_unit(mouse)
		return true
	var half := Vector2(BattleGrid.CELL_SIZE, BattleGrid.CELL_SIZE) / 2.0
	_dragged_unit.lift = 0.0  # drawn right at the cursor; _stand restores it
	_dragged_unit.z_index = 1
	_dragged_unit.position = _grid.to_local(mouse) - half
	var target := _unit_target(_dragged_unit, mouse)
	_grid.highlight_cell = BattleGrid.map_cell_of(target) if target != Grid.NO_CELL else Grid.NO_CELL
	_grid.show_lines = true
	return true

# Where deployed unit u dropped at global_pos goes: the battle cell under it if another unit
# stands there (they trade places), else the free one of that town cell nearest it (see
# Grid.deploy_cell); NO_CELL off explored dry ground.
func _unit_target(u: Unit, global_pos: Vector2) -> Vector2i:
	var m := _grid.cell_at(global_pos)
	if m == Grid.NO_CELL or not _grid.is_explored(m) or _grid.has_water(m):
		return Grid.NO_CELL
	var under := _grid.battle_cell_at(m, global_pos)
	if _grid.units.has(under):
		return under
	return _grid.deploy_cell(m, global_pos, u)

# Puts the dragged unit down where _unit_target says (back where it was if nowhere), trading
# places with a unit there, and selects it.
func _drop_unit(global_pos: Vector2) -> void:
	var u := _dragged_unit
	_dragged_unit = null
	var target := _unit_target(u, global_pos)
	var moves := {u: u.cell if target == Grid.NO_CELL else target}
	var other: Unit = _grid.units.get(target)
	if other != null and other != u:
		moves[other] = u.cell
	_grid.move_units(moves)
	GameState.battle_units = _grid.units_to_state()
	_grid.highlight_cell = Grid.NO_CELL
	_grid.show_lines = false
	_select_unit(u)

# Where a card points at the map: its sprite (centered on the cursor) once the card is
# stripped, else its center.
static func _drop_point(card: Node2D) -> Vector2:
	if card.is_chrome_visible():
		return card.global_position + card.card_size * card.scale / 2.0
	return card.to_global(card.drag_offset)

# Grid cell the card would go on, or Grid.NO_CELL if it can't be placed there: for a unit, a
# cell it can be deployed on (see Grid.deploy_cell); for a worker, a building with a free
# worker slot; for anything else, a cell it can be built on (explored, empty, dry, no tree,
# and its "placement", see Grid.can_build).
func _drop_cell(card: Node2D) -> Vector2i:
	var point := _drop_point(card)
	var c := _grid.cell_at(point)
	if c == Grid.NO_CELL:
		return Grid.NO_CELL
	if CardData.get_type(card.card_id) == "Unit":
		return c if _grid.deploy_cell(c, point) != Grid.NO_CELL else Grid.NO_CELL
	if CardData.get_type(card.card_id) == "Worker":
		return c if _grid.has_worker_slot(c) else Grid.NO_CELL
	return c if _grid.can_build(c, card.card_id) else Grid.NO_CELL

func _process(_delta: float) -> void:
	if _offer != null:
		_update_offer_hover()
		return
	_hand.process_drag()
	_update_press()
	_hand.external_drag = _worker_card != null or _dragged_unit != null
	if _update_unit_drag():
		_update_explore_tooltip(Grid.NO_CELL)
		_update_yield_tooltip({})
		return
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
		if CardData.get_type(dragging.card_id) in ["Worker", "Unit"]:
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

# Changes the workers in town by `changes` ({cell: +n or -n}), if the stockpile covers what the
# added workers cost (see GameState.workers_cost: spent, or refunded for workers taken out);
# otherwise flashes the resources that run short. Returns whether the change was made.
func _change_workers(changes: Dictionary) -> bool:
	var lacking := GameState.workers_lacking(changes)
	if not lacking.is_empty():
		$UI/GoldRow.flash_resources(lacking)
		return false
	GameState.spend_resources(GameState.workers_cost(changes))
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

# Released over the hand: the worker becomes a card again (its resource cost refunded). Over a
# building with a free slot: it moves there (free), which is then selected. Anywhere else: back
# to the building it came from.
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

# Gold cost to explore a cell: EXPLORE_COST, less the "exploreDiscount" of every
# building in town (e.g. Scout Camps), down to 0.
func _explore_cost(_c: Vector2i) -> int:
	return maxi(0, EXPLORE_COST - GameState.building_bonus("exploreDiscount"))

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
	_explore_cost_label = _tooltip_label(str(EXPLORE_COST), Color.WHITE)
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
	_explore_cost_label.add_theme_color_override("font_color", Color.WHITE if affordable else LACK_COLOR)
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
	_unit_panel.units = []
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
	# A deployed unit: selected, and dragged once the mouse moves (see _update_unit_drag).
	var u := _grid.unit_at(get_global_mouse_position())
	if u != null:
		_select_unit(u)
		_unit_press = u
		_press_pos = mb.position
		get_viewport().set_input_as_handled()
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

# Spends Gold to reveal explorable cell c (see Grid.can_explore). Returns whether it did; if
# the gold doesn't cover _explore_cost, the gold label flashes red.
func explore(c: Vector2i) -> bool:
	var cost := _explore_cost(c)
	if not _grid.can_explore(c):
		return false
	if GameState.gold < cost:
		$UI/GoldRow.flash_resources(["gold"] as Array[String])
		return false
	GameState.gold -= cost
	$UI/GoldRow/GoldLabel.text = str(GameState.gold)
	_grid.explore(c)
	GameState.explored = _grid.explored_to_state()
	if cost > 0:
		FloatText.spawn_parts(_top_layer, _grid.cell_screen_center(c), [["-", Color.WHITE],
			COIN_TEX, [str(cost), Color.WHITE]])
	if FeatureData.is_one_time(GameState.feature_at(c)):  # found: claimed at once
		_claim_feature.call_deferred(c)
	return true

# Claims the feature on c (see GameState.claim_feature): it leaves the map and its reward
# floats up from the cell (into the gold row, the stockpile). The reward may make an offer.
func _claim_feature(c: Vector2i) -> void:
	var gold_before := GameState.gold
	var science_before := GameState.science
	var reward := GameState.claim_feature(c)
	_grid.remove_feature(c)
	var parts := []
	for k: String in reward:
		parts.append_array([["+", Color.WHITE], RESOURCE_ICONS["coin" if k == "gold" else k], [str(reward[k]), Color.WHITE]])
	if not parts.is_empty():
		FloatText.spawn_parts(_top_layer, _grid.cell_screen_center(c) + Vector2(0, -FEATURE_FLOAT_RISE), parts)
	if GameState.gold != gold_before:
		$UI/GoldRow.count_gold(gold_before, GameState.gold, FEATURE_COUNT_T)
	if GameState.science != science_before:
		$UI/GoldRow.count_science(science_before, GameState.science, FEATURE_COUNT_T)
	if _grid.selected_cell == c:
		_select_cell(c)
	_show_next_offer()

# The cell panel's Harvest: an either-or feature with no building on it gives up its lasting
# bonus for its reward.
func _on_harvest_requested(c: Vector2i) -> void:
	if FeatureData.is_either_or(GameState.feature_at(c)) and not _grid.tiles.has(c):
		_claim_feature(c)

# On a combat turn the town's Done leads to the battlefield; on the turns between, it ends the
# turn here (see _end_turn_without_combat).
func _on_done_button_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	GameState.hand_cards.assign(_hand.hand_cards)
	if not GameState.is_combat_turn():
		await _end_turn_without_combat()
		return
	# Slide the hand off-screen before switching scenes (the battlefield shows none)
	await _hand.set_filter(HandManager.no_cards).finished
	GameState.town_view = _grid.get_view()  # the battlefield starts from this view
	GameState.swap_scene("res://battlefield.tscn")

# A turn without combat ends in town: its gold, science and resource yields and launch progress
# come in at once (float texts by their gold row labels and the launch bar), then, after
# PEACE_SETTLE_T, the next turn starts right here (the shop opens only after a battle; no scene
# change, so the map stays as it is), unless the launch is complete (the run is won).
func _end_turn_without_combat() -> void:
	GameState.input_blocked = true
	var row: Node = $UI/GoldRow
	for currency: String in GameState.CURRENCY_KEYS:
		var science := currency == "science"
		var have := GameState.science if science else GameState.gold
		var amount := maxi(GameState.turn_yield(currency), -maxi(have, 0))
		if amount == 0:
			continue
		FloatText.spawn(_top_layer, _label_float_pos(row.resource_label(currency)), amount, science)
		if science:
			row.count_science(GameState.science, GameState.science + amount, PEACE_COUNT_T)
			GameState.science += amount
		else:
			row.count_gold(GameState.gold, GameState.gold + amount, PEACE_COUNT_T)
			GameState.gold += amount
	var added := GameState.add_turn_resources()
	for r: String in added:
		FloatText.spawn_parts(_top_layer, _label_float_pos(row.resource_label(r)),
			[["+", Color.WHITE], row.resource_icon(r).texture, [str(added[r]), Color.WHITE]])
	var launch := GameState.launch_yield()
	if launch > 0:
		var bar: LaunchBar = row.launch_bar
		bar.count_to(GameState.launch_progress, GameState.launch_progress + launch, PEACE_COUNT_T)
		GameState.launch_progress += launch
	await get_tree().create_timer(PEACE_SETTLE_T).timeout
	GameState.input_blocked = false
	if GameState.launch_progress >= GameState.LAUNCH_GOAL:
		GameState.run_won = true
		GameState.delete_save()
		get_tree().change_scene_to_file("res://game_over.tscn")
		return
	_turn_started = false
	GameState.turn += 1
	_update_turn_ui()
	_leaving = false
	_start_turn()

# As a turn starts in town: the offers due open, one after another (see _show_next_offer).
func _start_turn() -> void:
	await get_tree().process_frame  # laid out, for the offer's placement
	_show_next_offer()
	_turn_started = true

# The offer due, if any (see GameState.pending_offer): its cards over the dimmed town, input
# elsewhere blocked until one is picked (it joins the hand, spending the resource) or Sell is
# pressed (the resource goes for Gold); then the next one due, if any.
func _show_next_offer() -> void:
	if _offer != null:
		return
	var r := GameState.pending_offer()
	if r == "":
		return
	if r.begins_with(GameState.TRACK_OFFER_PREFIX):
		_show_track_offer(r.trim_prefix(GameState.TRACK_OFFER_PREFIX))
		return
	if UpgradeData.PRICES.has(r):
		_show_upgrade_offer(r)
		return
	var ids := GameState.offer_cards(r)
	if ids.is_empty():
		GameState.skip_offer(r)
		_show_next_offer()
		return
	_offer_resource = r
	var price := GameState.offer_threshold(r)
	var kind: String = GameState.OFFERS[r]["kind"].to_lower()
	_show_card_offer(ids, [], "Choose a %s (%d %s)" % [kind, price, r.capitalize()],
		"Sell %d %s for %d Gold" % [price, r.capitalize(), price], sell_offer)

# Resource r's upgrade offer (see UpgradeData): its upgrades not owned yet as cards of their
# unit or building in an upgrade border (a click buys one), and Sell under them.
func _show_upgrade_offer(r: String) -> void:
	_offer_resource = r
	_offer_upgrades = GameState.upgrade_options(r)
	var ids: Array[String] = []
	for id in _offer_upgrades:
		ids.append(str(UpgradeData.UPGRADES[id]["card"]))
	var price := GameState.upgrade_price(r)
	var track: String = UpgradeData.TRACKS[UpgradeData.track_of(r)]["name"]
	_show_card_offer(ids, _offer_upgrades, "%s upgrade (%d %s)" % [track, price, r.capitalize()],
		"Sell %d %s for %d Gold" % [price, r.capitalize(), price], sell_offer)

# An offer of cards ids side by side (upgrades upgrade_ids of them, if given) over the dimmed
# town, titled title, with a button under them doing on_button.
func _show_card_offer(ids: Array[String], upgrade_ids: Array[String], title_text: String, button_text: String, on_button: Callable) -> void:
	GameState.input_blocked = true
	_offer = CanvasLayer.new()
	_offer.layer = OFFER_LAYER
	add_child(_offer)
	var dim := ColorRect.new()
	dim.color = OFFER_DIM
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_offer_input)
	_offer.add_child(dim)
	var view := get_viewport_rect().size
	var probe: Node2D = CARD_SCRIPT.new()
	var card_size: Vector2 = probe.card_size * OFFER_CARD_SCALE
	probe.free()
	var row_w := ids.size() * card_size.x + (ids.size() - 1) * OFFER_GAP
	var top := roundf((view.y - card_size.y) / 2.0)
	var title := _tooltip_label(title_text, Color.WHITE)
	title.add_theme_font_size_override("font_size", OFFER_TITLE_SIZE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size = Vector2(view.x, OFFER_TITLE_SIZE)
	title.position = Vector2(0.0, top - OFFER_TITLE_GAP - OFFER_TITLE_SIZE)
	_offer.add_child(title)
	for i in ids.size():
		var card: Node2D = CARD_SCRIPT.new()
		card.card_id = ids[i]
		if i < upgrade_ids.size():
			card.upgrade_id = upgrade_ids[i]
		card.scale = Vector2.ONE * OFFER_CARD_SCALE
		var spot := Vector2(roundf((view.x - row_w) / 2.0 + i * (card_size.x + OFFER_GAP)), top)
		card.position = spot
		_offer.add_child(card)
		_offer_cards.append(card)
		_offer_spots.append(spot)
	var button := Button.new()
	button.text = button_text
	button.add_theme_font_override("font", GAME_FONT)
	_offer.add_child(button)
	button.position = Vector2(roundf((view.x - button.get_combined_minimum_size().x) / 2.0), top + card_size.y + OFFER_SKIP_GAP)
	button.pressed.connect(on_button)

# Track t's next bonus (see UpgradeData.TRACK_BONUSES), due: a tan box (name over effect)
# that buys it when clicked, its price over it, and Later under it (asked again next turn).
func _show_track_offer(t: String) -> void:
	_offer_track = t
	var b := GameState.next_track_bonus(t)
	GameState.input_blocked = true
	_offer = CanvasLayer.new()
	_offer.layer = OFFER_LAYER
	add_child(_offer)
	var dim := ColorRect.new()
	dim.color = OFFER_DIM
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_offer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_offer.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", int(OFFER_SKIP_GAP))
	center.add_child(col)
	var price: Dictionary = b["price"]
	var parts: Array[String] = []
	for r: String in price:
		parts.append("%d %s" % [int(price[r]), r.capitalize()])
	var title := _tooltip_label("%s track bonus (%s)" % [UpgradeData.TRACKS[t]["name"], ", ".join(parts)], Color.WHITE)
	title.add_theme_font_size_override("font_size", OFFER_TITLE_SIZE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var box := _upgrade_box(b["name"], b["description"], buy_track_bonus.bind(t))
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(box)
	var later := Button.new()
	later.text = "Later"
	later.add_theme_font_override("font", GAME_FONT)
	later.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	later.pressed.connect(func() -> void:
		GameState.skip_offer(GameState.TRACK_OFFER_PREFIX + t)
		_close_offer()
		_show_next_offer())
	col.add_child(later)

# Buys track t's bonus from the open track offer; the units on the field take it at once.
func buy_track_bonus(t: String) -> void:
	if _offer_track != t:
		return
	GameState.buy_track_bonus(t)
	_grid.load_units(GameState.battle_units)
	_close_offer()
	_show_next_offer()

# A track bonus in its offer: its name over its effect, lit under the mouse; a click does on_click.
func _upgrade_box(name: String, description: String, on_click: Callable) -> PanelContainer:
	var box := PanelContainer.new()
	box.custom_minimum_size = UPGRADE_BOX_SIZE
	box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var normal := PolicyPicker._style(StatsPanel.BG_COLOR, 1)
	var hover := PolicyPicker._style(PolicyPicker.HOVER_BG, 2)
	box.add_theme_stylebox_override("panel", normal)
	box.mouse_entered.connect(func() -> void: box.add_theme_stylebox_override("panel", hover))
	box.mouse_exited.connect(func() -> void: box.add_theme_stylebox_override("panel", normal))
	box.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			on_click.call())
	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 8)
	box.add_child(inner)
	inner.add_child(PolicyPicker._label(name, StatsPanel.TITLE_FONT_SIZE, StatsPanel.TEXT_COLOR, StatsPanel.TITLE_FONT, true))
	var desc := PolicyPicker._label(description, StatsPanel.FONT_SIZE, StatsPanel.TEXT_COLOR, StatsPanel.FONT, true)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	inner.add_child(desc)
	return box

# Buys upgrade id from the open upgrade offer; the units on the field take it at once.
func buy_upgrade(id: String) -> void:
	if not _offer_upgrades.has(id):
		return
	GameState.buy_upgrade(id)
	_grid.load_units(GameState.battle_units)
	_close_offer()
	_show_next_offer()

# The offered card under screen point p, or null.
func _offer_card_at(p: Vector2) -> Node2D:
	for card in _offer_cards:
		if Rect2(card.position, card.card_size * card.scale).has_point(p):
			return card
	return null

func _on_offer_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		var card := _offer_card_at(mb.position)
		if card != null and card.upgrade_id != "":
			buy_upgrade(card.upgrade_id)
		elif card != null:
			take_offer(card.card_id)

# The offered card under the mouse grows a little, about its center.
func _update_offer_hover() -> void:
	var hovered := _offer_card_at(get_viewport().get_mouse_position())
	for i in _offer_cards.size():
		var card := _offer_cards[i]
		var grow := OFFER_HOVER_GROW if card == hovered else 1.0
		var base: Vector2 = card.card_size * OFFER_CARD_SCALE
		card.scale = Vector2.ONE * OFFER_CARD_SCALE * grow
		card.position = (_offer_spots[i] - base * (grow - 1.0) / 2.0).round()
		card.z_index = 1 if card == hovered else 0

# Takes offered card id into the hand (from where its card was), spending the offer's
# resource, then shows the next offer due.
func take_offer(id: String) -> void:
	for card in _offer_cards:
		if card.card_id == id:
			_hand.add_cards([id] as Array[String], card.position)
			GameState.hand_cards.assign(_hand.hand_cards)
			GameState.take_offer(_offer_resource)
			break
	_close_offer()
	_show_next_offer()

# Sells the open offer: its resource goes for as much Gold (see GameState.sell_offer), counted
# up on the gold row; then the next offer due (the same one again, if enough is left).
func sell_offer() -> void:
	var before := GameState.gold
	var amount := GameState.sell_offer(_offer_resource)
	var label: Label = $UI/GoldRow/GoldLabel
	FloatText.spawn_parts(_top_layer, _label_float_pos(label), [["+", Color.WHITE], COIN_TEX, [str(amount), Color.WHITE]])
	$UI/GoldRow.count_gold(before, GameState.gold, FEATURE_COUNT_T)
	_close_offer()
	_show_next_offer()

func _close_offer() -> void:
	_offer_resource = ""
	_offer_track = ""
	_offer_upgrades.clear()
	_offer.queue_free()
	_offer = null
	_offer_cards.clear()
	_offer_spots.clear()
	GameState.input_blocked = false

# The turn label, and Done's text, which says where it leads: to the battlefield, or on to the
# next turn.
func _update_turn_ui() -> void:
	$UI/TurnLabel.refresh()
	$UI/DoneButton.text = "Battle!" if GameState.is_combat_turn() else "End Turn"

# Where a float text for a gold row label starts: PEACE_TEXT_DROP below its center.
func _label_float_pos(label: Control) -> Vector2:
	return label.get_global_rect().get_center() + Vector2(0, PEACE_TEXT_DROP)

# Chops down the forest on c at once: CHOP_LUMBER floats up from it into the stockpile, and
# the cell, now open ground, is selected again to show what can be built there.
func _on_chop_requested(c: Vector2i) -> void:
	if not _grid.has_tree(c):
		return
	GameState.chop(c)
	_grid.remove_tree(c)
	FloatText.spawn_parts(_top_layer, _grid.cell_screen_center(c), [["+", Color.WHITE],
		RESOURCE_ICONS["lumber"], [str(GameState.chop_lumber()), Color.WHITE]])
	_select_cell(c)
	_show_next_offer()  # the Lumber may have reached a building offer

func quick_save() -> void:
	GameState.hand_cards.assign(_hand.hand_cards)
	GameState.save_game([], _hand.hand_cards, GameState.gold, GameState.science, "town")
