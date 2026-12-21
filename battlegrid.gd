extends Node2D
class_name BattleGrid

# Fixed battlefield: every cell is open ground (no exploration).
const GRID_COLS := 20
const GRID_ROWS := 10
# Columns on each side: the left half is the player's, the right half the enemies'.
const HALF_COLS := GRID_COLS >> 1
const CELL_SIZE := 32
const GRID_OFFSET := Vector2(30, -15)  # shift from screen center
const GRID_LINE := Color(1, 1, 1, 0.5)
const HIGHLIGHT_FILL := Color(0.2, 0.9, 0.3, 0.3)
const HIGHLIGHT_LINE := Color(0.2, 0.9, 0.3, 1.0)
const SELECTED_LINE := Color.WHITE
const HOVER_LINE := Color(1.0, 1.0, 1.0, 0.35)
const ENEMY_SIDE_LINE := Color(0.9, 0.2, 0.2, 1.0)
const ENEMY_SIDE_DASH := 4.0
const NO_CELL := Vector2i(-1, -1)
# Terrain height: each cell is 0..MAX_ELEVATION, within 1 of all 8 neighbors, and drawn
# ELEVATION_STEP px higher per level, with a cliff face showing below its south edge.
const MAX_ELEVATION := 3
const ELEVATION_STEP := 12
const CLIFF_COLOR := Color("8f563b")
const CLIFF_SHADE := Color("663931")
# Edge strips along the far, left and right sides of raised ground, where it drops to a lower
# neighbor, just outside the ground (inner side on its edge). Each is drawn as a left edge
# (inner side at x = 0, CELL_SIZE tall), stretched along the cell's side; mirrored for right
# edges and transposed (outer side up) for far edges.
const RIDGE_TEXS: Array[Texture2D] = [
	preload("res://assets/map/cliffedge.png")
]

# Random terrain: this many hills (min, max), each this many cells across in radius (min, max).
const HILL_COUNT := Vector2i(7, 10)
const HILL_RADIUS := Vector2(1.5, 4.5)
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
# Elevation per cell, row-major (index y * GRID_COLS + x).
var elevation: Array[int] = []
var _unit_layer := Node2D.new()
# One per row (but the top one), in _unit_layer: redraws the ground of each cell standing
# higher than the cell above it, y-sorted so it covers units in the row above.
var _lips: Array[Node2D] = []
# Drawn above the units: the enemy-side box (raised ground would otherwise hide parts of it).
var _overlay := Node2D.new()
var _pan := Vector2.ZERO
var _panning := false
# Cells drawn as drop targets (a dragged card or units).
var highlight_cells: Array[Vector2i] = []:
	set(value):
		if highlight_cells != value:
			highlight_cells = value
			_redraw_ground()

# Cells of the selected units, drawn outlined.
var selected_cells: Array[Vector2i] = []:
	set(value):
		if selected_cells != value:
			selected_cells = value
			_redraw_ground()

# Cell of the hovered unit, drawn faintly outlined, or NO_CELL for none.
var hover_cell := NO_CELL:
	set(value):
		if hover_cell != value:
			hover_cell = value
			_redraw_ground()

# Grid lines on the player side (where units can be placed), shown while dragging.
# Dotted red outline of the enemy half (placement phase only).
var show_enemy_side := true:
	set(value):
		if show_enemy_side != value:
			show_enemy_side = value
			_overlay.queue_redraw()

var show_lines := false:
	set(value):
		if show_lines != value:
			show_lines = value
			_redraw_ground()

func _init() -> void:
	elevation.resize(GRID_COLS * GRID_ROWS)  # all 0 (flat)

func _ready() -> void:
	# Units overhang neighboring cells, so lower rows draw on top. They live in their own
	# y-sorted layer: a y-sorted node sorts itself at its origin (the grid's center),
	# which would hide units above the center under the grid's ground drawing.
	_unit_layer.y_sort_enabled = true
	add_child(_unit_layer)
	for row in range(1, GRID_ROWS):
		var lip := Node2D.new()
		# Sorts after units whose center is in the row above, before those in this row
		# (a unit's position is its cell's top-left, half a cell above its center).
		lip.position.y = _cell_pos(Vector2i(0, row)).y - CELL_SIZE / 2.0
		lip.draw.connect(_draw_lip.bind(lip, row))
		_unit_layer.add_child(lip)
		_lips.append(lip)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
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

