extends Node2D
class_name Grid

const GRID_COLS := 51
const GRID_ROWS := 51
const CELL_SIZE := 64
const GRID_OFFSET := Vector2(0, -30)  # shift from screen center
const GRID_LINE := Color(1, 1, 1, 0.5)
const HIGHLIGHT_FILL := Color(0.2, 0.9, 0.3, 0.3)
const HIGHLIGHT_LINE := Color(0.2, 0.9, 0.3, 1.0)
# Adjacency bonus area while placing a building (see set_effect_area): a fill with an outline
# around its border, and the buildings giving or getting the bonus marked more strongly.
const EFFECT_FILL := Color(1.0, 0.85, 0.2, 0.2)
const EFFECT_LINE := Color(1.0, 0.85, 0.2, 0.9)
const EFFECT_LINE_WIDTH := 2.0
const EFFECT_MARK_FILL := Color(1.0, 0.85, 0.2, 0.3)
const EFFECT_MARK_INSET := 4.0  # px a marked building's outline sits inside its cell
const SELECT_LINE := Color.WHITE  # outline of the selected building's cell
const SELECT_LINE_WIDTH := 2.0
const EXPLORABLE_OUTLINE := Color(1, 1, 1, 0.9)
const EXPLORE_COST_FONT: Font = preload("res://assets/desc_font.tres")
const EXPLORE_COST_FONT_SIZE := 16.0
const NO_CELL := Vector2i(-1, -1)
# A fresh map starts with the cells within this Chebyshev distance of the center explored
# (1: the 3x3 around it).
const START_RADIUS := 1
# The start region always has at least this many flat (elevation 0) cells.
const START_FLAT_CELLS := 3
# Forest (tree) cells the start region always has, each a forest running outward (see generate_terrain).
const START_FORESTS := 2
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
# Terrain. The battlefield (BattleGrid) is laid out from this map as it stands, with the
# same art.
# Terrain height: each cell is 0..MAX_ELEVATION, within 1 of all 8 neighbors, and drawn
# ELEVATION_STEP px higher per level, with a cliff face showing below its south edge.
const MAX_ELEVATION := 2
const ELEVATION_STEP := 16
const CLIFF_COLOR := Color("8f563b")  # e.g. for elevation icons
# The front cliff face below raised ground: one row of CLIFF_FACE_TEX per level, each
# ELEVATION_STEP tall plus a foot (the texture's bottom px) that the next row down covers, or
# the last one lays over the ground in front; CELL_SIZE + 2 * RIDGE_SIDE_OUTSET wide (see
# draw_cliff_face).
const CLIFF_FACE_TEX := preload("res://assets/map/cliff-face-68x17-export.png")
# Edge strips along the far, left and right sides of raised ground, where it drops to a lower
# neighbor, just inside the ground (outer side on its edge). Each is drawn as a left edge
# (outer side at x = 0, CELL_SIZE tall), stretched along the cell's side; mirrored for right
# edges and transposed (outer side up) for far edges.
const RIDGE_TEXS: Array[Texture2D] = [
	preload("res://assets/map/cliffedge64.png")
]
# The ground texture stops this many px short of a far (top) side that gets a cliff edge
# strip, so no grass shows beyond the strip (see ridge_trimmed).
const RIDGE_TRIM := 2
# Left and right cliff edge strips sit this many px further out, over the cell's edge.
const RIDGE_SIDE_OUTSET := 2
# Terrain amounts are given as densities: how many per 100 cells of map (min, max), so they
# scale with the map's size (see _count_for).
# Random terrain: this many hills per 100 cells, each this many cells across in radius (min, max).
const HILL_DENSITY := Vector2(20, 20)
const HILL_RADIUS := Vector2(0.5, 1)
# Random trees: this many clusters per 100 cells, of this many cells each (min, max).
# Nothing can be built on a tree cell.
const TREE_TEX := preload("res://assets/map/tree64.png")
const TREE_DENSITY := Vector2(15, 15)
const TREE_CLUSTER_SIZE := Vector2i(1, 3)
const TREE_SORT_NUDGE := 0.01  # see set_trees
# Forests being chopped (see chops): an axe, then the turns left, centered on the cell.
# Rivers: this many per 100 cells, each a winding stream of flat (elevation 0) ground,
# starting at the map edge and running until it reaches the far edge or is blocked. Each has
# a flow direction (inward from the edge) it never turns against: it meanders sideways at
# most RIVER_MAX_SIDE_RUN cells in a row, then carries on with the flow. Nothing can be built
# on water. A river ends before any cell that would cut the dry ground in two.
const WATER_TEX := preload("res://assets/map/water64.png")
# Shore strips, drawn inside water along each side bordering dry ground (see draw_shores): a sprite sheet of WATER_EDGE_WIDTH px wide frames side by side, each a right
# edge (water on its left, grass on its right) CELL_SIZE tall. The frames loop at
# WATER_EDGE_FPS, every shore (in the town and on the battlefield) showing the same one.
const WATER_EDGE_TEX := preload("res://assets/map/water-grass-edge.png")
const WATER_EDGE_WIDTH := 6
const WATER_EDGE_FPS := 4.0
const RIVER_DENSITY := Vector2(5, 5)
const RIVER_STRAIGHTNESS := 0.6  # chance a river keeps its direction at each cell (if it can)
const RIVER_MAX_SIDE_RUN := 2
# The start region's river always runs out to the map edge; see _spring_river.
const SPRING_RIVER_TRIES := 20
# generate_terrain with a progress callback hands control back for a frame once a step has
# run this long, so a progress bar can redraw.
const GEN_FRAME_BUDGET_USEC := 16000
# Share of generate_terrain's progress reached after the elevation (incl. start hill and
# flattening) and after the rivers; the trees finish it.
const GEN_PROGRESS_ELEVATION := 0.05
const GEN_PROGRESS_WATER := 0.98
const DIRS4: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
# Explorable (not yet explored) ground is shown faded to this much toward the background.
const FOG_ALPHA := 0.5

var tiles: Dictionary = {}  # Vector2i -> Tile
var explored: Dictionary = {}  # Vector2i -> true
# Elevation per cell, row-major (index y * GRID_COLS + x).
var elevation: Array[int] = []
var trees: Dictionary = {}  # Vector2i -> Node2D: the tree on each tree cell (in _object_layer)
var features: Dictionary = {}  # Vector2i -> Node2D: the map feature on its cell (see FeatureData), in _object_layer
var water: Dictionary = {}  # Vector2i -> true for each water cell
# The player's deployed units (GameState.battle_units), shown where they'll stand on the
# battlefield: battle cell (BattleGrid.SUBDIV per map cell each way) -> Unit. The town can
# move them (see move_units) as the battlefield can.
var units: Dictionary = {}
# Tiles and trees. They're y-sorted in their own layer: a y-sorted node sorts itself at its
# origin (the grid's center), which would hide those above the center under the ground.
var _object_layer := Node2D.new()
# One per row (but the top one), in _object_layer: redraws the ground of each cell standing
# higher than the cell above it, y-sorted so it covers tiles and trees in the row above.
var _lips: Array[Node2D] = []
# Drawn above everything: the explore costs (raised ground would otherwise hide them).
var _overlay := Node2D.new()
# Laid over explorable ground so it fades toward the background.
var _fog := Color(RenderingServer.get_default_clear_color(), FOG_ALPHA)
# Gold cost to explore a cell, supplied by the owning scene (e.g. town.gd).
var explore_cost_fn: Callable
var _pan := Vector2.ZERO
var _panning := false
var _shore_frame := -1  # the shore frame last drawn (see water_edge_frame)
# The selected building's cell (outlined), or NO_CELL.
var selected_cell := NO_CELL:
	set(value):
		if selected_cell != value:
			selected_cell = value
			_overlay.queue_redraw()
