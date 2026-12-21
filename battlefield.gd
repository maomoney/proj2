extends Node2D

const ENEMIES := preload("res://enemies.gd")
# With an empty hand, releasing a unit this close to the bottom of the screen returns it.
const HAND_RETURN_ZONE := 60.0
const CARD_SCRIPT := preload("res://card.gd")
# Screen px the mouse must move with a player unit held before it's picked up and dragged;
# released before that, the press was just a click (which selects it).
const DRAG_THRESHOLD := 4.0

var _hand: HandManager
var _top_layer: CanvasLayer
@onready var _grid: BattleGrid = $BattleGrid
# Placed unit being dragged, and where it was grabbed relative to its position (grid-local).
var _dragged_unit: Unit = null
var _drag_grab := Vector2.ZERO
# Card shown in place of the dragged unit while it is over the hand.
var _drag_card: Node2D = null
# Running combat, or null during placement.
var _battle: Battle = null
# Stats of the hovered unit, else the selected one.
var _panel: UnitPanel = null
# Unit chosen by left click (any side, any phase), or null.
var _selected: Unit = null
# Player unit pressed during placement but not yet dragged, and the press's screen position.
var _press_unit: Unit = null
var _press_pos := Vector2.ZERO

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
	_panel = UnitPanel.new()
	_panel.grid = _grid
	$UI.add_child(_panel)
	$UI.move_child(_panel, $UI/SummaryBlocker.get_index())  # under the battle summary
	# Terrain and enemies are generated once per battle (each turn); a saved battle keeps them.
	var cells := BattleGrid.GRID_COLS * BattleGrid.GRID_ROWS
	if GameState.battle_enemies.is_empty() or GameState.battle_elevation.size() != cells:
		_grid.generate_elevation()
		GameState.battle_elevation = _grid.elevation.duplicate()
	else:
		_grid.set_elevation(GameState.battle_elevation)
	_grid.load_units(GameState.battle_units)
	if GameState.battle_enemies.is_empty():
		_grid.spawn_enemies(ENEMIES.get_enemies(GameState.turn))
		GameState.battle_enemies = _grid.units_to_state(true)
	else:
		_grid.load_units(GameState.battle_enemies, true)

func _process(_delta: float) -> void:
	_hand.process_drag()
	_update_press()
	_update_drag()
	_update_panel()

# A held player unit is picked up once the mouse moves far enough.
func _update_press() -> void:
	if _press_unit == null:
		return
	if _battle != null or not is_instance_valid(_press_unit) \
			or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_press_unit = null
	elif get_viewport().get_mouse_position().distance_to(_press_pos) > DRAG_THRESHOLD:
		_pick_up(_press_unit)
		_press_unit = null

func _update_drag() -> void:
	if _battle != null:
		return
	if _dragged_unit != null:
		_dragged_unit.position = _grid.to_local(get_global_mouse_position()) - _drag_grab
		var over_hand := _over_hand()
		# Same chrome fade as a hand card leaving the hand, in reverse: the card grows its
		# frame around the sprite over the hand, and fades back to the bare unit off it.
		_drag_card.set_chrome_visible(over_hand)
		_drag_card.strip_sprite_screen_scale = _grid.scale.x
		_drag_card.position = get_viewport().get_mouse_position() - _drag_card.drag_offset
		var card_shown: bool = _drag_card.chrome_alpha > 0.0
		_drag_card.visible = card_shown
		_dragged_unit.visible = not card_shown
		_grid.show_lines = true
		_grid.highlight_cell = BattleGrid.NO_CELL if over_hand else _unit_drop_cell(_dragged_unit)
		return
	var dragging := _hand._hand_card_dragging
	var is_dragging := is_instance_valid(dragging)
	_grid.show_lines = is_dragging
	_grid.highlight_cell = _drop_cell(dragging) if is_dragging else BattleGrid.NO_CELL
	if is_dragging:
		# Stripped sprite matches a placed Unit on screen (1:1 with the grid), following zoom.
		dragging.strip_sprite_screen_scale = _grid.scale.x

# The panel shows the selected unit, whose cell is outlined; a hovered unit's cell gets a
# faint outline. Dragging any unit (placed or from the hand) deselects and hides both; the
# hand's card preview, which sits in the panel's place, hides the panel.
func _update_panel() -> void:
	var dragging := _dragged_unit != null or is_instance_valid(_hand._hand_card_dragging)
	if dragging or (_selected != null and (not is_instance_valid(_selected) or not _selected.alive)):
		_selected = null
	_grid.selected_cell = _cell_of(_selected)
	var hovered: Unit = null
	if not dragging and not GameState.input_blocked and not _panel.has_mouse():
		hovered = _grid.unit_at(get_global_mouse_position())
	_grid.hover_cell = _cell_of(hovered)
	if dragging or GameState.input_blocked or is_instance_valid(_hand._preview_card):
		_panel.unit = null
	else:
		_panel.unit = _selected

# The cell a unit occupies (see Battle.cell_of during combat), or NO_CELL for none.
func _cell_of(u: Unit) -> Vector2i:
	if u == null:
		return BattleGrid.NO_CELL
	return _battle.cell_of(u) if _battle != null else u.cell

# Any left click deselects (except on the panel); one on a unit selects it again in
# _unhandled_input, which runs after the UI has had its chance at the click.
func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT \
			and not GameState.input_blocked and not _panel.has_mouse():
		_selected = null

