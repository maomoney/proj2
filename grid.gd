extends Node2D
class_name Grid

const GRID_COLS := 21
const GRID_ROWS := 21
const CELL_SIZE := 64
const GRID_OFFSET := Vector2(0, -50)  # shift from screen center
const GRID_LINE := Color(1, 1, 1, 0.5)
const HIGHLIGHT_FILL := Color(0.2, 0.9, 0.3, 0.3)
const HIGHLIGHT_LINE := Color(0.2, 0.9, 0.3, 1.0)
const NO_CELL := Vector2i(-1, -1)
const ZOOM_MIN := 0.5
const ZOOM_MAX := 3.0
const ZOOM_STEP := 1.1
const GRASS_TEXS: Array[Texture2D] = [
	preload("res://assets/map/grass1.png"),
	preload("res://assets/map/grass2.png"),
	preload("res://assets/map/grass3.png"),
]

var tiles: Dictionary = {}  # Vector2i -> Tile
var _pan := Vector2.ZERO
var _panning := false
# Cell drawn as the drop target, or NO_CELL for none.
var highlight_cell := NO_CELL:
	set(value):
		if highlight_cell != value:
			highlight_cell = value
			queue_redraw()

# Grid lines are only drawn while a card is being dragged.
var show_lines := false:
	set(value):
		if show_lines != value:
			show_lines = value
			queue_redraw()

func _ready() -> void:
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

# Cell under a global position, or (-1, -1) if outside the grid.
func cell_at(global_pos: Vector2) -> Vector2i:
	var local := (global_pos - global_position) / scale.x + _grid_size() / 2.0
	var c := Vector2i((local / CELL_SIZE).floor())
	if c.x < 0 or c.y < 0 or c.x >= GRID_COLS or c.y >= GRID_ROWS:
		return Vector2i(-1, -1)
	return c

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

# Pan with middle/right mouse drag, zoom with the wheel (towards the cursor).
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

func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var new_scale := clampf(scale.x * factor, ZOOM_MIN, ZOOM_MAX)
	var ratio := new_scale / scale.x
	scale = Vector2(new_scale, new_scale)
	# Keep the point under the cursor fixed.
	position = screen_pos + (position - screen_pos) * ratio
	_pan = position - _base_position()

# Random-looking but fixed per cell, so the ground doesn't reshuffle on redraw or reload.
func _grass_for(c: Vector2i) -> Texture2D:
	return GRASS_TEXS[hash(c) % GRASS_TEXS.size()]

func _draw() -> void:
	var cell := Vector2(CELL_SIZE, CELL_SIZE)
	for x in GRID_COLS:
		for y in GRID_ROWS:
			var rect := Rect2(_cell_pos(Vector2i(x, y)), cell)
			draw_texture_rect(_grass_for(Vector2i(x, y)), rect, false)
			if show_lines:
				draw_rect(rect, GRID_LINE, false, 1.0)
	if highlight_cell != NO_CELL:
		var rect := Rect2(_cell_pos(highlight_cell), cell)
		draw_rect(rect, HIGHLIGHT_FILL)
		draw_rect(rect, HIGHLIGHT_LINE, false, 2.0)