var _effect_cells := {}  # Vector2i -> true: the adjacency bonus area shown, see set_effect_area
var _effect_marks := {}  # Vector2i -> true: buildings marked in it
var _gen_progress_fn: Callable  # generate_terrain's progress callback while it runs
var _gen_yield_usec := 0  # when generation last handed back a frame
# Cell drawn as the drop target, or NO_CELL for none.
var highlight_cell := NO_CELL:
	set(value):
		if highlight_cell != value:
			highlight_cell = value
			_redraw_ground()

# Grid lines are only drawn while a card is being dragged, and only on explored cells.
var show_lines := false:
	set(value):
		if show_lines != value:
			show_lines = value
			_redraw_ground()
# While set (a building's card id), grid lines only go on cells it can go on (see can_build).
var lines_build_card := "":
	set(value):
		if lines_build_card != value:
			lines_build_card = value
			_redraw_ground()

func _init() -> void:
	elevation.resize(GRID_COLS * GRID_ROWS)  # all 0 (flat)

func _ready() -> void:
	_object_layer.y_sort_enabled = true
	add_child(_object_layer)
	for row in range(1, GRID_ROWS):
		var lip := Node2D.new()
		# Sorts after tiles and trees in the row above, before those in this row (their
		# position is their cell's top-left).
		lip.position.y = _cell_pos(Vector2i(0, row)).y - CELL_SIZE / 2.0
		lip.draw.connect(_draw_lip.bind(lip, row))
		_object_layer.add_child(lip)
		_lips.append(lip)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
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

# A cell's ground as drawn: its flat square raised by its elevation.
func _surface_rect(c: Vector2i) -> Rect2:
	return Rect2(_cell_pos(c) - Vector2(0.0, lift_of(c)), Vector2(CELL_SIZE, CELL_SIZE))

# Screen-space center of a cell's (raised) ground, following pan and zoom.
func cell_screen_center(c: Vector2i) -> Vector2:
	return get_global_transform_with_canvas() * _surface_rect(c).get_center()

func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < GRID_COLS and c.y < GRID_ROWS

# Cell whose ground is drawn under a global position, or NO_CELL if outside the grid.
func cell_at(global_pos: Vector2) -> Vector2i:
	var local := (global_pos - global_position) / scale.x + _grid_size() / 2.0
	var c := Vector2i((local / CELL_SIZE).floor())
	# Raised ground reaches up over the rows above it, and is drawn on top of them, so a
	# (drawn) cell further down wins where it covers the point; the lowest row is drawn last.
	for dy in range(_max_lift_rows(), 0, -1):
		var below := c + Vector2i(0, dy)
		if in_bounds(below) and _is_drawn(below) and local.y >= below.y * CELL_SIZE - lift_of(below):
			return below
	return c if in_bounds(c) else NO_CELL

# How many rows up the highest ground can reach over.
func _max_lift_rows() -> int:
	return ceili(float(MAX_ELEVATION * ELEVATION_STEP) / CELL_SIZE)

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

# Explored or explorable: the cells whose ground is drawn (explorable ones faded).
func _is_drawn(c: Vector2i) -> bool:
	return explored.has(c) or can_explore(c)

func explore(c: Vector2i) -> void:
	if explored.has(c):
		return
	explored[c] = true
	_explored_changed()

# The region around the center (see START_RADIUS), revealed on a fresh map.
static func start_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var center := Vector2i(GRID_COLS, GRID_ROWS) / 2
	for dx in range(-START_RADIUS, START_RADIUS + 1):
		for dy in range(-START_RADIUS, START_RADIUS + 1):
			out.append(center + Vector2i(dx, dy))
	return out

# Loads explored cells, or reveals the start region on a fresh map.
func load_explored(data: Array) -> void:
	explored.clear()
	if data.is_empty():
		for c in start_cells():
			explored[c] = true
	else:
		for e in data:
			explored[Vector2i(e["x"], e["y"])] = true
	_explored_changed()

func _explored_changed() -> void:
	_update_trees()
	_redraw_ground()

func explored_to_state() -> Array:
	var out: Array = []
	for c in explored:
		out.append({"x": c.x, "y": c.y})
	return out

func has_tile(c: Vector2i) -> bool:
	return tiles.has(c)

func has_tree(c: Vector2i) -> bool:
	return trees.has(c)

func has_water(c: Vector2i) -> bool:
	return water.has(c)

# An explored, dry, treeless cell with no tile yet; for card_id, also the kind of cell its
# "placement" names, if any (a GameState.TERRAIN_NAMES kind, e.g. Farms next to water). A
# "forest" placement (Lumber Camps) goes on a forest instead.
func can_build(c: Vector2i, card_id := "") -> bool:
	if not is_explored(c) or has_tile(c) or has_water(c):
		return false
	var placement: String = CardData.get_all().get(card_id, {}).get("placement", "")
	if placement == "forest":
		return has_tree(c)
	return not has_tree(c) and (placement == "" or GameState.cell_is(c, placement))

func place_tile(c: Vector2i, card_id: String, workers := 0) -> void:
	var tile := Tile.new()
	tile.tile_size = CELL_SIZE
	tile.cell = c
	tile.card_id = card_id
	tile.workers = workers
	tile.show_workers = true
	tile.position = _cell_pos(c)
	tile.lift = lift_of(c)
	_object_layer.add_child(tile)
	tiles[c] = tile
	_update_trees()
	_overlay.queue_redraw()  # explore costs can depend on the buildings (e.g. Scout Camps)

# Shows the deployed units data (GameState.battle_units: [{"x", "y", "card_id", ...}], battle
# cells), replacing those shown.
func load_units(data: Array) -> void:
	for u: Unit in units.values():
		u.queue_free()
	units.clear()
	for d: Dictionary in data:
		var c := Vector2i(int(d["x"]), int(d["y"]))
		var m := BattleGrid.map_cell_of(c)
		var unit := Unit.new()
		unit.cell_size = BattleGrid.CELL_SIZE
		unit.cell = c
		unit.card_id = str(d["card_id"])
		unit.hold_post = float(d.get("hold", 0.0)) > 0.0
		_object_layer.add_child(unit)
		_stand(unit, c)
		units[c] = unit