# Left click selects a unit. During placement a player unit can also be left-dragged to
# another cell or back into the hand. Unhandled input, so the Done button and hand cards
# take clicks first.
func _unhandled_input(event: InputEvent) -> void:
	if GameState.input_blocked:
		return
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed and _dragged_unit == null and not is_instance_valid(_hand._hand_card_dragging):
		var unit := _grid.unit_at(get_global_mouse_position())
		if unit == null:
			return
		_selected = unit
		if _battle == null and not unit.enemy:
			_press_unit = unit
			_press_pos = mb.position
		get_viewport().set_input_as_handled()
	elif not mb.pressed and _dragged_unit != null:
		_drop_unit()
		get_viewport().set_input_as_handled()

# Lifts a placed player unit off its cell and starts dragging it.
func _pick_up(unit: Unit) -> void:
	if _grid.take_unit(unit.cell) != unit:
		return
	_dragged_unit = unit
	unit.lift = 0.0  # drawn right at the cursor while dragged; put_unit restores it on drop
	# Held by its cell center, where a stripped card centers its sprite, so the unit and
	# the fading card line up.
	_drag_grab = Vector2(BattleGrid.CELL_SIZE, BattleGrid.CELL_SIZE) / 2.0
	unit.z_index = 1  # above other units while dragged
	_drag_card = Node2D.new()
	_drag_card.set_script(CARD_SCRIPT)
	_drag_card.card_id = unit.card_id
	_drag_card.visible = false
	_top_layer.add_child(_drag_card)
	# Start stripped (bare sprite), with the cursor at the card's center.
	_drag_card.chrome_alpha = 0.0
	_drag_card.set_chrome_visible(false)
	_drag_card.drag_offset = _drag_card.scaled_size() / 2.0

# Released over the hand: back to a card. Over a free player cell: moves there.
# Anywhere else: back to the cell it came from.
func _drop_unit() -> void:
	var unit := _dragged_unit
	_dragged_unit = null
	unit.z_index = 0
	unit.visible = true
	var card_pos := _drag_card.position
	_drag_card.queue_free()
	_drag_card = null
	if _over_hand():
		_hand.add_card(unit.card_id)
		# Slide into the hand from where the dragged card was, not from below the screen.
		_hand.hand_nodes[-1].position = card_pos
		unit.queue_free()
	else:
		var c := _unit_drop_cell(unit)
		_grid.put_unit(unit, unit.cell if c == BattleGrid.NO_CELL else c)
	_grid.highlight_cell = BattleGrid.NO_CELL
	_grid.show_lines = false
	GameState.battle_units = _grid.units_to_state()
	GameState.hand_cards.assign(_hand.hand_cards)

# Free player-side cell under a dragged unit's cell center, or NO_CELL.
func _unit_drop_cell(unit: Unit) -> Vector2i:
	var center := unit.position + Vector2(BattleGrid.CELL_SIZE, BattleGrid.CELL_SIZE) / 2.0
	var c := _grid.cell_at(_grid.to_global(center))
	if c == BattleGrid.NO_CELL or _grid.has_unit(c) or not _grid.is_player_side(c):
		return BattleGrid.NO_CELL
	return c

# Cursor is over the hand (or the bottom of the screen when the hand is empty).
func _over_hand() -> bool:
	var zone_top := minf(_hand.hand_top_y(), get_viewport_rect().size.y - HAND_RETURN_ZONE)
	return get_viewport().get_mouse_position().y >= zone_top

# Hand drop handler: a unit card released over an empty cell is placed there.
func _on_card_dropped(card: Node2D) -> bool:
	_grid.highlight_cell = BattleGrid.NO_CELL
	if _battle != null:
		return false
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

# Done ends placement and starts combat.
func _on_done_button_pressed() -> void:
	if _battle != null:
		return
	$UI/DoneButton.disabled = true
	GameState.hand_cards.assign(_hand.hand_cards)
	# Slide the hand away: nothing can be placed during combat.
	_hand.set_filter(func(_id: String) -> bool: return false)
	_grid.show_lines = false
	_grid.show_enemy_side = false
	_grid.highlight_cell = BattleGrid.NO_CELL
	_battle = Battle.new()
	add_child(_battle)
	_battle.finished.connect(_on_battle_finished)
	_battle.start(_grid, _grid.units.values(), _grid.enemies.values())

func _on_battle_finished(victory: bool, player_left: int, enemy_left: int) -> void:
	var box := "UI/SummaryModal/MarginContainer/VBox/"
	(get_node(box + "ResultLabel") as Label).text = "Victory" if victory else "Defeat"
	(get_node(box + "UnitsLabel") as Label).text = "Units remaining: %d" % player_left
	(get_node(box + "EnemiesLabel") as Label).text = "Enemy units remaining: %d" % enemy_left
	$UI/SummaryBlocker.show()
	$UI/SummaryModal.show()
	GameState.input_blocked = true

# Next turn: every placed player unit, fallen or not, comes back on its cell
# (GameState.battle_units still holds the pre-combat placement). Enemies don't carry over:
# clearing them makes the next battle spawn a fresh set from get_enemies(turn).
func _on_return_to_shop_pressed() -> void:
	GameState.turn += 1
	GameState.battle_enemies.clear()
	GameState.battle_elevation.clear()
	GameState.input_blocked = false
	get_tree().change_scene_to_file("res://shop.tscn")
