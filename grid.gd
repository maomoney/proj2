extends Node2D
class_name Grid

const GRID_COLS := 21
const GRID_ROWS := 21
const CELL_SIZE := 64
const GRID_OFFSET := Vector2(0, -30)  # shift from screen center
const GRID_LINE := Color(1, 1, 1, 0.5)
const HIGHLIGHT_FILL := Color(0.2, 0.9, 0.3, 0.3)
const HIGHLIGHT_LINE := Color(0.2, 0.9, 0.3, 1.0)
const EXPLORABLE_OUTLINE := Color(1, 1, 1, 0.9)
const EXPLORE_COST_FONT: Font = preload("res://assets/desc_font.tres")
const EXPLORE_COST_FONT_SIZE := 16.0
const NO_CELL := Vector2i(-1, -1)
const ZOOM_MIN := 1.0 / 3.0
const ZOOM_MAX := 1.0
const ZOOM_STEP := 1.1
const ZOOM_INITIAL := 2.0 / 3.0
# Trackpad two-finger scroll reports many small deltas per gesture rather than one
# discrete step, so it's converted to zoom via this exponent instead of ZOOM_STEP.
const ZOOM_SCROLL_SENSITIVITY := 0.02
# Strip drawn just outside explored ground; unrotated, its left side faces inside (edge on a cell's right).
const GRASS_EDGE_TEX: Texture2D = preload("res://assets/map/grassedge.png")
# Neighbor direction -> [rotation, scale] of the edge strip. Left and bottom are
# mirrors of right and top (flipped along the outward axis) rather than rotations.
const EDGE_DIRS := {
	Vector2i.RIGHT: [0.0, Vector2(1, 1)],
	Vector2i.LEFT: [0.0, Vector2(-1, 1)],
	Vector2i.UP: [-PI / 2.0, Vector2(1, 1)],
	Vector2i.DOWN: [-PI / 2.0, Vector2(-1, 1)],
}
const GRASS_TEXS: Array[Texture2D] = [
	preload("res://assets/map/grass1.png"),
	preload("res://assets/map/grass2.png"),
	preload("res://assets/map/grass3.png"),
]

var tiles: Dictionary = {}  # Vector2i -> Tile
var explored: Dictionary = {}  # Vector2i -> true
# Gold cost to explore a cell, supplied by the owning scene (e.g. town.gd).
var explore_cost_fn: Callable
var _pan := Vector2.ZERO
var _panning := false
# Cell drawn as the drop target, or NO_CELL for none.
var highlight_cell := NO_CELL:
	set(value):
		if highlight_cell != value:
			highlight_cell = value
			queue_redraw()

# Grid lines are only drawn while a card is being dragged, and only on explored cells.
var show_lines := false:
	set(value):
		if show_lines != value:
			show_lines = value
			queue_redraw()

func _ready() -> void:
	scale = Vector2(ZOOM_INITIAL, ZOOM_INITIAL)
	get_viewport().size_changed.connect(_update_position)
	_update_position()

func _grid_size() -> Vector2:
	return Vector2(GRID_COLS, GRID_ROWS) * CELL_SIZE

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

# Cell under a global position, or (-1, -1) if outside the grid.
func cell_at(global_pos: Vector2) -> Vector2i:
	var local := (global_pos - global_position) / scale.x + _grid_size() / 2.0
	var c := Vector2i((local / CELL_SIZE).floor())
	if c.x < 0 or c.y < 0 or c.x >= GRID_COLS or c.y >= GRID_ROWS:
		return Vector2i(-1, -1)
	return c

func is_explored(c: Vector2i) -> bool:
	return explored.has(c)

# Chebyshev distance from the grid's center cell.
func distance_from_center(c: Vector2i) -> int:
	var center := Vector2i(GRID_COLS, GRID_ROWS) / 2
	return maxi(absi(c.x - center.x), absi(c.y - center.y))

# Unexplored cell that shares an edge with an explored one.
func can_explore(c: Vector2i) -> bool:
	if explored.has(c):
		return false
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if explored.has(c + d):
			return true
	return false

func explore(c: Vector2i) -> void:
	if explored.has(c):
		return
	explored[c] = true
	queue_redraw()

# Loads explored cells, or reveals the 3x3 region around the center on a fresh map.
func load_explored(data: Array) -> void:
	explored.clear()
	if data.is_empty():
		var center := Vector2i(GRID_COLS, GRID_ROWS) / 2
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				explored[center + Vector2i(dx, dy)] = true
	else:
		for e in data:
			explored[Vector2i(e["x"], e["y"])] = true
	queue_redraw()

func explored_to_state() -> Array:
	var out: Array = []
	for c in explored:
		out.append({"x": c.x, "y": c.y})
	return out