# Grid-local center of a cell on the flat field (where a unit standing on it is centered).
func cell_center(c: Vector2i) -> Vector2:
	return _cell_pos(c) + Vector2(CELL_SIZE, CELL_SIZE) / 2.0

# A cell's ground as drawn: its flat square raised by its elevation.
func _surface_rect(c: Vector2i) -> Rect2:
	return Rect2(_cell_pos(c) - Vector2(0.0, lift_of(c)), Vector2(CELL_SIZE, CELL_SIZE))

# Screen-space center of a cell's (raised) ground, following pan and zoom.
func cell_screen_center(c: Vector2i) -> Vector2:
	return get_global_transform_with_canvas() * _surface_rect(c).get_center()

func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < GRID_COLS and c.y < GRID_ROWS

# Cell whose ground is drawn under a global position, or NO_CELL if none.
func cell_at(global_pos: Vector2) -> Vector2i:
	var local := (global_pos - global_position) / scale.x + _grid_size() / 2.0
	var c := Vector2i((local / CELL_SIZE).floor())
	# Raised ground reaches up over the rows above it, and is drawn on top of them, so a
	# cell further down wins where it covers the point; the lowest row is drawn last.
	for dy in range(_max_lift_rows(), 0, -1):
		var below := c + Vector2i(0, dy)
		if in_bounds(below) and local.y >= below.y * CELL_SIZE - lift_of(below):
			return below
	return c if in_bounds(c) else NO_CELL

# How many rows up the highest ground can reach over.
func _max_lift_rows() -> int:
	return ceili(float(MAX_ELEVATION * ELEVATION_STEP) / CELL_SIZE)

func elevation_at(c: Vector2i) -> int:
	return elevation[c.y * GRID_COLS + c.x]

# How far a cell's ground, and a unit standing on it, is drawn above the flat field.
func lift_of(c: Vector2i) -> float:
	return float(elevation_at(c) * ELEVATION_STEP)

# Lift of the ground under a grid-local point of the flat field (e.g. a unit's center).
func lift_at(p: Vector2) -> float:
	return lift_of(_cell_under(p))

# Elevation of the ground under a grid-local point of the flat field.
func elevation_under(p: Vector2) -> int:
	return elevation_at(_cell_under(p))

# The cell under a grid-local point of the flat field, clamped to the field.
func _cell_under(p: Vector2) -> Vector2i:
	var c := Vector2i(((p + _grid_size() / 2.0) / CELL_SIZE).floor())
	return c.clamp(Vector2i.ZERO, Vector2i(GRID_COLS - 1, GRID_ROWS - 1))

# Loads saved elevation (row-major). Data of the wrong size leaves the field flat.
func set_elevation(data: Array) -> void:
	if data.size() == elevation.size():
		elevation.assign(data)
	_elevation_changed()

