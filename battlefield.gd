extends Node2D

const ENEMIES := preload("res://enemies.gd")
# With an empty hand, releasing a unit this close to the bottom of the screen returns it.
const HAND_RETURN_ZONE := 60.0
const CARD_SCRIPT := preload("res://card.gd")
const GRID_SCENE := preload("res://grid.tscn")
# Screen px the mouse must move with the button held before a press becomes a drag: of the
# pressed unit(s), or of a selection box from empty ground. Released before that, the press
# was just a click.
const DRAG_THRESHOLD := 4.0
const BOX_FILL := Color(1.0, 1.0, 1.0, 0.1)
const BOX_LINE := Color.WHITE
# After combat, surplus resources sell one at a time, each with a float text rising toward its
# gold row label from this far below it, before the summary opens.
const SELL_INTERVAL := 0.5
const SELL_COUNT_T := 0.4  # seconds a sold resource counts down to 0 (and gold up) on the gold row
const SELL_TEXT_DROP := 40.0
const LOOT_TEXT_STEP := 10.0  # grid px between the float texts of one loot's parts
const SUMMARY_FONT := preload("res://assets/game_font.tres")
const SUMMARY_ICON_SIZE := 16.0
const SUMMARY_GOLD_COLOR := Color(0.949, 0.761, 0.051, 1)
const SUMMARY_DIM_COLOR := Color(0.65, 0.65, 0.65)
const COIN_TEX := preload("res://assets/icons/coin.png")
const HP_TEX := preload("res://assets/icons/hp16.png")
const ROCKET_TEX := preload("res://assets/icons/rocket.png")
const LAUNCH_COLOR := LaunchBar.FILL_COLOR
const HP_COLOR := Color(0.95, 0.35, 0.35, 1)
const SUMMARY_COLUMN_GAP := 24  # px between the summary's two columns
const SUMMARY_ROW_GAP := 0      # px between rows in a summary column
const SUMMARY_SECTION_GAP := 6  # px above each section heading but a column's first

var _hand: HandManager
var _top_layer: CanvasLayer
@onready var _grid: BattleGrid = $BattleGrid
# Placed player units being dragged, the grabbed one first; the rest keep their offsets from
# it (unit.cell stays the cell each came from until it's put down). Empty when not dragging.
var _dragged: Array[Unit] = []
# Where the grabbed unit is held, relative to its position (grid-local).
var _drag_grab := Vector2.ZERO
# Card shown in place of the dragged units while they are over the hand (the grabbed one's),
# its "xN" badge (Card.stack_count) counting them when there are several.
var _drag_card: Node2D = null
# Running combat, or null during placement.
var _battle: Battle = null
# Gold and science when combat started. A save during or after combat reloads to before it
# (the placement and enemies are saved as they were), so it keeps these rather than what
# looting, loot returned, the turn's yields and sales have made of them since.
var _gold_at_start := 0
var _science_at_start := 0
var _hp_at_start := 0
var _enemies_at_start := 0
var _launch_at_start := 0
# The finished combat's tallies for GameState.run_stats, added once its summary is closed (so a
# save during the summary, which goes back to the combat's start, doesn't count it twice).
var _result_stats := {}
var _settling := false     # the summary's yields and sales are still counting in (see _on_battle_finished)
var _skip_settle := false  # Continue was pressed meanwhile: finish at once, then go on
# Shows the selection: one unit's stats, or several units' names.
var _panel: UnitPanel = null
# Shows the selected map cell (empty ground or a building) while no unit is selected.
var _cell_panel: BattleCellPanel = null
# The cell chosen by a left click on ground with no unit, or NO_CELL. A unit on the cell
# takes the click instead.
var _selected_cell := BattleGrid.NO_CELL
# Units chosen by left click (one, any side) or selection box (player units), any phase.
var _selection: Array[Unit] = []
# The selection when the current left press began (the press itself clears it, see _input).
var _selection_at_press: Array[Unit] = []
# Player unit pressed during placement but not yet dragged, and the press's screen position.
var _press_unit: Unit = null
var _press_pos := Vector2.ZERO
# Press on empty ground: becomes a selection box once the mouse moves (screen coordinates).
var _box_pressed := false
var _box_active := false
var _box_start := Vector2.ZERO
var _box: Control = null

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
	_panel.below = $UI/GoldRow
	_panel.hold_changed.connect(_on_hold_changed)
	$UI.add_child(_panel)
	$UI.move_child(_panel, $UI/SummaryBlocker.get_index())  # under the battle summary
	_cell_panel = BattleCellPanel.new()
	_cell_panel.grid = _grid
	_cell_panel.town_grid = _offscreen_town_grid()
	_cell_panel.below = $UI/GoldRow
	$UI.add_child(_cell_panel)
	$UI.move_child(_cell_panel, $UI/SummaryBlocker.get_index())
	_box = Control.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.visible = false
	_box.draw.connect(_draw_box)
	$UI.add_child(_box)
	$UI.move_child(_box, $UI/SummaryBlocker.get_index())
	# The battlefield is the town map as it stands. Enemies are spawned once per battle
	# (each turn); a saved battle keeps them.
	_grid.set_map(GameState.town_elevation, GameState.town_water, GameState.town_trees,
			GameState.tiles, GameState.explored)
	_grid.load_units(GameState.battle_units)
	# Placements saved before the battlefield followed the town map may stand off the player
	# side.
	if _grid.move_units_to_player_side():
		GameState.battle_units = _grid.units_to_state()
	if GameState.battle_enemies.is_empty():
		# Seeded for the run and turn: the same army, on the same cells, however often it's
		# reloaded before it's saved.
		var rng := GameState.roll_rng(["enemies", GameState.turn])
		_grid.spawn_enemies(ENEMIES.get_enemies(GameState.turn, rng), rng)
		GameState.battle_enemies = _grid.units_to_state(true)
	else:
		_grid.load_units(GameState.battle_enemies, true)
	# Coming from the town: start from its view, so the map doesn't jump.
	if not GameState.town_view.is_empty():
		_grid.set_view(GameState.town_view)
		GameState.town_view = {}
	_pan_to_enemies()