# Puts unit on battle cell c's ground (doesn't change `units`).
func _stand(unit: Unit, c: Vector2i) -> void:
	var m := BattleGrid.map_cell_of(c)
	unit.cell = c
	unit.position = _cell_pos(m) + Vector2(c - m * BattleGrid.SUBDIV) * BattleGrid.CELL_SIZE
	unit.lift = lift_of(m)
	unit.z_index = 0

# Moves deployed units to new battle cells (moves: Unit -> cell), all at once, so they can
# trade places.
func move_units(moves: Dictionary) -> void:
	for u: Unit in moves:
		units.erase(u.cell)
	for u: Unit in moves:
		_stand(u, moves[u])
		units[u.cell] = u

# The deployed units as GameState.battle_units stores them.
func units_to_state() -> Array:
	var out: Array = []
	for c: Vector2i in units:
		var u: Unit = units[c]
		out.append({"x": c.x, "y": c.y, "card_id": u.card_id, "hold": 1.0 if u.hold_post else 0.0})
	return out

# The deployed unit standing (on its raised ground) at global_pos, or null; the lowest on
# screen (drawn on top) wins.
func unit_at(global_pos: Vector2) -> Unit:
	var p := to_local(global_pos)
	var best: Unit = null
	for u: Unit in units.values():
		var size := Vector2(BattleGrid.CELL_SIZE, BattleGrid.CELL_SIZE)
		if Rect2(u.position - Vector2(0.0, u.lift), size).has_point(p):
			if best == null or u.position.y > best.position.y:
				best = u
	return best

# The battle cell of town cell m under global_pos (clamped to m's ground).
func battle_cell_at(m: Vector2i, global_pos: Vector2) -> Vector2i:
	var p := to_local(global_pos) - _surface_rect(m).position
	var i := (p / BattleGrid.CELL_SIZE).floor()
	var top := BattleGrid.SUBDIV - 1
	return m * BattleGrid.SUBDIV + Vector2i(clampi(int(i.x), 0, top), clampi(int(i.y), 0, top))

# The battle cell a unit deployed on map cell m would stand on: the free one (no deployed unit
# but `ignore`, e.g. the one being moved) of its BattleGrid.SUBDIV x SUBDIV nearest
# global_pos. NO_CELL if m isn't explored, dry ground, or has no free battle cell.
func deploy_cell(m: Vector2i, global_pos: Vector2, ignore: Unit = null) -> Vector2i:
	if m == NO_CELL or not is_explored(m) or has_water(m):
		return NO_CELL
	var p := to_local(global_pos)
	var ground := _surface_rect(m)
	var best := NO_CELL
	var best_d := INF
	for dy in BattleGrid.SUBDIV:
		for dx in BattleGrid.SUBDIV:
			var c := m * BattleGrid.SUBDIV + Vector2i(dx, dy)
			if units.has(c) and units[c] != ignore:
				continue
			var center := ground.position + (Vector2(dx, dy) + Vector2(0.5, 0.5)) * BattleGrid.CELL_SIZE
			var d := center.distance_squared_to(p)
			if d < best_d:
				best = c
				best_d = d
	return best

func load_tiles(data: Array) -> void:
	for t in data:
		place_tile(Vector2i(t["x"], t["y"]), t["card_id"], int(t.get("workers", 0)))

func tiles_to_state() -> Array:
	var out: Array = []
	for c in tiles:
		out.append({"x": c.x, "y": c.y, "card_id": tiles[c].card_id, "workers": tiles[c].workers})
	return out

# Workers in the building on cell c (0 if none, or no building).
func workers_at(c: Vector2i) -> int:
	return tiles[c].workers if tiles.has(c) else 0

# Whether the building on cell c has room for another worker.
func has_worker_slot(c: Vector2i) -> bool:
	return tiles.has(c) and tiles[c].workers < CardData.worker_slots(tiles[c].card_id)

func set_workers(c: Vector2i, n: int) -> void:
	if tiles.has(c):
		tiles[c].workers = n

func elevation_at(c: Vector2i) -> int:
	return elevation[c.y * GRID_COLS + c.x]

# How far a cell's ground, and anything standing on it, is drawn above the flat map.
func lift_of(c: Vector2i) -> float:
	return float(elevation_at(c) * ELEVATION_STEP)

func _level_or_flat(c: Vector2i) -> int:
	return elevation_at(c) if in_bounds(c) else 0

# Random hills, rivers and trees for a new map. The start region always has some of each:
# a raised cell (and at least START_FLAT_CELLS flat ones), a river and START_FORESTS forests,
# each starting on one of its edge cells and running outward. Other rivers and trees keep off the
# start region, and all of them off any placed tiles (from saves made before terrain existed).
# With a progress callback (called with 0..1), this is a coroutine that spreads the work over
# frames: await it. Without one it runs to completion before returning.
func generate_terrain(progress: Callable = Callable()) -> void:
	_gen_progress_fn = progress
	_gen_yield_usec = Time.get_ticks_usec()
	var start := start_cells()
	var keep_clear := {}
	for c in start:
		keep_clear[c] = true
	for c in tiles:
		keep_clear[c] = true
	generate_elevation()
	var hill := _start_hill(start)
	_flatten_start(start, hill)
	await _gen_progress(GEN_PROGRESS_ELEVATION)
	# The river and forests begin on the start region's edge, so they have room to grow out.
	var edge := start.filter(func(c: Vector2i) -> bool:
		return c != hill and not tiles.has(c) and distance_from_center(c) == START_RADIUS)
	await generate_water(keep_clear, NO_CELL if edge.is_empty() else edge.pick_random())
	edge = edge.filter(func(c: Vector2i) -> bool: return not has_water(c))
	edge.shuffle()
	var seeds: Array[Vector2i] = []
	seeds.assign(edge.slice(0, START_FORESTS))
	generate_trees(keep_clear, seeds)
	await _gen_progress(1.0)
	_gen_progress_fn = Callable()

# Reports generation progress (0..1) to generate_terrain's callback, if any, and waits a frame
# once the frame budget is spent. Returns at once when there's no callback.
func _gen_progress(fraction: float) -> void:
	if not _gen_progress_fn.is_valid():
		return
	_gen_progress_fn.call(fraction)
	if Time.get_ticks_usec() - _gen_yield_usec >= GEN_FRAME_BUDGET_USEC or fraction >= 1.0:
		await get_tree().process_frame
		_gen_yield_usec = Time.get_ticks_usec()

# A raised start cell: a random one already raised, or else one raised a level.
func _start_hill(start: Array) -> Vector2i:
	var raised := start.filter(func(c: Vector2i) -> bool: return elevation_at(c) > 0)
	if not raised.is_empty():
		return raised.pick_random()
	var c: Vector2i = start.pick_random()
	elevation[c.y * GRID_COLS + c.x] = 1  # its neighbors are flat (0), so slopes stay legal
	_elevation_changed()
	return c