func has_tile(c: Vector2i) -> bool:
	return tiles.has(c)

func place_tile(c: Vector2i, card_id: String) -> void:
	var tile := Tile.new()
	tile.tile_size = CELL_SIZE
	tile.cell = c
	tile.card_id = card_id
	tile.position = _cell_pos(c)
	add_child(tile)
	tiles[c] = tile

func load_tiles(data: Array) -> void:
	for t in data:
		place_tile(Vector2i(t["x"], t["y"]), t["card_id"])

func tiles_to_state() -> Array:
	var out: Array = []
	for c in tiles:
		out.append({"x": c.x, "y": c.y, "card_id": tiles[c].card_id})
	return out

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
		var factor := exp(-pg.delta.y * ZOOM_SCROLL_SENSITIVITY)
		_zoom_at(pg.position, factor)

func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var new_scale := clampf(scale.x * factor, ZOOM_MIN, ZOOM_MAX)
	var ratio := new_scale / scale.x
	scale = Vector2(new_scale, new_scale)
	# Keep the point under the cursor fixed.
	position = screen_pos + (position - screen_pos) * ratio
	# Explore-cost text counteracts scale to stay a constant screen size; redraw to match.
	queue_redraw()
	_pan = position - _base_position()

# Random-looking but fixed per cell, so the ground doesn't reshuffle on redraw or reload.
func _grass_for(c: Vector2i) -> Texture2D:
	return GRASS_TEXS[hash(c) % GRASS_TEXS.size()]

func _draw() -> void:
	var cell := Vector2(CELL_SIZE, CELL_SIZE)
	for x in GRID_COLS:
		for y in GRID_ROWS:
			var c := Vector2i(x, y)
			var rect := Rect2(_cell_pos(c), cell)
			if explored.has(c):
				draw_texture_rect(_grass_for(c), rect, false)
				if show_lines:
					draw_rect(rect, GRID_LINE, false, 1.0)
			elif can_explore(c):
				_draw_explorable(c, rect)
	_draw_edges()
	if highlight_cell != NO_CELL:
		var rect := Rect2(_cell_pos(highlight_cell), cell)
		draw_rect(rect, HIGHLIGHT_FILL)
		draw_rect(rect, HIGHLIGHT_LINE, false, 2.0)

# Faded grass plus the gold cost to reveal it, centered in the tile.
func _draw_explorable(c: Vector2i, rect: Rect2) -> void:
	draw_texture_rect(_grass_for(c), rect, false, Color(1, 1, 1, 0.5))
	# draw_rect(rect, EXPLORABLE_OUTLINE, false, 1.0)
	if not explore_cost_fn.is_valid():
		return
	var cost: int = explore_cost_fn.call(c)
	# Counteract the grid's zoom so the text reads at a constant screen size and offset.
	var font_size := EXPLORE_COST_FONT_SIZE / scale.x
	# var outline_size := roundi( 4 / scale.x)
	var baseline_offset := (4) / scale.x
	var pos := Vector2(rect.position.x, rect.position.y + rect.size.y / 2.0 + baseline_offset)
	# draw_string_outline(EXPLORE_COST_FONT, pos, str(cost), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, outline_size, Color.BLACK)
	draw_string(EXPLORE_COST_FONT, pos, str(cost), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, Color.GRAY)

# Decorative grass lip on every explored cell side that borders unexplored ground (or the map edge),
# plus a fainter lip one ring further out, at the edge of the explorable preview.
# Purely visual: it lies over unexplored cells but doesn't change what they allow.
func _draw_edges() -> void:
	var half := CELL_SIZE / 2.0
	var strip := Rect2(half, -half, GRASS_EDGE_TEX.get_width(), CELL_SIZE)
	var explorable: Dictionary = {}  # Vector2i -> true
	for c in explored:
		var center := _cell_pos(c) + Vector2(half, half)
		for d in EDGE_DIRS:
			var n: Vector2i = c + d
			if explored.has(n):
				continue
			draw_set_transform(center, EDGE_DIRS[d][0], EDGE_DIRS[d][1])
			draw_texture_rect(GRASS_EDGE_TEX, strip, false)
			explorable[n] = true
	for e in explorable:
		var center := _cell_pos(e) + Vector2(half, half)
		for d in EDGE_DIRS:
			var n: Vector2i = e + d
			if explored.has(n) or explorable.has(n):
				continue
			draw_set_transform(center, EDGE_DIRS[d][0], EDGE_DIRS[d][1])
			draw_texture_rect(GRASS_EDGE_TEX, strip, false, Color(1, 1, 1, 0.5))
	draw_set_transform(Vector2.ZERO)