# Pans the view to the enemies' center of mass (on their raised ground), zooming to the
# default zoom on the way.
func _pan_to_enemies() -> void:
	if _grid.enemies.is_empty():
		return
	var sum := Vector2.ZERO
	for u: Unit in _grid.enemies.values():
		sum += u.center() - Vector2(0.0, u.lift)
	_grid.pan_to(sum / _grid.enemies.size())

func _process(_delta: float) -> void:
	_hand.process_drag()
	_update_press()
	_update_box()
	_update_drag()
	_update_panel()

# A held player unit is picked up (with the rest of the selection, if it's part of it) once
# the mouse moves far enough. Released before that, it's a click: just that unit is selected.
func _update_press() -> void:
	if _press_unit == null:
		return
	if _battle != null or not is_instance_valid(_press_unit):
		_press_unit = null
	elif not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_selection = [_press_unit]
		_press_unit = null
	elif get_viewport().get_mouse_position().distance_to(_press_pos) > DRAG_THRESHOLD:
		var group: Array[Unit] = [_press_unit]
		for u in _selection:
			if u != _press_unit and not u.enemy:
				group.append(u)
		_pick_up(group)
		_press_unit = null

# A press on empty ground draws a selection box once the mouse moves; releasing it selects
# the player units inside. Released before that, it's a click: the map cell is selected.
func _update_box() -> void:
	if not _box_pressed:
		return
	var m := get_viewport().get_mouse_position()
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or GameState.input_blocked:
		if _box_active and not GameState.input_blocked:
			_selection = _units_in(_box_rect(m))
		elif not GameState.input_blocked:
			var c := _grid.cell_at(_grid.get_global_mouse_position())
			if _grid.is_drawn(c):
				_selected_cell = c
		_box_pressed = false
		_box_active = false
		_box.hide()
		return
	if not _box_active and m.distance_to(_box_start) > DRAG_THRESHOLD:
		_box_active = true
		_box.show()
	if _box_active:
		var r := _box_rect(m)
		_box.position = r.position
		_box.size = r.size
		_box.queue_redraw()

func _box_rect(mouse: Vector2) -> Rect2:
	return Rect2(_box_start, mouse - _box_start).abs()

func _draw_box() -> void:
	var r := Rect2(Vector2.ZERO, _box.size)
	_box.draw_rect(r, BOX_FILL)
	_box.draw_rect(r.grow(-0.5), BOX_LINE, false, 1.0)

