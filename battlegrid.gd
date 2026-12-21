extends Node2D
class_name BattleGrid

# Fixed battlefield: every cell is open ground (no exploration).
const GRID_COLS := 20
const GRID_ROWS := 10
const CELL_SIZE := 32
const GRID_OFFSET := Vector2(30, -30)  # shift from screen center
const GRID_LINE := Color(1, 1, 1, 0.5)
const HIGHLIGHT_FILL := Color(0.2, 0.9, 0.3, 0.3)
const HIGHLIGHT_LINE := Color(0.2, 0.9, 0.3, 1.0)
const ENEMY_SIDE_LINE := Color(0.9, 0.2, 0.2, 1.0)
const ENEMY_SIDE_DASH := 4.0
const NO_CELL := Vector2i(-1, -1)
const ENEMIES := preload("res://enemies.gd")
const ZOOM_MIN := 1.0 / 3.0
const ZOOM_MAX := 2.0
const ZOOM_STEP := 1.1
const ZOOM_INITIAL := 2.0 / 3.0
# Trackpad two-finger scroll reports many small deltas per gesture rather than one
# discrete step, so it's converted to zoom via this exponent instead of ZOOM_STEP.
const ZOOM_SCROLL_SENSITIVITY := 0.02
const GRASS_TEXS: Array[Texture2D] = [
	preload("res://assets/map/grass32p1.png"),
	preload("res://assets/map/grass32p2.png"),
	preload("res://assets/map/grass32p3.png"),
	preload("res://assets/map/grass32p4.png"),
	preload("res://assets/map/grass32p5.png"),
	preload("res://assets/map/grass32p6.png"),
]

var units: Dictionary = {}  # Vector2i -> Unit (player)
var enemies: Dictionary = {}  # Vector2i -> Unit (enemy)
var _unit_layer := Node2D.new()
var _pan := Vector2.ZERO
var _panning := false
# Cell drawn as the drop target, or NO_CELL for none.
var highlight_cell := NO_CELL:
	set(value):
		if highlight_cell != value:
			highlight_cell = value
			queue_redraw()

# Grid lines on the player side (where units can be placed), shown while dragging.
# Dotted red outline of the enemy half (placement phase only).
var show_enemy_side := true:
	set(value):
		if show_enemy_side != value:
			show_enemy_side = value
			queue_redraw()

var show_lines := false:
	set(value):
		if show_lines != value:
			show_lines = value
			queue_redraw()

func _ready() -> void:
	# Units overhang neighboring cells, so lower rows draw on top. They live in their own
	# y-sorted layer: a y-sorted node sorts itself at its origin (the grid's center),
	# which would hide units above the center under the grid's ground drawing.
	_unit_layer.y_sort_enabled = true
	add_child(_unit_layer)
	scale = Vector2(ZOOM_INITIAL, ZOOM_INITIAL)
	get_viewport().size_changed.connect(_update_position)
	_update_position()

func _grid_size() -> Vector2:
	return Vector2(GRID_COLS, GRID_ROWS) * CELL_SIZE

# The field in grid-local coordinates (the node origin is its center).
func local_rect() -> Rect2:
	return Rect2(-_grid_size() / 2.0, _grid_size())

# The node origin is the grid's center, so zoom scales around the middle.
func _base_position() -> Vector2:
	return get_viewport_rect().size / 2.0 + GRID_OFFSET

func _update_position() -> void:
	position = _base_position() + _pan

func _cell_pos(c: Vector2i) -> Vector2:
	return -_grid_size() / 2.0 + Vector2(c) * CELL_SIZE

# Screen-space center of a cell, following pan and zoom.
func cell_screen_center(c: Vector2i) -> Vector2:
	return get_global_transform_with_canvas() * (_cell_pos(c) + Vector2(CELL_SIZE, CELL_SIZE) / 2.0)

# Cell under a global position, or NO_CELL if outside the grid.
func cell_at(global_pos: Vector2) -> Vector2i:
	var local := (global_pos - global_position) / scale.x + _grid_size() / 2.0
	var c := Vector2i((local / CELL_SIZE).floor())
	if c.x < 0 or c.y < 0 or c.x >= GRID_COLS or c.y >= GRID_ROWS:
		return NO_CELL
	return c

# Player units may only be placed on the left half of the field.
func is_player_side(c: Vector2i) -> bool:
	return c.x < GRID_COLS / 2

# True if a player or enemy unit occupies the cell.
func has_unit(c: Vector2i) -> bool:
	return units.has(c) or enemies.has(c)