# Lowers random raised start cells (never `hill`) to flat until at least START_FLAT_CELLS
# are. Their neighbors settle down around them, but nothing else becomes flat, and the hill
# stays at least 1 high.
func _flatten_start(start: Array, hill: Vector2i) -> void:
	var flat := start.filter(func(c: Vector2i) -> bool: return elevation_at(c) == 0).size()
	var raised := start.filter(func(c: Vector2i) -> bool: return c != hill and elevation_at(c) > 0)
	raised.shuffle()
	while flat < START_FLAT_CELLS and not raised.is_empty():
		var c: Vector2i = raised.pop_back()
		elevation[c.y * GRID_COLS + c.x] = 0
		flat += 1
	_elevation_changed()

# A random count for this map from a density (min, max per 100 cells), rounded.
func _count_for(density: Vector2) -> int:
	var count := density * GRID_COLS * GRID_ROWS / 100.0
	return randi_range(roundi(count.x), roundi(count.y))

# Loads saved elevation (row-major). Data of the wrong size leaves the map flat.
func set_elevation(data: Array) -> void:
	if data.size() == elevation.size():
		elevation.assign(data)
	_elevation_changed()

# Random rolling terrain: a few round hills, highest in the middle.
func generate_elevation() -> void:
	elevation.fill(0)
	for i in _count_for(HILL_DENSITY):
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
	for c in tiles:
		tiles[c].lift = lift_of(c)
	for c in trees:
		trees[c].queue_redraw()
	_redraw_ground()

# Redraws when the shores move on to their next frame (they're only drawn in _draw).
func _process(_delta: float) -> void:
	var frame := water_edge_frame()
	if frame != _shore_frame:
		_shore_frame = frame
		if not water.is_empty():
			queue_redraw()

func _redraw_ground() -> void:
	queue_redraw()
	for lip in _lips:
		lip.queue_redraw()
	_overlay.queue_redraw()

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

# Random rivers (see RIVER_DENSITY), none on keep_clear's cells. If a spring is given, the
# first river rises there instead (even inside keep_clear) and runs out to the map edge (see
# _spring_river). Call after the elevation is set, before the trees. Reports progress while
# generate_terrain runs with a callback (then await it).
func generate_water(keep_clear: Dictionary = {}, spring := NO_CELL) -> void:
	var cells := {}
	var count := _count_for(RIVER_DENSITY)
	if spring != NO_CELL:
		# No connectivity check needed: it's the first river, and a stream that never flows
		# backward, running from inland to the edge, can't wall off any ground by itself.
		for c in _spring_river(spring, keep_clear):
			cells[c] = true
			elevation[c.y * GRID_COLS + c.x] = 0
		_elevation_changed()  # settles the ground around its valley
		count -= 1
	for i in count:
		for c in _river_path(cells, keep_clear):
			if not _stays_connected(cells, c):
				break  # stop here rather than leave a piece cut off from the rest
			cells[c] = true
		await _gen_progress(lerpf(GEN_PROGRESS_ELEVATION, GEN_PROGRESS_WATER, float(i + 1) / count))
	set_water(cells.keys())

# A river from `spring` out to the map edge, flowing away from the map's center and carving
# through any raised ground on the way (the caller flattens its cells). Only keep_clear's
# cells (e.g. placed tiles) can block it; it's retried up to SPRING_RIVER_TRIES times, and
# the longest attempt kept if none gets there.
func _spring_river(spring: Vector2i, keep_clear: Dictionary) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	for i in SPRING_RIVER_TRIES:
		var path: Array[Vector2i] = [spring]
		var flow: Vector2i = _outward(spring).pick_random()
		_river_walk(path, flow, {}, keep_clear, true)
		if not in_bounds(path.back() + flow):
			return path
		if path.size() > best.size():
			best = path
	return best