# Living player units whose ground square's center (as drawn) is inside a screen rect.
func _units_in(rect: Rect2) -> Array[Unit]:
	var out: Array[Unit] = []
	var xf := _grid.get_global_transform_with_canvas()
	for u: Unit in _grid.units.values():
		if is_instance_valid(u) and u.alive and rect.has_point(xf * (u.center() - Vector2(0.0, u.lift))):
			out.append(u)
	return out

func _update_drag() -> void:
	_hand.external_drag = not _dragged.is_empty()
	if _battle != null:
		return
	if not _dragged.is_empty():
		var lead := _dragged[0]
		var at := _grid.to_local(get_global_mouse_position()) - _drag_grab
		for u in _dragged:
			u.position = at + Vector2(u.cell - lead.cell) * BattleGrid.CELL_SIZE
		var over_hand := _over_hand()
		# Same chrome fade as a hand card leaving the hand, in reverse: the card grows its
		# frame around the sprite over the hand, and fades back to the bare unit off it.
		_drag_card.set_chrome_visible(over_hand)
		_drag_card.strip_sprite_screen_scale = _grid.scale.x
		_drag_card.position = get_viewport().get_mouse_position() - _drag_card.drag_offset
		var card_shown: bool = _drag_card.chrome_alpha > 0.0
		_drag_card.visible = card_shown
		for u in _dragged:
			u.visible = not card_shown
		_grid.show_lines = true
		_grid.highlight_cells = _no_cells() if over_hand else _drop_cells(_dragged)
		return
	var dragging := _hand._hand_card_dragging
	var is_dragging := is_instance_valid(dragging)
	_grid.show_lines = is_dragging
	var c := _drop_cell(dragging) if is_dragging else BattleGrid.NO_CELL
	var cells := _no_cells()
	if c != BattleGrid.NO_CELL:
		cells.append(c)
	_grid.highlight_cells = cells
	if is_dragging:
		# Stripped sprite matches a placed Unit on screen (1:1 with the grid), following zoom.
		dragging.strip_sprite_screen_scale = _grid.scale.x

# The panel shows the selection, whose cells are outlined; a hovered unit's cell gets a
# faint outline. Dragging any unit (placed or from the hand) deselects and hides both; the
# hand's card preview, which sits in the panel's place, hides the panel.
func _update_panel() -> void:
	var dragging := not _dragged.is_empty() or is_instance_valid(_hand._hand_card_dragging)
	var kept: Array[Unit] = []
	if not dragging:
		for u in _selection:
			if is_instance_valid(u) and u.alive:
				kept.append(u)
	_selection = kept
	var cells: Array[Vector2i] = []
	for u in _selection:
		cells.append(_cell_of(u))
	_grid.selected_cells = cells
	# A cell is shown only while no unit is (a unit selected later replaces it).
	if dragging or not _selection.is_empty():
		_selected_cell = BattleGrid.NO_CELL
	_grid.selected_cell = _selected_cell
	var hidden := dragging or GameState.input_blocked or is_instance_valid(_hand._preview_card)
	if hidden or _selected_cell == BattleGrid.NO_CELL:
		_cell_panel.clear()
	else:
		_cell_panel.show_cell(_selected_cell)
	var hovered: Unit = null
	if not dragging and not _box_active and not GameState.input_blocked and not _panel.has_mouse() \
			and not _cell_panel.has_mouse():
		hovered = _grid.unit_at(get_global_mouse_position())
	_grid.hover_cell = _cell_of(hovered)
	if dragging or GameState.input_blocked or is_instance_valid(_hand._preview_card):
		var none: Array[Unit] = []
		_panel.units = none
	else:
		_panel.units = _selection
	# Hold position is set before combat, for player units only.
	_panel.hold_editable = _battle == null and _selection.all(func(u: Unit) -> bool: return not u.enemy)

# A hidden, idle town map (Grid) holding the town's terrain, for the cell panel to draw a map
# cell as the town does (Grid.draw_cell_alone).
func _offscreen_town_grid() -> Grid:
	var grid: Grid = GRID_SCENE.instantiate()
	grid.visible = false
	grid.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(grid)
	grid.set_elevation(GameState.town_elevation)
	grid.load_water(GameState.town_water)
	return grid

# The panel's slider changed the selection's hold time: keep it with the placement.
func _on_hold_changed() -> void:
	GameState.battle_units = _grid.units_to_state()

static func _no_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	return out