func place_unit(c: Vector2i, card_id: String, enemy := false) -> void:
	var unit := Unit.new()
	unit.cell_size = CELL_SIZE
	unit.cell = c
	unit.card_id = card_id
	unit.enemy = enemy
	unit.facing_left = enemy  # enemies face left, toward the player side
	if enemy:
		unit.material = ENEMIES.palette_material()
	unit.position = _cell_pos(c)
	_unit_layer.add_child(unit)
	(enemies if enemy else units)[c] = unit

# Lifts a player unit off its cell (it stays in the scene) so it can be dragged; null if none.
func take_unit(c: Vector2i) -> Unit:
	var unit: Unit = units.get(c)
	units.erase(c)
	return unit

# Sets a taken player unit down on a cell.
func put_unit(unit: Unit, c: Vector2i) -> void:
	unit.cell = c
	unit.position = _cell_pos(c)
	units[c] = unit

func load_units(data: Array, enemy := false) -> void:
	for u in data:
		place_unit(Vector2i(u["x"], u["y"]), u["card_id"], enemy)

func units_to_state(enemy := false) -> Array:
	var source: Dictionary = enemies if enemy else units
	var out: Array = []
	for c in source:
		out.append({"x": c.x, "y": c.y, "card_id": source[c].card_id})
	return out

# Places enemies on random free cells of the right half. counts: card_id -> number.
# Stops early if the right half fills up.
func spawn_enemies(counts: Dictionary) -> void:
	var free: Array[Vector2i] = []
	for x in range(GRID_COLS / 2, GRID_COLS):
		for y in GRID_ROWS:
			if not has_unit(Vector2i(x, y)):
				free.append(Vector2i(x, y))
	free.shuffle()
	for card_id in counts:
		for i in int(counts[card_id]):
			if free.is_empty():
				push_warning("Battlefield full: not all enemies spawned")
				return
			place_unit(free.pop_back(), card_id, true)

# Pan with middle/right mouse drag; zoom with the mouse wheel, a trackpad pinch, or a
# trackpad's two-finger scroll (all towards the cursor).
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_panning = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(mb.position, ZOOM_STEP)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(mb.position, 1.0 / ZOOM_STEP)
	elif event is InputEventMouseMotion and _panning:
		_pan += (event as InputEventMouseMotion).relative
		_update_position()
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		_zoom_at(mg.position, mg.factor)
	elif event is InputEventPanGesture:
		var pg := event as InputEventPanGesture
		_zoom_at(pg.position, exp(-pg.delta.y * ZOOM_SCROLL_SENSITIVITY))

func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var new_scale := clampf(scale.x * factor, ZOOM_MIN, ZOOM_MAX)
	var ratio := new_scale / scale.x
	scale = Vector2(new_scale, new_scale)
	# Keep the point under the cursor fixed.
	position = screen_pos + (position - screen_pos) * ratio
	_pan = position - _base_position()

# Random-looking but fixed per cell, so the ground doesn't reshuffle on redraw.
func _grass_for(c: Vector2i) -> Texture2D:
	return GRASS_TEXS[hash(c) % GRASS_TEXS.size()]

func _draw() -> void:
	var cell := Vector2(CELL_SIZE, CELL_SIZE)
	for x in GRID_COLS:
		for y in GRID_ROWS:
			var rect := Rect2(_cell_pos(Vector2i(x, y)), cell)
			draw_texture_rect(_grass_for(Vector2i(x, y)), rect, false)
			if show_lines and is_player_side(Vector2i(x, y)):
				draw_rect(rect, GRID_LINE, false, 1.0)
	if show_enemy_side:
		_draw_enemy_side_box()
	if highlight_cell != NO_CELL:
		var rect := Rect2(_cell_pos(highlight_cell), cell)
		draw_rect(rect, HIGHLIGHT_FILL)
		draw_rect(rect, HIGHLIGHT_LINE, false, 2.0)

# Dotted red outline around the right half, where units can't be placed.
func _draw_enemy_side_box() -> void:
	var top_left := _cell_pos(Vector2i(GRID_COLS / 2, 0))
	var bottom_right := _grid_size() / 2.0
	var corners := [top_left, Vector2(bottom_right.x, top_left.y), bottom_right, Vector2(top_left.x, bottom_right.y)]
	for i in corners.size():
		draw_dashed_line(corners[i], corners[(i + 1) % corners.size()], ENEMY_SIDE_LINE, 1.0, ENEMY_SIDE_DASH)