# A random walk of flat cells (4-directional, no cell twice, none in keep_clear, none on or
# next to `taken`, so rivers don't merge into longer ones) from a random flat cell on the map
# edge, flowing inward (see _river_walk). Empty if there's no free flat edge cell.
func _river_path(taken: Dictionary, keep_clear: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var edge: Array[Vector2i] = []
	for y in GRID_ROWS:
		for x in GRID_COLS:
			var c := Vector2i(x, y)
			if _inward(c).size() > 0 and _river_can_enter(c, taken, keep_clear):
				edge.append(c)
	if edge.is_empty():
		return out
	var cur: Vector2i = edge.pick_random()
	out.append(cur)
	return _river_walk(out, _inward(cur).pick_random(), taken, keep_clear)

# Extends a river from its last cell, heading `flow` first, until it reaches the map edge
# ahead (the next cell with the flow is off the map) or is blocked. Each step goes with the
# flow or to one side, never against it, and at most RIVER_MAX_SIDE_RUN steps to the side in
# a row; it tends to keep its last direction (RIVER_STRAIGHTNESS). With `carve`, raised
# ground doesn't block it.
func _river_walk(out: Array[Vector2i], flow: Vector2i, taken: Dictionary, keep_clear: Dictionary, carve := false) -> Array[Vector2i]:
	var cur: Vector2i = out.back()
	var dir := flow
	var side_run := 0
	while in_bounds(cur + flow):
		var options: Array[Vector2i] = []
		for d in DIRS4:
			if d == -flow or (d != flow and side_run >= RIVER_MAX_SIDE_RUN):
				continue
			var n := cur + d
			if in_bounds(n) and _river_can_enter(n, taken, keep_clear, carve) and not out.has(n):
				options.append(d)
		if options.is_empty():
			break
		if not (options.has(dir) and randf() < RIVER_STRAIGHTNESS):
			dir = options.pick_random()
		side_run = 0 if dir == flow else side_run + 1
		cur += dir
		out.append(cur)
	return out

# The directions leading away from the map's center from c (all four at the center itself).
static func _outward(c: Vector2i) -> Array[Vector2i]:
	var off := c - Vector2i(GRID_COLS, GRID_ROWS) / 2
	if off == Vector2i.ZERO:
		return DIRS4.duplicate()
	var out: Array[Vector2i] = []
	for d in DIRS4:
		if d.x * off.x + d.y * off.y > 0:
			out.append(d)
	return out

func _river_can_enter(c: Vector2i, taken: Dictionary, keep_clear: Dictionary, carve := false) -> bool:
	return (carve or elevation_at(c) == 0) and not keep_clear.has(c) and not _near(taken, c)

# The directions pointing into the map from c: those whose opposite neighbor is off the map
# (empty unless c is on the edge; two at a corner).
static func _inward(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in DIRS4:
		var back := c - d
		if back.x < 0 or back.y < 0 or back.x >= GRID_COLS or back.y >= GRID_ROWS:
			out.append(d)
	return out

# Whether c is one of `cells` or a 4-neighbor of one.
static func _near(cells: Dictionary, c: Vector2i) -> bool:
	if cells.has(c):
		return true
	for d in DIRS4:
		if cells.has(c + d):
			return true
	return false

# Whether the cells outside `blocked` stay 4-connected with `extra` blocked too.
func _stays_connected(blocked: Dictionary, extra: Vector2i) -> bool:
	var open := GRID_COLS * GRID_ROWS - blocked.size() - 1
	var start := NO_CELL
	for y in GRID_ROWS:
		for x in GRID_COLS:
			var c := Vector2i(x, y)
			if c != extra and not blocked.has(c):
				start = c
				break
		if start != NO_CELL:
			break
	if start == NO_CELL:
		return true
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d in DIRS4:
			var n: Vector2i = c + d
			if in_bounds(n) and n != extra and not blocked.has(n) and not seen.has(n):
				seen[n] = true
				queue.append(n)
	return seen.size() == open

func set_water(cells: Array) -> void:
	water.clear()
	for c in cells:
		water[c] = true
	_redraw_ground()

func water_to_state() -> Array:
	var out: Array = []
	for c in water:
		out.append({"x": c.x, "y": c.y})
	return out

func load_water(data: Array) -> void:
	var cells: Array[Vector2i] = []
	for w in data:
		var c := Vector2i(int(w["x"]), int(w["y"]))
		if in_bounds(c):
			cells.append(c)
	set_water(cells)

# Random clusters of trees, each grown cell by cell from a random start, on dry ground
# outside keep_clear. The first clusters grow from the seeds (dry cells) instead, if given, even
# inside keep_clear, and out of it.
func generate_trees(keep_clear: Dictionary = {}, seeds: Array[Vector2i] = []) -> void:
	var cells := {}
	for i in maxi(_count_for(TREE_DENSITY), seeds.size()):
		var start := Vector2i(randi() % GRID_COLS, randi() % GRID_ROWS)
		if i < seeds.size():
			start = seeds[i]
		elif cells.has(start) or has_water(start) or keep_clear.has(start):
			continue
		cells[start] = true
		var cluster: Array[Vector2i] = [start]
		var want := randi_range(TREE_CLUSTER_SIZE.x, TREE_CLUSTER_SIZE.y)
		var tries := 0
		while cluster.size() < want and tries < want * 10:
			tries += 1
			var c: Vector2i = cluster.pick_random() + DIRS4.pick_random()
			if in_bounds(c) and not cells.has(c) and not has_water(c) and not keep_clear.has(c):
				cells[c] = true
				cluster.append(c)
	set_trees(cells.keys())

# Replaces the trees with one on each of these cells.
func set_trees(cells: Array) -> void:
	for c in trees:
		trees[c].queue_free()
	trees.clear()
	for c in cells:
		var tree := Node2D.new()
		# Same position as a tile on that cell, so the y-sort layers them alike, but a hair
		# higher, so anything on the cell is drawn in front of its tree.
		tree.position = _cell_pos(c) - Vector2(0.0, TREE_SORT_NUDGE)
		tree.draw.connect(_draw_tree.bind(tree, c))
		_object_layer.add_child(tree)
		trees[c] = tree
	_update_trees()

# Takes the tree off cell c (a chopped forest).
func remove_tree(c: Vector2i) -> void:
	if trees.has(c):
		trees[c].queue_free()
		trees.erase(c)
	_overlay.queue_redraw()

# Trees show on explored ground, faded on explorable ground, and not at all elsewhere; under a
# building too (a Lumber Camp's forest), sorted just behind it (see TREE_SORT_NUDGE).
func _update_trees() -> void:
	for c in trees:
		var tree: Node2D = trees[c]
		tree.visible = _is_drawn(c)  # under a building too (a Lumber Camp stands in its forest)
		tree.modulate.a = 1.0 if explored.has(c) else FOG_ALPHA
	for c in features:  # the same, but hidden under a building
		var feature: Node2D = features[c]
		feature.visible = _is_drawn(c) and not tiles.has(c)
		feature.modulate.a = 1.0 if explored.has(c) else FOG_ALPHA

# Replaces the map features with data's ([{"x", "y", "id"}], see GameState.town_features):
# each its sprite in the middle of its cell, sorted like a tree.
func load_features(data: Array) -> void:
	for c in features:
		features[c].queue_free()
	features.clear()
	for f in data:
		var c := Vector2i(int(f["x"]), int(f["y"]))
		if not in_bounds(c):
			continue
		var node := Node2D.new()
		node.position = _cell_pos(c) - Vector2(0.0, TREE_SORT_NUDGE)
		node.draw.connect(_draw_feature.bind(node, c, FeatureData.sprite(str(f["id"]))))
		_object_layer.add_child(node)
		features[c] = node
	_update_trees()

# Takes the feature off cell c (claimed or harvested).
func remove_feature(c: Vector2i) -> void:
	if features.has(c):
		features[c].queue_free()
		features.erase(c)

func _draw_feature(node: Node2D, c: Vector2i, tex: Texture2D) -> void:
	var at := (Vector2(CELL_SIZE, CELL_SIZE) - tex.get_size()) / 2.0
	node.draw_texture(tex, Vector2(at.x, at.y + TREE_SORT_NUDGE - lift_of(c)))

func trees_to_state() -> Array:
	var out: Array = []
	for c in trees:
		out.append({"x": c.x, "y": c.y})
	return out

func load_trees(data: Array) -> void:
	var cells: Array[Vector2i] = []
	for t in data:
		var c := Vector2i(int(t["x"]), int(t["y"]))
		if in_bounds(c):
			cells.append(c)
	set_trees(cells)

# The tree on its cell's (raised) ground.
func _draw_tree(tree: Node2D, c: Vector2i) -> void:
	tree.draw_texture(TREE_TEX, Vector2(0.0, TREE_SORT_NUDGE - lift_of(c)))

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

# The current view: how far it's panned and its zoom (e.g. for the battlefield to start from,
# see BattleGrid.set_view).
func get_view() -> Dictionary:
	return {"pan": _pan, "zoom": scale.x}

func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var new_scale := clampf(scale.x * factor, ZOOM_MIN, ZOOM_MAX)
	var ratio := new_scale / scale.x
	scale = Vector2(new_scale, new_scale)
	# Keep the point under the cursor fixed.
	position = screen_pos + (position - screen_pos) * ratio
	# Explore-cost text counteracts scale to stay a constant screen size; redraw to match.
	_overlay.queue_redraw()
	_pan = position - _base_position()

func _ground_for(c: Vector2i) -> Texture2D:
	return ground_texture(c, water)

# A cell's ground texture, given the map's water cells: water or grass. The grass variant is
# random-looking but fixed per cell, so the ground doesn't reshuffle on redraw or reload.
# Shared with BattleGrid, which draws this map on the battlefield.
static func ground_texture(c: Vector2i, water_cells: Dictionary) -> Texture2D:
	if water_cells.has(c):
		return WATER_TEX
	return GRASS_TEXS[hash(c) % GRASS_TEXS.size()]

func _draw() -> void:
	# Row by row, top to bottom: raised ground overlaps the row above it, and a lower row's
	# ground stops short of the row above's cliff face, leaving it visible.
	for y in GRID_ROWS:
		for x in GRID_COLS:
			var c := Vector2i(x, y)
			if _is_drawn(c):
				_draw_surface(self, c)
				_draw_fog(self, c, 0.0)
		if y > 0:
			_draw_row_cliffs(y - 1)
		# Then the row's shores, and its cliff edges over them.
		for x in GRID_COLS:
			var c := Vector2i(x, y)
			if _is_drawn(c):
				var tint := Color(1, 1, 1, 1.0 if explored.has(c) else FOG_ALPHA)
				draw_shores(self, Transform2D.IDENTITY, c, _surface_rect(c), water, tint)
		for x in GRID_COLS:
			var c := Vector2i(x, y)
			if _is_drawn(c):
				_draw_ridges(self, Transform2D.IDENTITY, c)
	_draw_row_cliffs(GRID_ROWS - 1)
	_draw_edges()

# The cliff faces of a row, once the ground of the row below is down: cut to the part that
# ground leaves showing, their foot over it (see CLIFF_FACE_TEX). They reach a little past
# their sides, over lower neighbors' ground.
func _draw_row_cliffs(row: int) -> void:
	for x in GRID_COLS:
		var c := Vector2i(x, row)
		if _is_drawn(c):
			var shown := _cliff_shown(c)
			_draw_cliff(self, c, shown)
			_draw_cliff_fog(self, c, shown)
	if highlight_cell != NO_CELL:
		_draw_highlight(self, highlight_cell)

# A lip: the ground of each cell in `row` that stands higher than the cell above it, drawn
# exactly as the ground below it so it only shows where it covers a tile or tree.
func _draw_lip(lip: Node2D, row: int) -> void:
	var xf := Transform2D(0.0, -lip.position)  # draw in grid coordinates
	lip.draw_set_transform_matrix(xf)
	for x in GRID_COLS:
		var c := Vector2i(x, row)
		if _has_lip(c):
			_draw_ground(lip, c, _cliff_shown(c))
	for x in GRID_COLS:
		var c := Vector2i(x, row)
		if _has_lip(c):
			_draw_ridges(lip, xf, c)
	if highlight_cell.y == row and _has_lip(highlight_cell):
		_draw_highlight(lip, highlight_cell)

# Whether a drawn cell stands higher than the cell above it, so its ground hides part of
# what stands there.
func _has_lip(c: Vector2i) -> bool:
	return c.y > 0 and _is_drawn(c) and lift_of(c) > lift_of(c + Vector2i.UP)

# How much of a cell's cliff face shows: the cell below's ground covers the rest (and isn't
# redrawn over a lip unless it's higher still, so a lip mustn't draw that part).
func _cliff_shown(c: Vector2i) -> float:
	var below := c + Vector2i.DOWN
	if not in_bounds(below) or not _is_drawn(below):
		return INF
	return maxf(0.0, lift_of(c) - lift_of(below))

# A cell's cliff face and ground onto ci, the cliff cut to its top `max_cliff` px; fogged
# if the cell isn't explored yet.
func _draw_ground(ci: CanvasItem, c: Vector2i, max_cliff := INF) -> void:
	_draw_cliff(ci, c, max_cliff)
	_draw_surface(ci, c)
	_draw_fog(ci, c, max_cliff)

# Fog over just a cell's cliff face (cut to its top `max_cliff` px), if it isn't explored yet.
func _draw_cliff_fog(ci: CanvasItem, c: Vector2i, max_cliff := INF) -> void:
	if not explored.has(c):
		var surface := _surface_rect(c)
		ci.draw_rect(Rect2(surface.position.x, surface.end.y, CELL_SIZE, minf(lift_of(c), max_cliff)), _fog)

# Fog over a cell's ground and cliff face (cut to its top `max_cliff` px), if it isn't
# explored yet. Trimmed like the ground (see ridge_trimmed), so the lower ground showing past
# a far cliff edge isn't fogged.
func _draw_fog(ci: CanvasItem, c: Vector2i, max_cliff := INF) -> void:
	if not explored.has(c):
		var rect := ridge_trimmed(_surface_rect(c), elevation_at(c), _level_or_flat(c + Vector2i.UP))
		rect.size.y += minf(lift_of(c), max_cliff)
		ci.draw_rect(rect, _fog)

# The cliff face below a raised cell's ground, cut to its top `max_h` px (see
# draw_cliff_face).
func _draw_cliff(ci: CanvasItem, c: Vector2i, max_h := INF) -> void:
	var level := elevation_at(c)
	draw_cliff_face(ci, _surface_rect(c), level, max_h,
			_level_or_flat(c + Vector2i.LEFT) < level, _level_or_flat(c + Vector2i.RIGHT) < level)

# The front cliff face below raised ground (`surface`) onto ci: a row of CLIFF_FACE_TEX per
# level, down to the flat map, cut to its top `max_h` px, with the foot of the last row shown
# reaching past that. It reaches RIDGE_SIDE_OUTSET px past each side where the ground drops
# to that neighbor (under the side cliff edge), and is cut flush with the others. Shared with
# BattleGrid.
static func draw_cliff_face(ci: CanvasItem, surface: Rect2, levels: int, max_h: float,
		drops_left: bool, drops_right: bool) -> void:
	var h := minf(levels * ELEVATION_STEP, max_h)
	var outset := float(RIDGE_SIDE_OUTSET)
	var left := surface.position.x - (outset if drops_left else 0.0)
	var right := surface.end.x + (outset if drops_right else 0.0)
	var src_x := 0.0 if drops_left else outset
	var tex_h := float(CLIFF_FACE_TEX.get_height())
	var foot := tex_h - ELEVATION_STEP
	for i in levels:
		var y := i * ELEVATION_STEP
		if y >= h:
			break
		var row_h := minf(tex_h, h + foot - y)
		var dst := Rect2(left, surface.end.y + y, right - left, row_h)
		ci.draw_texture_rect_region(CLIFF_FACE_TEX, dst, Rect2(src_x, 0.0, right - left, row_h))

# A cell's ground onto ci: water or grass (see _ground_for), and grid lines on
# explored dry ground. Its edge strips are drawn separately (_draw_ridges), once the
# neighbors' ground is down.
func _draw_surface(ci: CanvasItem, c: Vector2i) -> void:
	var rect := _surface_rect(c)
	var ground := ridge_trimmed(rect, elevation_at(c), _level_or_flat(c + Vector2i.UP))
	draw_texture_part(ci, _ground_for(c), rect, ground)
	if show_lines and explored.has(c) and not has_water(c) and (lines_build_card == "" or can_build(c, lines_build_card)):
		ci.draw_rect(rect, GRID_LINE, false, 1.0)

func _draw_highlight(ci: CanvasItem, c: Vector2i) -> void:
	var rect := _surface_rect(c)
	ci.draw_rect(rect, HIGHLIGHT_FILL)
	ci.draw_rect(rect, HIGHLIGHT_LINE, false, 2.0)

# Edge strips (RIDGE_TEXS) just inside the far (top), left and right sides of a cell's
# ground that sit above the neighbor's. The near (bottom) side already shows as the cliff
# face. Beyond the map counts as flat, so raised ground at the border gets edges too. Faded
# for unexplored cells.
# xf: ci's transform to grid coordinates (the strips set their own and restore it).
func _draw_ridges(ci: CanvasItem, xf: Transform2D, c: Vector2i) -> void:
	var level := elevation_at(c)
	if level == 0:
		return
	var tint := Color(1, 1, 1, 1.0 if explored.has(c) else FOG_ALPHA)
	var surface := _surface_rect(c)
	var top_left := surface.position
	if _level_or_flat(c + Vector2i.UP) < level:
		# Transposed: the strip's width runs down the screen, its length to the right.
		var t := Transform2D(Vector2(0.0, 1.0), Vector2(1.0, 0.0), top_left)
		_draw_ridge(ci, xf * t, _ridge_for(c, 0), tint)
	if _level_or_flat(c + Vector2i.LEFT) < level:
		var t := Transform2D(Vector2(1.0, 0.0), Vector2(0.0, 1.0), top_left)
		_draw_ridge(ci, xf * t, _ridge_for(c, 1), tint, RIDGE_SIDE_OUTSET)
	if _level_or_flat(c + Vector2i.RIGHT) < level:
		var t := Transform2D(Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(surface.end.x, top_left.y))
		_draw_ridge(ci, xf * t, _ridge_for(c, 2), tint, RIDGE_SIDE_OUTSET)
	ci.draw_set_transform_matrix(xf)

# A cell's ground rect less RIDGE_TRIM px off its far (top) side if that gets a cliff edge
# strip (the ground at `level` drops to the neighbor there, at `up`; see _draw_ridges), so the
# lower ground behind shows past the strip. Not the left and right sides: nothing is drawn
# behind those, so the background would show. Shared with BattleGrid.
static func ridge_trimmed(rect: Rect2, level: int, up: int) -> Rect2:
	return rect.grow_side(SIDE_TOP, -RIDGE_TRIM) if level > up else rect

# The part of tex that would cover `part` if tex were stretched over all of `rect`, drawn over
# `part` (so trimming crops the texture rather than squashing it).
static func draw_texture_part(ci: CanvasItem, tex: Texture2D, rect: Rect2, part: Rect2) -> void:
	var k := tex.get_size() / rect.size
	ci.draw_texture_rect_region(tex, part, Rect2((part.position - rect.position) * k, part.size * k))

# Cell c drawn on its own onto ci in `rect` (e.g. in a stats panel), as the map draws it: its
# ground (trimmed under a far cliff edge); shores along sides that border dry ground (water),
# or the shore of each water neighbor just outside (dry ground); cliff edges where the ground
# drops to a neighbor (strips inside the top, left and right sides, the cliff face below the
# bottom); a grass edge on every other side, unless it's water; then `tree` over it (null for
# none). Returns how far the cliff face or bottom grass edge reaches below rect (0 if neither).
func draw_cell_alone(ci: CanvasItem, c: Vector2i, rect: Rect2, tree: Texture2D = null) -> float:
	var level := elevation_at(c)
	# Short of a far cliff edge, as on the map (see ridge_trimmed).
	draw_texture_part(ci, ground_texture(c, water), rect, ridge_trimmed(rect, level, _level_or_flat(c + Vector2i.UP)))
	var wet := has_water(c)
	draw_shores(ci, Transform2D.IDENTITY, c, rect, water)
	var edged := {}  # sides with a cliff edge, cliff face or shore
	for d: Vector2i in EDGE_DIRS:
		var n := c + d
		if level > _level_or_flat(n) or (wet and in_bounds(n) and not has_water(n)):
			edged[d] = true
		if not wet and has_water(n):
			# The neighbor's shore, facing this cell, in place of a grass edge.
			_draw_shore_strip(ci, Transform2D.IDENTITY, rect.get_center() + Vector2(d) * CELL_SIZE, -d)
			edged[d] = true
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	# Cliff edge strips, in the same frames as _draw_ridges.
	if level > _level_or_flat(c + Vector2i.UP):
		_draw_ridge(ci, Transform2D(Vector2(0, 1), Vector2(1, 0), rect.position), _ridge_for(c, 0), Color.WHITE)
	if level > _level_or_flat(c + Vector2i.LEFT):
		_draw_ridge(ci, Transform2D(Vector2(1, 0), Vector2(0, 1), rect.position), _ridge_for(c, 1), Color.WHITE, RIDGE_SIDE_OUTSET)
	if level > _level_or_flat(c + Vector2i.RIGHT):
		_draw_ridge(ci, Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2(rect.end.x, rect.position.y)), _ridge_for(c, 2), Color.WHITE, RIDGE_SIDE_OUTSET)
	# Grass edges, as _draw_edge (outside the cell).
	var half := CELL_SIZE / 2.0
	var strip := Rect2(half, -half, GRASS_EDGE_TEX.get_width(), CELL_SIZE)
	for d: Vector2i in EDGE_DIRS:
		if not edged.has(d) and not wet:
			ci.draw_set_transform(rect.get_center(), EDGE_DIRS[d][0], EDGE_DIRS[d][1])
			ci.draw_texture_rect(GRASS_EDGE_TEX, strip, false)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	var below_h := 0.0
	if not wet and has_water(c + Vector2i.DOWN):
		below_h = WATER_EDGE_WIDTH  # the shore below hangs below rect
	elif not edged.has(Vector2i.DOWN) and not wet:
		below_h = GRASS_EDGE_TEX.get_width()  # the bottom grass edge hangs below rect
	# Cliff face: down to the ground below, with its foot.
	var below := _level_or_flat(c + Vector2i.DOWN)
	if level > below:
		var drop := (level - below) * ELEVATION_STEP
		draw_cliff_face(ci, rect, level, drop, _level_or_flat(c + Vector2i.LEFT) < level, _level_or_flat(c + Vector2i.RIGHT) < level)
		below_h = drop + CLIFF_FACE_TEX.get_height() - ELEVATION_STEP
	if tree != null:
		ci.draw_texture_rect(tree, rect, false)
	return below_h

# One edge strip in its own frame (outer side on x = -outset, inner side toward +x, running
# CELL_SIZE down y), at 1:1 across and stretched along.
static func _draw_ridge(ci: CanvasItem, t: Transform2D, tex: Texture2D, tint: Color, outset := 0.0) -> void:
	var width := tex.get_width()
	ci.draw_set_transform_matrix(t)
	ci.draw_texture_rect(tex, Rect2(-outset, 0.0, width, CELL_SIZE), false, tint)

# Fixed per cell and side (0 far, 1 left, 2 right), like the grass.
func _ridge_for(c: Vector2i, side: int) -> Texture2D:
	return RIDGE_TEXS[hash(Vector3i(c.x, c.y, side)) % RIDGE_TEXS.size()]

# Shows an adjacency bonus area (cells, only those drawn) and marks buildings (marks) that give
# or get the bonus. Empty dictionaries hide it.
func set_effect_area(cells: Dictionary, marks: Dictionary) -> void:
	if cells == _effect_cells and marks == _effect_marks:
		return
	_effect_cells = cells
	_effect_marks = marks
	_overlay.queue_redraw()

func _draw_effect_area() -> void:
	for c: Vector2i in _effect_cells:
		if not _is_drawn(c):
			continue
		var rect := _surface_rect(c)
		_overlay.draw_rect(rect, EFFECT_FILL)
		# Outline only the area's border: sides whose neighbor is outside it.
		var corners := [rect.position, rect.position + Vector2(rect.size.x, 0), rect.end,
			rect.position + Vector2(0, rect.size.y)]
		var sides := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
		for i in 4:
			var n: Vector2i = c + sides[i]
			if not (_effect_cells.has(n) and _is_drawn(n)):
				_overlay.draw_line(corners[i], corners[(i + 1) % 4], EFFECT_LINE, EFFECT_LINE_WIDTH)
	for c: Vector2i in _effect_marks:
		var rect := _surface_rect(c).grow(-EFFECT_MARK_INSET)
		_overlay.draw_rect(rect, EFFECT_MARK_FILL)
		_overlay.draw_rect(rect, EFFECT_LINE, false, EFFECT_LINE_WIDTH)

func _draw_overlay() -> void:
	_draw_effect_area()
	if selected_cell != NO_CELL:
		_overlay.draw_rect(_surface_rect(selected_cell), SELECT_LINE, false, SELECT_LINE_WIDTH)
	if not explore_cost_fn.is_valid():
		return
	for x in GRID_COLS:
		for y in GRID_ROWS:
			var c := Vector2i(x, y)
			if can_explore(c):
				_draw_explore_cost(c)

# The food cost to reveal an explorable cell, centered on its ground.
func _draw_explore_cost(c: Vector2i) -> void:
	var rect := _surface_rect(c)
	var cost: int = explore_cost_fn.call(c)
	# Counteract the grid's zoom so the text reads at a constant screen size and offset.
	var font_size := EXPLORE_COST_FONT_SIZE / scale.x
	var baseline_offset := 4.0 / scale.x
	var pos := Vector2(rect.position.x, rect.position.y + rect.size.y / 2.0 + baseline_offset)
	_overlay.draw_string(EXPLORE_COST_FONT, pos, str(cost), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, Color.GRAY)

# Decorative grass lip around the drawn ground: on the sides of explorable cells that
# border hidden ground or the map edge (faint, at the edge of the explorable preview), and
# on explored cell sides at the map edge. None between explored and explorable cells.
# Purely visual: it lies over cells beyond but doesn't change what they allow.
func _draw_edges() -> void:
	var half := CELL_SIZE / 2.0
	var strip := Rect2(half, -half, GRASS_EDGE_TEX.get_width(), CELL_SIZE)
	var explorable: Dictionary = {}  # Vector2i -> true
	for c in explored:
		for d in EDGE_DIRS:
			var n: Vector2i = c + d
			if explored.has(n):
				continue
			if in_bounds(n):
				explorable[n] = true
			else:
				_draw_edge(c, d, strip, Color.WHITE)
	for e in explorable:
		for d in EDGE_DIRS:
			var n: Vector2i = e + d
			if explored.has(n) or explorable.has(n):
				continue
			_draw_edge(e, d, strip, Color(1, 1, 1, 0.5))
	draw_set_transform(Vector2.ZERO)

# Shore strips (WATER_EDGE_TEX) inside water cell c's ground, `rect`, along each side that
# borders dry ground (under any cliff edge or face of raised ground there), given the map's
# water cells, showing the current frame (water_edge_frame). Nothing for a dry cell. xf: ci's transform to grid coordinates (restored after). Shared with
# BattleGrid.
static func draw_shores(ci: CanvasItem, xf: Transform2D, c: Vector2i, rect: Rect2,
		water_cells: Dictionary, tint := Color.WHITE) -> void:
	if not water_cells.has(c):
		return
	var map := Rect2i(0, 0, GRID_COLS, GRID_ROWS)
	for d: Vector2i in EDGE_DIRS:
		var n := c + d
		if not map.has_point(n) or water_cells.has(n):
			continue
		_draw_shore_strip(ci, xf, rect.get_center(), d, tint)
	ci.draw_set_transform_matrix(xf)

# One shore strip inside the water cell centered on `center` (grid coordinates), along its
# side toward d, in the current frame. Leaves ci's transform set to its own.
static func _draw_shore_strip(ci: CanvasItem, xf: Transform2D, center: Vector2, d: Vector2i, tint := Color.WHITE) -> void:
	var half := CELL_SIZE / 2.0
	var strip := Rect2(half - WATER_EDGE_WIDTH, -half, WATER_EDGE_WIDTH, CELL_SIZE)
	var src := Rect2(water_edge_frame() * WATER_EDGE_WIDTH, 0, WATER_EDGE_WIDTH, CELL_SIZE)
	# Same turns as the grass lip: drawn as a right edge, mirrored or turned for the others.
	ci.draw_set_transform_matrix(xf * Transform2D(EDGE_DIRS[d][0], EDGE_DIRS[d][1], 0.0, center))
	ci.draw_texture_rect_region(WATER_EDGE_TEX, strip, src, tint)

# The shore frame showing now (see WATER_EDGE_TEX), going by the clock.
static func water_edge_frame() -> int:
	@warning_ignore("integer_division")  # whole frames only
	var frames: int = WATER_EDGE_TEX.get_width() / WATER_EDGE_WIDTH
	return int(Time.get_ticks_msec() / 1000.0 * WATER_EDGE_FPS) % frames

# Whether a cell at `level` gets a grass lip toward a neighbor at `neighbor_level`: not if
# it's water, nor where the ground drops to the neighbor (a cliff edge strip or the cliff
# face goes there, see _draw_ridges and _draw_cliff). Shared with BattleGrid.
static func grass_edge_shown(level: int, neighbor_level: int, is_water: bool) -> bool:
	return not is_water and level <= neighbor_level

# One grass lip on side d of cell c's (raised) ground, if it gets one (see grass_edge_shown).
func _draw_edge(c: Vector2i, d: Vector2i, strip: Rect2, tint: Color) -> void:
	if not grass_edge_shown(elevation_at(c), _level_or_flat(c + d), has_water(c)):
		return
	var center := _surface_rect(c).get_center()
	draw_set_transform(center, EDGE_DIRS[d][0], EDGE_DIRS[d][1])
	draw_texture_rect(GRASS_EDGE_TEX, strip, false, tint)