# The cell a unit occupies (see Battle.cell_of during combat), or NO_CELL for none.
func _cell_of(u: Unit) -> Vector2i:
	if u == null:
		return BattleGrid.NO_CELL
	return _battle.cell_of(u) if _battle != null else u.cell

# Any left click deselects units and cells (except on a panel); one on a unit selects again in
# _unhandled_input, which runs after the UI has had its chance at the click.
func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT \
			and not GameState.input_blocked and not _panel.has_mouse() and not _cell_panel.has_mouse():
		_selection_at_press = _selection
		_selection = []
		_selected_cell = BattleGrid.NO_CELL

# Left click selects a unit; left-dragging from empty ground box-selects player units.
# During placement a player unit can also be left-dragged, together with the rest of the
# selection if it's part of it, to other cells or back into the hand. Unhandled input, so
# the Done button and hand cards take clicks first.
func _unhandled_input(event: InputEvent) -> void:
	if GameState.input_blocked:
		return
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed and _dragged.is_empty() and not is_instance_valid(_hand._hand_card_dragging):
		var unit := _grid.unit_at(get_global_mouse_position())
		if unit == null:
			_box_pressed = true
			_box_start = mb.position
		else:
			# Pressing a unit of the selection keeps it, so it can be dragged as a group.
			if unit in _selection_at_press:
				_selection = _selection_at_press
			else:
				_selection = [unit]
			if _battle == null and not unit.enemy:
				_press_unit = unit
				_press_pos = mb.position
		get_viewport().set_input_as_handled()
	elif not mb.pressed and not _dragged.is_empty():
		_drop_units()
		get_viewport().set_input_as_handled()

# Lifts placed player units off their cells and starts dragging them, held by the first.
func _pick_up(group: Array[Unit]) -> void:
	for u in group:
		if _grid.take_unit(u.cell) != u:
			continue
		_dragged.append(u)
		u.lift = 0.0  # drawn right at the cursor while dragged; put_unit restores it on drop
		u.z_index = 1  # above other units while dragged
	if _dragged.is_empty():
		return
	# Held by its cell center, where a stripped card centers its sprite, so the unit and
	# the fading card line up.
	_drag_grab = Vector2(BattleGrid.CELL_SIZE, BattleGrid.CELL_SIZE) / 2.0
	_drag_card = Node2D.new()
	_drag_card.set_script(CARD_SCRIPT)
	_drag_card.card_id = _dragged[0].card_id
	_drag_card.visible = false
	_top_layer.add_child(_drag_card)
	# Start stripped (bare sprite), with the cursor at the card's center.
	_drag_card.chrome_alpha = 0.0
	_drag_card.set_chrome_visible(false)
	_drag_card.drag_offset = _drag_card.scaled_size() / 2.0
	_drag_card.stack_count = _dragged.size()

# Released over the hand: each unit back to a card. Where every unit lands on a player cell
# that's free or holds another player unit: they move there, the units they land on swapping
# into the cells they left (see _swaps). Anywhere else: back to the cells they came from.
# Units put down on the field end up selected (the whole group, for a multi-drag).
func _drop_units() -> void:
	var units := _dragged
	_dragged = []
	var card_pos := _drag_card.position
	_drag_card.queue_free()
	_drag_card = null
	if _over_hand():
		# Into the hand from where the dragged card was, not from below the screen: one card
		# per kind, badged with how many, joining its stack on arrival.
		var ids: Array[String] = []
		for u in units:
			ids.append(u.card_id)
			u.queue_free()
		_hand.add_cards(ids, card_pos)
	else:
		var cells := _drop_cells(units)
		var swaps := _swaps(units, cells)
		for other: Unit in swaps:
			_grid.take_unit(other.cell)
		for i in units.size():
			var u := units[i]
			u.z_index = 0
			u.visible = true
			_grid.put_unit(u, cells[i] if not cells.is_empty() else u.cell)
		for other: Unit in swaps:
			_grid.put_unit(other, swaps[other])
		_selection = units
	_grid.highlight_cells = _no_cells()
	_grid.show_lines = false
	GameState.battle_units = _grid.units_to_state()
	GameState.hand_cards.assign(_hand.hand_cards)