# Random rolling terrain: a few round hills, 2 high in the middle and 1 around it.
func generate_elevation() -> void:
	elevation.fill(0)
	for i in randi_range(HILL_COUNT.x, HILL_COUNT.y):
		var center := Vector2(randf() * GRID_COLS, randf() * GRID_ROWS)
		var radius := randf_range(HILL_RADIUS.x, HILL_RADIUS.y)
		for y in GRID_ROWS:
			for x in GRID_COLS:
				var d := (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(center)
				if d < radius:
					var k := y * GRID_COLS + x
					elevation[k] = maxi(elevation[k], ceili(MAX_ELEVATION * (1.0 - d / radius)))
	_elevation_changed()

func _elevation_changed() -> void:
	_enforce_slopes()
	for c in units:
		units[c].lift = lift_of(c)
	for c in enemies:
		enemies[c].lift = lift_of(c)
	_redraw_ground()
	_overlay.queue_redraw()

func _redraw_ground() -> void:
	queue_redraw()
	for lip in _lips:
		lip.queue_redraw()

# Clamps to 0..MAX_ELEVATION, then lowers cells until each is within 1 level of all 8
# neighbors. Only ever lowering, so it always settles.
func _enforce_slopes() -> void:
	for k in elevation.size():
		elevation[k] = clampi(elevation[k], 0, MAX_ELEVATION)
	var changed := true
	while changed:
		changed = false
		for y in GRID_ROWS:
			for x in GRID_COLS:
				var lowest := MAX_ELEVATION
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var n := Vector2i(x + dx, y + dy)
						if (dx != 0 or dy != 0) and in_bounds(n):
							lowest = mini(lowest, elevation_at(n))
				var k := y * GRID_COLS + x
				if elevation[k] > lowest + 1:
					elevation[k] = lowest + 1
					changed = true

# Player units may only be placed on the left half of the field.
func is_player_side(c: Vector2i) -> bool:
	return c.x < HALF_COLS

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
	unit.lift = lift_of(c)
	_unit_layer.add_child(unit)
	(enemies if enemy else units)[c] = unit

# Living unit standing (on its cell's raised ground) at a global position, or null. Where
# raised ground further down covers the spot, units behind it are hidden there, so they
# don't count. The lowest on screen (drawn on top) wins.
func unit_at(global_pos: Vector2) -> Unit:
	var p := to_local(global_pos)
	var ground_row := cell_at(global_pos).y  # -1 (NO_CELL) above the field: covers nothing
	var best: Unit = null
	for n in _unit_layer.get_children():
		var u := n as Unit
		if u == null or not u.alive or not u.visible:
			continue
		if not Rect2(u.position - Vector2(0.0, u.lift), Vector2(CELL_SIZE, CELL_SIZE)).has_point(p):
			continue
		if ground_row > _cell_under(u.center()).y:
			continue
		if best == null or u.position.y > best.position.y:
			best = u
	return best

# Lifts a player unit off its cell (it stays in the scene) so it can be dragged; null if none.
func take_unit(c: Vector2i) -> Unit:
	var unit: Unit = units.get(c)
	units.erase(c)
	return unit

# Sets a taken player unit down on a cell.
func put_unit(unit: Unit, c: Vector2i) -> void:
	unit.cell = c
	unit.position = _cell_pos(c)
	unit.lift = lift_of(c)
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
	for x in range(HALF_COLS, GRID_COLS):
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
	# Row by row, top to bottom: raised ground overlaps the row above it, and a lower row's
	# ground stops short of the row above's cliff face, leaving it visible.
	for y in GRID_ROWS:
		for x in GRID_COLS:
			var c := Vector2i(x, y)
			_draw_cliff(self, c)
			_draw_surface(self, c, CELL_SIZE)
		# After the whole row's ground: edge strips reach into the neighbors' cells.
		for x in GRID_COLS:
			_draw_ridges(self, Transform2D.IDENTITY, Vector2i(x, y), CELL_SIZE)
	for c in highlight_cells:
		_draw_highlight(self, c, CELL_SIZE)
	if hover_cell != NO_CELL:
		_draw_outline(self, hover_cell, CELL_SIZE, HOVER_LINE)
	for c in selected_cells:
		_draw_outline(self, c, CELL_SIZE, SELECTED_LINE)

# A lip: the ground of each cell in `row` that stands higher than the cell above it, drawn
# exactly as the ground below it so it only shows where it covers a unit. All of that
# ground is in front of the row above, and a unit's sprite reaches well below its own
# ground (its feet, and further while stepping down a row in combat), so the whole cell
# is redrawn, not just the part reaching up over the row above.
func _draw_lip(lip: Node2D, row: int) -> void:
	var xf := Transform2D(0.0, -lip.position)  # draw in grid coordinates
	lip.draw_set_transform_matrix(xf)
	for x in GRID_COLS:
		var c := Vector2i(x, row)
		if _has_lip(c):
			_draw_cliff(lip, c, _cliff_shown(c))
			_draw_surface(lip, c, CELL_SIZE)
	for x in GRID_COLS:
		var c := Vector2i(x, row)
		if _has_lip(c):
			_draw_ridges(lip, xf, c, CELL_SIZE)
	for c in highlight_cells:
		if c.y == row and _has_lip(c):
			_draw_highlight(lip, c, CELL_SIZE)
	if hover_cell.y == row and _has_lip(hover_cell):
		_draw_outline(lip, hover_cell, CELL_SIZE, HOVER_LINE)
	for c in selected_cells:
		if c.y == row and _has_lip(c):
			_draw_outline(lip, c, CELL_SIZE, SELECTED_LINE)

# Whether a cell stands higher than the cell above it, so its ground hides part of units
# standing there. Not if that cell is as high: its units stand at or above this ground.
func _has_lip(c: Vector2i) -> bool:
	return c.y > 0 and lift_of(c) > lift_of(c + Vector2i.UP)

# How much of a cell's cliff face shows: the cell below's ground covers the rest (and isn't
# redrawn over a lip unless it's higher still, so a lip mustn't draw that part).
func _cliff_shown(c: Vector2i) -> float:
	var below := c + Vector2i.DOWN
	if not in_bounds(below):
		return INF
	return maxf(0.0, lift_of(c) - lift_of(below))

# Adds a short-lived node (e.g. a DamageText) above the units, positioned in grid coordinates.
func add_effect(n: Node2D) -> void:
	_overlay.add_child(n)

func _draw_overlay() -> void:
	if show_enemy_side:
		_draw_enemy_side_box()

# Earth face below a raised cell's ground, down to the flat field, with a dark line at
# the foot of each level; onto ci, cut to its top `max_h` px.
func _draw_cliff(ci: CanvasItem, c: Vector2i, max_h := INF) -> void:
	var levels := elevation_at(c)
	var h := minf(levels * ELEVATION_STEP, max_h)
	if h <= 0.0:
		return
	var surface := _surface_rect(c)
	ci.draw_rect(Rect2(surface.position.x, surface.end.y, CELL_SIZE, h), CLIFF_COLOR)
	for i in levels:
		var y := (i + 1) * ELEVATION_STEP - 1
		if y + 1 <= h:
			ci.draw_rect(Rect2(surface.position.x, surface.end.y + y, CELL_SIZE, 1), CLIFF_SHADE)

# A cell's ground onto ci: grass and grid lines, cut to its top `height` px. Its edge
# strips are drawn separately (_draw_ridges), once the neighbors' ground is down.
func _draw_surface(ci: CanvasItem, c: Vector2i, height: float) -> void:
	var rect := _surface_rect(c)
	var clip := Rect2(rect.position, Vector2(CELL_SIZE, height))
	var tex := _grass_for(c)
	var src := Rect2(0.0, 0.0, tex.get_width(), tex.get_height() * height / CELL_SIZE)
	ci.draw_texture_rect_region(tex, clip, src)
	if show_lines and is_player_side(c):
		_outline_clipped(ci, rect, clip, GRID_LINE, 1.0)

# A drop highlight on cell c onto ci, cut to the top `height` px of its ground.
func _draw_highlight(ci: CanvasItem, c: Vector2i, height: float) -> void:
	var rect := _surface_rect(c)
	var clip := Rect2(rect.position, Vector2(CELL_SIZE, height))
	_fill_clipped(ci, rect, clip, HIGHLIGHT_FILL)
	_outline_clipped(ci, rect, clip, HIGHLIGHT_LINE, 2.0)

# A 1px outline of cell c's ground onto ci (selected / hovered unit), cut to its top
# `height` px.
func _draw_outline(ci: CanvasItem, c: Vector2i, height: float, color: Color) -> void:
	var rect := _surface_rect(c)
	_outline_clipped(ci, rect, Rect2(rect.position, Vector2(CELL_SIZE, height)), color, 1.0)

# Edge strips (RIDGE_TEXS) just outside the far (top), left and right sides of a cell's
# ground that sit above the neighbor's. The near (bottom) side already shows as the cliff
# face. Beyond the field counts as flat, so raised ground at the border gets edges too. Side
# strips are cut to the top `height` px of the ground (see _draw_surface); the far strip lies
# above the ground, so it's always whole.
# xf: ci's transform to grid coordinates (the strips set their own and restore it).
func _draw_ridges(ci: CanvasItem, xf: Transform2D, c: Vector2i, height: float) -> void:
	var level := elevation_at(c)
	if level == 0:
		return
	var surface := _surface_rect(c)
	var top_left := surface.position
	if _level_or_flat(c + Vector2i.UP) < level:
		# Transposed: the strip's width runs down the screen, its length to the right.
		var t := Transform2D(Vector2(0.0, 1.0), Vector2(1.0, 0.0), top_left)
		_draw_ridge(ci, xf * t, _ridge_for(c, 0), INF)
	if _level_or_flat(c + Vector2i.LEFT) < level:
		var t := Transform2D(Vector2(1.0, 0.0), Vector2(0.0, 1.0), top_left)
		_draw_ridge(ci, xf * t, _ridge_for(c, 1), height)
	if _level_or_flat(c + Vector2i.RIGHT) < level:
		var t := Transform2D(Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(surface.end.x, top_left.y))
		_draw_ridge(ci, xf * t, _ridge_for(c, 2), height)
	ci.draw_set_transform_matrix(xf)

# One edge strip in its own frame (inner side on x = 0, outer side toward -x, running
# CELL_SIZE down y), at 1:1 across and stretched along. max_y cuts it short, in that frame.
static func _draw_ridge(ci: CanvasItem, t: Transform2D, tex: Texture2D, max_y: float) -> void:
	var size := Vector2(tex.get_width(), minf(CELL_SIZE, max_y))
	var src := Rect2(0.0, 0.0, size.x, tex.get_height() * size.y / CELL_SIZE)
	ci.draw_set_transform_matrix(t)
	ci.draw_texture_rect_region(tex, Rect2(Vector2(-size.x, 0.0), size), src)

# Fixed per cell and side (0 far, 1 left, 2 right), like the grass.
func _ridge_for(c: Vector2i, side: int) -> Texture2D:
	return RIDGE_TEXS[hash(Vector3i(c.x, c.y, side)) % RIDGE_TEXS.size()]

static func _fill_clipped(ci: CanvasItem, rect: Rect2, clip: Rect2, color: Color) -> void:
	var r := rect.intersection(clip)
	if r.has_area():
		ci.draw_rect(r, color)

# Outline of rect, open at the bottom if clip cuts it short (clip shares rect's top).
static func _outline_clipped(ci: CanvasItem, rect: Rect2, clip: Rect2, color: Color, width: float) -> void:
	var bottom := minf(rect.end.y, clip.end.y)
	var points := PackedVector2Array([
		Vector2(rect.position.x, bottom), rect.position,
		Vector2(rect.end.x, rect.position.y), Vector2(rect.end.x, bottom),
	])
	if bottom >= rect.end.y:
		points.append(points[0])
	ci.draw_polyline(points, color, width)

func _level_or_flat(c: Vector2i) -> int:
	return elevation_at(c) if in_bounds(c) else 0

# Dotted red outline around the right half, where units can't be placed. The top edge
# follows the raised ground of the top row, stepping where its height changes.
func _draw_enemy_side_box() -> void:
	var left := _cell_pos(Vector2i(HALF_COLS, 0)).x
	var right := _grid_size().x / 2.0
	var bottom := _grid_size().y / 2.0
	var points: Array[Vector2] = [Vector2(left, bottom)]
	for x in range(HALF_COLS, GRID_COLS):
		var top := _surface_rect(Vector2i(x, 0))
		points.append(top.position)
		points.append(Vector2(top.end.x, top.position.y))
	points.append(Vector2(right, bottom))
	points.append(points[0])
	for i in points.size() - 1:
		if points[i] != points[i + 1]:
			_overlay.draw_dashed_line(points[i], points[i + 1], ENEMY_SIDE_LINE, 1.0, ENEMY_SIDE_DASH)