# Cells dragged units would land on (in order): the cell under the first one's center, and
# the others at their original offsets from it. Empty unless all are player cells, each free
# or held by a player unit (which swaps out of the way, see _swaps).
func _drop_cells(units: Array[Unit]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var lead := units[0]
	var center := lead.position + Vector2(BattleGrid.CELL_SIZE, BattleGrid.CELL_SIZE) / 2.0
	var anchor := _grid.cell_at(_grid.to_global(center))
	if anchor == BattleGrid.NO_CELL:
		return out
	for u in units:
		var c := anchor + u.cell - lead.cell
		var swappable := _grid.units.has(c) and _grid.is_passable(c)
		if not (_grid.is_free(c) or swappable) or not _grid.is_player_side(c):
			out.clear()
			return out
		out.append(c)
	return out

# Player units in the way of dragged units landing on cells (see _drop_cells), each with the
# cell it swaps to: one the dragged units left. A unit in the way of dragged unit i goes to
# i's old cell, or, if another dragged unit lands there, on back along the drag (against its
# offset) to the first left cell nobody lands on. For a single unit: a plain swap.
func _swaps(units: Array[Unit], cells: Array[Vector2i]) -> Dictionary:
	var out := {}
	if cells.is_empty():
		return out
	var offset := cells[0] - units[0].cell
	if offset == Vector2i.ZERO:
		return out
	var landing := {}
	for c in cells:
		landing[c] = true
	for c in cells:
		var other: Unit = _grid.units.get(c)
		if other == null:
			continue
		var dest := c - offset
		while landing.has(dest):
			dest -= offset
		out[other] = dest
	return out

# Cursor is over the hand (or the bottom of the screen when the hand is empty).
func _over_hand() -> bool:
	var zone_top := minf(_hand.hand_top_y(), get_viewport_rect().size.y - HAND_RETURN_ZONE)
	return get_viewport().get_mouse_position().y >= zone_top

# Hand drop handler: a unit card released over an empty cell is placed there, and selected, if the
# town's resources cover its upkeep; otherwise it flashes red and returns to the hand.
func _on_card_dropped(card: Node2D) -> bool:
	_grid.highlight_cells = _no_cells()
	if _battle != null:
		return false
	var c := _drop_cell(card)
	if c == BattleGrid.NO_CELL:
		return false
	return place_card(card, c)

# Places unit card `card` from the hand on cell c (an empty player-side cell, see _drop_cell),
# and selects it, if the town's resources cover its upkeep; otherwise it flashes red. Returns
# whether it was placed (the card has left the hand).
func place_card(card: Node2D, c: Vector2i) -> bool:
	var lacking := GameState.lacking_resources(card.card_id)
	if not lacking.is_empty():
		_hand.flash_reject(card)
		$UI/GoldRow.flash_resources(lacking)
		return false
	_grid.place_unit(c, card.card_id)
	_selection = [_grid.units[c]]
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
	if c == BattleGrid.NO_CELL or not _grid.is_free(c) or not _grid.is_player_side(c):
		return BattleGrid.NO_CELL
	return c

func quick_save() -> void:
	GameState.hand_cards.assign(_hand.hand_cards)
	var gold := _gold_at_start if _battle != null else GameState.gold
	var science := _science_at_start if _battle != null else GameState.science
	var hp := _hp_at_start if _battle != null else GameState.hp
	var launch := _launch_at_start if _battle != null else GameState.launch_progress
	GameState.save_game([], _hand.hand_cards, gold, science, "battlefield", hp, launch)

# Done ends placement and starts combat.
func _on_done_button_pressed() -> void:
	if _battle != null:
		return
	$UI/DoneButton.disabled = true
	_gold_at_start = GameState.gold
	_science_at_start = GameState.science
	_hp_at_start = GameState.hp
	_enemies_at_start = _grid.enemies.size()
	_launch_at_start = GameState.launch_progress
	GameState.hand_cards.assign(_hand.hand_cards)
	# Slide the hand away: nothing can be placed during combat.
	_hand.set_filter(func(_id: String) -> bool: return false)
	_grid.show_lines = false
	_grid.show_enemy_side = false
	_grid.highlight_cells = _no_cells()
	_battle = Battle.new()
	add_child(_battle)
	_battle.finished.connect(_on_battle_finished)
	GameState.resources_looted = {}
	_battle.looted.connect(_on_looted.bind(-1))
	_battle.loot_returned.connect(_on_looted.bind(1))
	_battle.start(_grid, _grid.units.values(), _grid.enemies.values())

# Loot an enemy took (sign -1) or gave back on dying (sign 1), by key: gold and science taken
# from or returned to the player's at once, resources to this turn's (GameState.resources_looted,
# which the gold row shows), each with a float text over the unit, stacked upward.
func _on_looted(u: Unit, amounts: Dictionary, sign_: int) -> void:
	var row: Node = $UI/GoldRow
	var i := 0
	for k: String in amounts:
		var amount: int = sign_ * int(amounts[k])
		if k == "gold":
			row.count_gold(GameState.gold, GameState.gold + amount, SELL_COUNT_T)
			GameState.gold += amount
		elif k == "science":
			row.count_science(GameState.science, GameState.science + amount, SELL_COUNT_T)
			GameState.science += amount
		else:
			GameState.resources_looted[k] = int(GameState.resources_looted.get(k, 0)) - amount
		_grid.add_effect(DamageText.create_loot(u.damage_text_pos() - Vector2(0.0, i * LOOT_TEXT_STEP), k, amount))
		i += 1

func _on_battle_finished(victory: bool, player_left: int, enemy_left: int) -> void:
	$UI/SummaryBlocker.show()
	GameState.input_blocked = true
	var box := "UI/SummaryModal/MarginContainer/VBox/"
	var result := "Draw" if player_left == 0 and enemy_left == 0 else ("Battle Won" if victory else "Battle Lost")
	(get_node(box + "ResultLabel") as Label).text = result
	var outcome := "draws" if result == "Draw" else ("wins" if victory else "losses")
	_result_stats = {outcome: 1,
		"enemies_defeated": maxi(_enemies_at_start - enemy_left - _battle.escaped, 0)}
	var hp_lost := GameState.hp_loss(victory, enemy_left)
	var sales := GameState.surplus_sales()
	_fill_summary(player_left, enemy_left, hp_lost, sales)
	# The summary opens first, then the turn's gold and science yields come in and the surplus
	# sells. Continue pressed meanwhile skips the rest of that (it all still settles at once)
	# and goes on.
	_settling = true
	_skip_settle = false
	$UI/SummaryModal.show()
	await _lose_hp(hp_lost)
	await _collect_turn_yields()
	await _add_launch_progress()
	await _sell_surplus(sales)
	_settling = false
	if _skip_settle:
		_on_return_to_shop_pressed()

# Waits t seconds of the summary's settling, or not at all once Continue skips it.
func _settle_pause(t: float) -> void:
	while t > 0.0 and not _skip_settle:
		await get_tree().process_frame
		t -= get_process_delta_time()

# Takes the HP a defeat costs, counting down on the gold row with a float text.
func _lose_hp(amount: int) -> void:
	if amount <= 0:
		return
	var row: Node = $UI/GoldRow
	var label: Label = row.resource_label("hp")
	var pos := label.get_global_rect().get_center() + Vector2(0, SELL_TEXT_DROP)
	FloatText.spawn_parts(_top_layer, pos, [["-", HP_COLOR], HP_TEX, [str(amount), HP_COLOR]])
	row.count_hp(GameState.hp, GameState.hp - amount, SELL_COUNT_T)
	GameState.hp -= amount
	await _settle_pause(SELL_INTERVAL)

# Adds this turn's launch progress, counting up on the launch bar with a float text by it.
func _add_launch_progress() -> void:
	var amount := GameState.launch_yield()
	if amount <= 0:
		return
	var bar: LaunchBar = $UI/GoldRow.launch_bar
	var pos := bar.rocket_screen_center() + Vector2(-FloatText.FLOAT_ICON_SIZE, 0.0)
	FloatText.spawn_parts(_top_layer, pos, [["+", LAUNCH_COLOR], ROCKET_TEX, [str(amount), LAUNCH_COLOR]])
	bar.count_to(GameState.launch_progress, GameState.launch_progress + amount, SELL_COUNT_T)
	GameState.launch_progress += amount
	await _settle_pause(SELL_INTERVAL)

# Adds this turn's gold and science yields, each counting up on the gold row with a float text.
# A negative yield (upkeep over yield) takes at most what the player has: neither goes below 0.
func _collect_turn_yields() -> void:
	var row: Node = $UI/GoldRow
	for currency: String in GameState.CURRENCY_KEYS:
		var have := GameState.science if currency == "science" else GameState.gold
		var amount := maxi(GameState.turn_yield(currency), -maxi(have, 0))
		if amount == 0:
			continue
		var label: Label = row.resource_label(currency)
		var pos := label.get_global_rect().get_center() + Vector2(0, SELL_TEXT_DROP)
		FloatText.spawn(_top_layer, pos, amount, currency == "science")
		if currency == "science":
			row.count_science(GameState.science, GameState.science + amount, SELL_COUNT_T)
			GameState.science += amount
		else:
			row.count_gold(GameState.gold, GameState.gold + amount, SELL_COUNT_T)
			GameState.gold += amount
		await _settle_pause(SELL_INTERVAL)

# Sells each surplus resource for gold, one at a time, with a float text by its gold row label,
# which counts down to 0 (and stays there until the scene changes) as the gold counts up.
func _sell_surplus(sales: Array) -> void:
	var row: Node = $UI/GoldRow
	for sale: Dictionary in sales:
		var label: Control = row.resource_label(sale["resource"])
		var pos := label.get_global_rect().get_center() + Vector2(0, SELL_TEXT_DROP)
		FloatText.spawn_sale(_top_layer, pos, row.resource_icon(sale["resource"]).texture, sale["quantity"], sale["gold"])
		row.count_down_resource(sale["resource"], SELL_COUNT_T)
		row.count_gold(GameState.gold, GameState.gold + sale["gold"], SELL_COUNT_T)
		GameState.gold += sale["gold"]
		await _settle_pause(SELL_INTERVAL)
	# Let the last text finish rising.
	if not sales.is_empty() and FloatText.FLOAT_TEXT_T > SELL_INTERVAL:
		await _settle_pause(FloatText.FLOAT_TEXT_T - SELL_INTERVAL)

# Summary modal sections under the result, in two columns so the modal fits on screen even
# with every resource sold; each a dim heading over rows of name and right-aligned amount.
# Left: the combat (units and enemies left, enemies escaped, HP lost), then what enemies looted
# and what killed enemies returned (both already settled during combat). Right: each surplus
# resource sold with its gold, then the turn's total yield: gold (building yields plus sales,
# less what the enemies kept), science, and launch progress.
func _fill_summary(player_left: int, enemy_left: int, hp_lost: int, sales: Array) -> void:
	var box: VBoxContainer = $UI/SummaryModal/MarginContainer/VBox/SellBox
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", SUMMARY_COLUMN_GAP)
	box.add_child(columns)
	var left := _summary_column()
	var right := _summary_column()
	columns.add_child(left)
	columns.add_child(right)
	var row: Node = $UI/GoldRow

	_summary_heading(left, "Combat")
	left.add_child(_summary_count_row("Units left", player_left))
	left.add_child(_summary_count_row("Enemies left", enemy_left))
	if _battle.escaped > 0:
		left.add_child(_summary_count_row("Escaped", _battle.escaped))
	if hp_lost > 0:
		left.add_child(_summary_row([_summary_label("HP", HP_COLOR)], -hp_lost, HP_TEX, HP_COLOR))

	if not _battle.looted_total.is_empty():
		_summary_heading(left, "Enemy looting")
		for label: String in ["Looted", "Returned"]:
			var amounts: Dictionary = _battle.looted_total if label == "Looted" else _battle.returned_total
			for k: String in _loot_keys(_battle.looted_total):
				if int(amounts.get(k, 0)) > 0:
					left.add_child(_summary_row([_summary_label(label, Color.WHITE)],
						int(amounts[k]) * (-1 if label == "Looted" else 1), row.resource_icon(k).texture, _summary_loot_color(k)))

	var sold := 0
	_summary_heading(right, "Surplus sold" if not sales.is_empty() else "No surplus to sell")
	for sale: Dictionary in sales:
		sold += sale["gold"]
		right.add_child(_summary_row([_summary_icon(row.resource_icon(sale["resource"]).texture),
			_summary_label("x%d" % sale["quantity"], Color.WHITE)], sale["gold"]))
	# Resources the enemies kept are already off the surplus sold (GameState.resources_looted).
	var lost := _battle.loot_lost()
	_summary_heading(right, "Total yield")
	for currency: String in GameState.CURRENCY_KEYS:
		var science := currency == "science"
		right.add_child(_summary_row([_summary_label(currency.capitalize(), Color.WHITE)],
			GameState.turn_yield(currency) + (0 if science else sold) - int(lost.get(currency, 0)), row.resource_icon(currency).texture,
			FloatText.SCIENCE_COLOR if science else SUMMARY_GOLD_COLOR))
	var launch := GameState.launch_yield()
	if launch > 0:
		right.add_child(_summary_row([_summary_label("Launch", Color.WHITE)], launch, ROCKET_TEX, LAUNCH_COLOR))
	_align_amounts(left)
	_align_amounts(right)

# The loot keys in amounts in gold row order: gold, science, then resources.
static func _loot_keys(amounts: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	for k: String in ["gold", "science"] + Array(GameState.RESOURCES):
		if amounts.has(k):
			keys.append(k)
	return keys

# Summary amount color for loot key k: gold's, science's, or white for a resource.
static func _summary_loot_color(k: String) -> Color:
	return SUMMARY_GOLD_COLOR if k == "gold" else (FloatText.SCIENCE_COLOR if k == "science" else Color.WHITE)

# A dim section heading, SUMMARY_SECTION_GAP below the section before it (if any).
func _summary_heading(col: VBoxContainer, text: String) -> void:
	if col.get_child_count() > 0:
		var gap := Control.new()
		gap.custom_minimum_size.y = SUMMARY_SECTION_GAP
		col.add_child(gap)
	col.add_child(_summary_label(text, SUMMARY_DIM_COLOR))

# "name ... n": a plain count, its number aligned with the amounts below (see _align_amounts).
func _summary_count_row(text: String, n: int) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_child(_summary_label(text, Color.WHITE))
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(fill)
	hb.add_child(_summary_label(str(n), Color.WHITE))
	return hb

func _summary_column() -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	col.add_theme_constant_override("separation", SUMMARY_ROW_GAP)
	return col

# Right-aligns a column's amounts (each row's last label) in a shared width so the icons line up.
func _align_amounts(col: VBoxContainer) -> void:
	var amounts: Array[Label] = []
	var width := 0.0
	for hb in col.get_children():
		if hb is HBoxContainer:
			var amount := hb.get_child(-1) as Label
			amounts.append(amount)
			width = maxf(width, amount.get_minimum_size().x)
	for amount in amounts:
		amount.custom_minimum_size.x = width
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

# HBox of the given left-side nodes, then "+ (icon) amount" (coin and gold by default) pushed to
# the right, like the float texts (the amount label last).
func _summary_row(left: Array, amount: int, icon: Texture2D = COIN_TEX, color := SUMMARY_GOLD_COLOR) -> HBoxContainer:
	var hb := HBoxContainer.new()
	for node: Control in left:
		hb.add_child(node)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(fill)
	hb.add_child(_summary_label("" if amount == 0 else ("-" if amount < 0 else "+"), color))
	hb.add_child(_summary_icon(icon))
	hb.add_child(_summary_label(str(absi(amount)), color))
	return hb

func _summary_label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", SUMMARY_FONT)
	label.add_theme_color_override("font_color", color)
	return label

func _summary_icon(tex: Texture2D) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = tex
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(SUMMARY_ICON_SIZE, SUMMARY_ICON_SIZE)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return icon

# Next turn: every placed player unit, fallen or not, comes back on its cell
# (GameState.battle_units still holds the pre-combat placement). Enemies don't carry over:
# clearing them makes the next battle spawn a fresh set from get_enemies(turn).
# At full launch progress or 0 HP the run is over: the save is deleted and the game over
# screen shown instead.
func _on_return_to_shop_pressed() -> void:
	if _settling:  # skip the rest of the summary's animations; it goes on once they've settled
		_skip_settle = true
		return
	for k: String in _result_stats:
		GameState.run_stats[k] = int(GameState.run_stats.get(k, 0)) + _result_stats[k]
	_result_stats = {}
	GameState.input_blocked = false
	# The run ends: launched (a win, even if the same combat took the last HP), or out of HP.
	if GameState.launch_progress >= GameState.LAUNCH_GOAL or GameState.hp <= 0:
		GameState.run_won = GameState.launch_progress >= GameState.LAUNCH_GOAL
		GameState.delete_save()
		get_tree().change_scene_to_file("res://game_over.tscn")
		return
	GameState.turn += 1
	GameState.battle_enemies.clear()
	GameState.resources_looted = {}  # the turn's over
	get_tree().change_scene_to_file("res://shop.tscn")
