extends Node2D
class_name BattleGrid

# The battlefield: the town map (Grid) as it stands, with a finer grid laid over it for the
# units. Each map cell (Grid.CELL_SIZE px) is SUBDIV x SUBDIV battle cells (CELL_SIZE px);
# the ground, trees and buildings are drawn per map cell, with the map's own art, in the
# same places as in the town, while units stand on, walk and fight across battle cells.
#
# Explored map cells are the player's side; explorable ones (unexplored, next to explored
# ground) are where enemies spawn, outlined in dotted red. Other map cells are neither drawn
# nor usable. Nothing can stand on or cross water; forest slows units walking through it and
# shields units standing in it (see Battle). Units can stand on and cross buildings, which
# turn see-through (BUILDING_UNDER_UNIT_ALPHA) while any unit is on their map cell.

const SUBDIV := 2
@warning_ignore("integer_division")
const CELL_SIZE := Grid.CELL_SIZE / SUBDIV
const GRID_COLS := Grid.GRID_COLS * SUBDIV
const GRID_ROWS := Grid.GRID_ROWS * SUBDIV
# Same placement on screen as the town map, so the two line up.
const GRID_OFFSET := Grid.GRID_OFFSET
const GRID_LINE := Color(1, 1, 1, 0.5)
const HIGHLIGHT_FILL := Color(0.2, 0.9, 0.3, 0.3)
const HIGHLIGHT_LINE := Color(0.2, 0.9, 0.3, 1.0)
const SELECTED_LINE := Color.WHITE
const HOVER_LINE := Color(1.0, 1.0, 1.0, 0.35)
const ENEMY_SIDE_LINE := Color(0.9, 0.2, 0.2, 1.0)
const ENEMY_SIDE_FILL := Color(0.9, 0.2, 0.2, 0.3)
const ENEMY_SIDE_DASH := 4.0
const NO_CELL := Vector2i(-1, -1)
# Terrain height (see Grid): ground, and units standing on it, are drawn ELEVATION_STEP px
# higher per level.
const MAX_ELEVATION := Grid.MAX_ELEVATION
const ELEVATION_STEP := Grid.ELEVATION_STEP
# See set_map: trees and buildings sort a hair above units on the same row.
const SORT_NUDGE := 0.01
# A building's opacity while a unit stands (or walks, or is dragged) on its map cell.
const BUILDING_UNDER_UNIT_ALPHA := 0.5
# A building enemies have looted this battle (see set_looted) is drawn darkened with this.
const LOOTED_TINT := Color(0.45, 0.38, 0.35)
const DIRS4: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const ENEMIES := preload("res://enemies.gd")
const ZOOM_MIN := 1.0 / 3.0
const ZOOM_MAX := 2.0
const ZOOM_STEP := 1.1
const ZOOM_INITIAL := Grid.ZOOM_INITIAL
# Trackpad two-finger scroll reports many small deltas per gesture rather than one
# discrete step, so it's converted to zoom via this exponent instead of ZOOM_STEP.
const ZOOM_SCROLL_SENSITIVITY := 0.02
const PAN_TO_TIME := 0.6  # seconds pan_to takes


var units: Dictionary = {}  # Vector2i -> Unit (player)
var enemies: Dictionary = {}  # Vector2i -> Unit (enemy)
# The map, per map cell (see map_cell_of). Elevation is row-major (y * Grid.GRID_COLS + x).
var _elevation: Array[int] = []
var _water: Dictionary = {}  # map cell -> true
var _trees: Dictionary = {}  # map cell -> Node2D: its tree (in _unit_layer)
var _features: Dictionary = {}  # map cell -> Node2D: its map feature (see FeatureData), in _unit_layer
var _buildings: Dictionary = {}  # map cell -> Tile (in _unit_layer)
var _looted: Dictionary = {}  # map cell -> true for each building looted this battle
var _player_land: Dictionary = {}  # map cell -> true: explored
var _enemy_land: Dictionary = {}  # map cell -> true: explorable
var _unit_layer := Node2D.new()
# One per map row (but the top one), in _unit_layer: redraws the ground of each map cell
# standing higher than the cell above it, y-sorted so it covers what stands in the row above.
var _lips: Array[Node2D] = []
# Drawn above the units: the enemy-side outline (raised ground would otherwise hide parts of it).
var _overlay := Node2D.new()
var _pan := Vector2.ZERO
var _panning := false
var _pan_tween: Tween = null  # see pan_to
var _shore_frame := -1  # the shore frame last drawn (see Grid.water_edge_frame)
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

# The selected cell (empty ground or part of a building, see Battlefield), drawn outlined, or
# NO_CELL for none.
var selected_cell := NO_CELL:
	set(value):
		if selected_cell != value:
			selected_cell = value
			_redraw_ground()

# Cell of the hovered unit, drawn faintly outlined, or NO_CELL for none.
var hover_cell := NO_CELL:
	set(value):
		if hover_cell != value:
			hover_cell = value
			_redraw_ground()

# Dotted red outline and red tint of the enemy side (placement phase only).
var show_enemy_side := true:
	set(value):
		if show_enemy_side != value:
			show_enemy_side = value
			_redraw_ground()
			_overlay.queue_redraw()

# Grid lines on the player side (where units can be placed), shown while dragging.
var show_lines := false:
	set(value):
		if show_lines != value:
			show_lines = value
			_redraw_ground()

func _init() -> void:
	_elevation.resize(Grid.GRID_COLS * Grid.GRID_ROWS)  # all 0 (flat)

func _ready() -> void:
	# Units overhang neighboring cells, so lower rows draw on top. They live in their own
	# y-sorted layer: a y-sorted node sorts itself at its origin (the grid's center),
	# which would hide units above the center under the grid's ground drawing.
	_unit_layer.y_sort_enabled = true
	add_child(_unit_layer)
	for row in range(1, Grid.GRID_ROWS):
		var lip := Node2D.new()
		# Sorts after units whose center is in the battle row above this map row, before
		# those in it (a unit's position is its cell's top-left, half a cell above its center).
		lip.position.y = _cell_pos(Vector2i(0, row * SUBDIV)).y - CELL_SIZE / 2.0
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
	# (drawn) cell further down wins where it covers the point; the lowest row is drawn last.
	for dy in range(_max_lift_rows(), 0, -1):
		var below := c + Vector2i(0, dy)
		if is_drawn(below) and local.y >= below.y * CELL_SIZE - lift_of(below):
			return below
	return c if is_drawn(c) else NO_CELL

# How many rows up the highest ground can reach over.
func _max_lift_rows() -> int:
	return ceili(float(MAX_ELEVATION * ELEVATION_STEP) / CELL_SIZE)

# The map cell (Grid cell) a battle cell is part of. c must be in bounds.
static func map_cell_of(c: Vector2i) -> Vector2i:
	@warning_ignore("integer_division")
	return c / SUBDIV

static func _map_in_bounds(m: Vector2i) -> bool:
	return m.x >= 0 and m.y >= 0 and m.x < Grid.GRID_COLS and m.y < Grid.GRID_ROWS

# The flat field's top-left of a map cell.
func _map_pos(m: Vector2i) -> Vector2:
	return _cell_pos(m * SUBDIV)

# A map cell's ground as drawn: its flat square raised by its elevation.
func _map_rect(m: Vector2i) -> Rect2:
	var size := Vector2(Grid.CELL_SIZE, Grid.CELL_SIZE)
	return Rect2(_map_pos(m) - Vector2(0.0, _map_lift(m)), size)

func _map_elevation(m: Vector2i) -> int:
	return _elevation[m.y * Grid.GRID_COLS + m.x]

func _map_lift(m: Vector2i) -> float:
	return float(_map_elevation(m) * ELEVATION_STEP)

# Elevation of a map cell, with beyond the map counting as flat.
func _level_or_flat(m: Vector2i) -> int:
	return _map_elevation(m) if _map_in_bounds(m) else 0

# Whether a map cell is part of the battlefield: explored or explorable.
func _map_drawn(m: Vector2i) -> bool:
	return _player_land.has(m) or _enemy_land.has(m)

func elevation_at(c: Vector2i) -> int:
	return _map_elevation(map_cell_of(c))

# How far a cell's ground, and a unit standing on it, is drawn above the flat field.
func lift_of(c: Vector2i) -> float:
	return float(elevation_at(c) * ELEVATION_STEP)

# Lift of the ground under a grid-local point of the flat field (e.g. a unit's center).
func lift_at(p: Vector2) -> float:
	return lift_of(_cell_under(p))

# Elevation of the ground under a grid-local point of the flat field.
func elevation_under(p: Vector2) -> int:
	return elevation_at(_cell_under(p))

# The cell under a grid-local point of the flat field (e.g. a unit's center), clamped to it.
func cell_under(p: Vector2) -> Vector2i:
	return _cell_under(p)

# The cell under a grid-local point of the flat field, clamped to the field.
func _cell_under(p: Vector2) -> Vector2i:
	var c := Vector2i(((p + _grid_size() / 2.0) / CELL_SIZE).floor())
	return c.clamp(Vector2i.ZERO, Vector2i(GRID_COLS - 1, GRID_ROWS - 1))

# Lays out the town map (see GameState): elevation (row-major, per map cell; flat if the
# size is wrong), water and tree cells ([{"x", "y"}]), buildings ([{"x", "y", "card_id"}])
# and explored cells (empty: the start region, as on a fresh map).
func set_map(elevation: Array, water: Array, trees: Array, buildings: Array, explored: Array) -> void:
	_elevation.fill(0)
	if elevation.size() == _elevation.size():
		_elevation.assign(elevation)
	_player_land.clear()
	for e in explored:
		_player_land[Vector2i(int(e["x"]), int(e["y"]))] = true
	if _player_land.is_empty():
		for m in Grid.start_cells():
			_player_land[m] = true
	_enemy_land.clear()
	for m in _player_land:
		for d in DIRS4:
			var n: Vector2i = m + d
			if _map_in_bounds(n) and not _player_land.has(n):
				_enemy_land[n] = true
	_water.clear()
	for w in water:
		_water[Vector2i(int(w["x"]), int(w["y"]))] = true
	for m in _trees:
		_trees[m].queue_free()
	_trees.clear()
	for t in trees:
		var m := Vector2i(int(t["x"]), int(t["y"]))
		if not _map_drawn(m):
			continue
		var tree := Node2D.new()
		# Same position as a unit on the map cell's top battle row, so the y-sort layers
		# them alike, but a hair higher so a unit standing in the forest is drawn in front.
		tree.position = _map_pos(m) - Vector2(0.0, SORT_NUDGE)
		tree.draw.connect(_draw_tree.bind(tree, m))
		_unit_layer.add_child(tree)
		_trees[m] = tree
	for m in _buildings:
		_buildings[m].queue_free()
	_buildings.clear()
	for b in buildings:
		var m := Vector2i(int(b["x"]), int(b["y"]))
		if not _map_drawn(m):
			continue
		var tile := Tile.new()
		tile.tile_size = Grid.CELL_SIZE
		tile.cell = m
		tile.card_id = str(b["card_id"])
		tile.position = _map_pos(m) - Vector2(0.0, SORT_NUDGE)  # as a tree, see above
		tile.lift = _map_lift(m)
		_unit_layer.add_child(tile)
		_buildings[m] = tile
	for c in units:
		units[c].lift = lift_of(c)
	for c in enemies:
		enemies[c].lift = lift_of(c)
	_redraw_ground()
	_overlay.queue_redraw()

# Redraws when the shores move on to their next frame (see Grid.water_edge_frame; they're
# only drawn in _draw). Buildings with a unit on their map cell turn see-through. Goes by
# where units are drawn (their centers), so it follows them as they walk in combat and while
# being dragged.
func _process(_delta: float) -> void:
	var frame := Grid.water_edge_frame()
	if frame != _shore_frame:
		_shore_frame = frame
		if not _water.is_empty():
			queue_redraw()
	if _buildings.is_empty():
		return
	var occupied := {}  # map cell -> true
	for n in _unit_layer.get_children():
		var u := n as Unit
		if u != null and u.alive and u.visible:
			occupied[map_cell_of(_cell_under(u.center()))] = true
	for m in _buildings:
		var tint := LOOTED_TINT if _looted.has(m) else Color.WHITE
		_buildings[m].modulate = Color(tint, BUILDING_UNDER_UNIT_ALPHA if occupied.has(m) else 1.0)

func _redraw_ground() -> void:
	queue_redraw()
	for lip in _lips:
		lip.queue_redraw()

# The card id of the building on battle cell c's map cell, or "" if none.
func building_at(c: Vector2i) -> String:
	var tile: Tile = _buildings.get(map_cell_of(c)) if in_bounds(c) else null
	return tile.card_id if tile != null else ""

# Whether the building on battle cell c's map cell has been looted this battle.
# Map cells holding a building.
func building_map_cells() -> Array:
	return _buildings.keys()

func is_looted(c: Vector2i) -> bool:
	return in_bounds(c) and _looted.has(map_cell_of(c))

# Marks the building on battle cell c's map cell looted: it's drawn darkened (LOOTED_TINT).
func set_looted(c: Vector2i) -> void:
	_looted[map_cell_of(c)] = true

# A passable cell on the battlefield's outer edge (next to ground that isn't drawn, or the map
# border): fleeing enemies escape through these.
func is_escape_cell(c: Vector2i) -> bool:
	if not is_passable(c):
		return false
	for d in DIRS4:
		if not is_drawn(c + d):
			return true
	return false

# Whether a cell is on the battlefield (its map cell is explored or explorable).
func is_drawn(c: Vector2i) -> bool:
	return in_bounds(c) and _map_drawn(map_cell_of(c))

# Player units may only be placed on explored ground.
func is_player_side(c: Vector2i) -> bool:
	return in_bounds(c) and _player_land.has(map_cell_of(c))

# Enemies spawn on explorable ground.
func is_enemy_side(c: Vector2i) -> bool:
	return in_bounds(c) and _enemy_land.has(map_cell_of(c))

# True if a player or enemy unit occupies the cell.
func has_unit(c: Vector2i) -> bool:
	return units.has(c) or enemies.has(c)

func has_tree(c: Vector2i) -> bool:
	return in_bounds(c) and _trees.has(map_cell_of(c))

func has_water(c: Vector2i) -> bool:
	return in_bounds(c) and _water.has(map_cell_of(c))

# A battlefield cell units can stand on and walk through (forest, building or not): no water.
func is_passable(c: Vector2i) -> bool:
	return is_drawn(c) and not has_water(c)

# A passable cell with no unit.
func is_free(c: Vector2i) -> bool:
	return is_passable(c) and not has_unit(c)

# Moves player units that aren't on a passable player-side cell (the town may have changed
# since they were placed) to the nearest free one (closest first, by straight-line distance).
# Units with nowhere to go stay put. True if any moved.
func move_units_to_player_side() -> bool:
	var moved := false
	for c: Vector2i in units.keys():
		if is_passable(c) and is_player_side(c):
			continue
		var best := NO_CELL
		var best_d := 0
		for y in GRID_ROWS:
			for x in GRID_COLS:
				var n := Vector2i(x, y)
				if is_free(n) and is_player_side(n):
					var d := (n - c).length_squared()
					if best == NO_CELL or d < best_d:
						best = n
						best_d = d
		if best == NO_CELL:
			continue
		var unit: Unit = units[c]
		units.erase(c)
		put_unit(unit, best)
		moved = true
	return moved

# The tree on its map cell's (raised) ground.
# Lays the map features (see GameState.town_features) on the drawn map cells, each in the
# middle of its cell, sorted like a tree. Call after set_map.
func set_features(data: Array, buildings: Array) -> void:
	for m in _features:
		_features[m].queue_free()
	_features.clear()
	var built := {}
	for b in buildings:
		built[Vector2i(int(b["x"]), int(b["y"]))] = true
	for f in data:
		var m := Vector2i(int(f["x"]), int(f["y"]))
		if not _map_drawn(m) or built.has(m):
			continue
		var tex := FeatureData.sprite(str(f["id"]))
		var node := Node2D.new()
		node.position = _map_pos(m) - Vector2(0.0, SORT_NUDGE)
		node.draw.connect(func() -> void:
			var at := (Vector2(Grid.CELL_SIZE, Grid.CELL_SIZE) - tex.get_size()) / 2.0
			node.draw_texture(tex, Vector2(at.x, at.y + SORT_NUDGE - _map_lift(m))))
		_unit_layer.add_child(node)
		_features[m] = node

func _draw_tree(tree: Node2D, m: Vector2i) -> void:
	tree.draw_texture(Grid.TREE_TEX, Vector2(0.0, SORT_NUDGE - _map_lift(m)))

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
	var ground_row := cell_at(global_pos).y  # -1 (NO_CELL) off the field: covers nothing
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
		var c := Vector2i(u["x"], u["y"])
		place_unit(c, u["card_id"], enemy)
		(enemies if enemy else units)[c].hold_post = float(u.get("hold", 0.0)) > 0.0

func units_to_state(enemy := false) -> Array:
	var source: Dictionary = enemies if enemy else units
	var out: Array = []
	for c in source:
		var u: Unit = source[c]
		out.append({"x": c.x, "y": c.y, "card_id": u.card_id, "hold": 1.0 if u.hold_post else 0.0})
	return out

# Deploys enemies (counts: card_id -> number) as an army attacking from one direction, drawn
# with rng (seeded: the same every time): from a random cell of the enemy side toward the
# player's land. Melee units take the front (enemy-side cells next to the player's land) around
# that line, ranged units the cells behind them, cavalry the flanks, alternating sides. An army
# of more than SPLIT_SIZE sends a second group (SPLIT_SHARE of it: cavalry first, then melee)
# from another direction. Stops early if the enemy side fills up.
const SPLIT_SIZE := 12
const SPLIT_SHARE := 1.0 / 3.0
const FLANK_GAP := 2.0  # cells between the main body's widest unit and the cavalry on a flank
# Cells across the line a melee unit would rather go further out than stand in the back row
# (and a ranged one in the front row).
const DEPTH_WEIGHT := 6.0

func spawn_enemies(counts: Dictionary, rng: RandomNumberGenerator = null) -> void:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var free := {}
	for y in GRID_ROWS:
		for x in GRID_COLS:
			var c := Vector2i(x, y)
			if is_free(c) and is_enemy_side(c):
				free[c] = true
	if free.is_empty():
		push_warning("No enemy side: no enemies spawned")
		return
	var center := Vector2.ZERO
	for m: Vector2i in _player_land:
		center += (Vector2(m) + Vector2.ONE * 0.5) * SUBDIV
	center /= maxf(1.0, _player_land.size())
	var ids: Array[String] = []
	for card_id: String in counts:
		for i in int(counts[card_id]):
			ids.append(card_id)
	var cells: Array = free.keys()
	cells.sort()  # dictionary order isn't part of the seed
	var angle := (Vector2(cells[rng.randi() % cells.size()]) - center).angle()
	var groups: Array = [ids]
	if ids.size() > SPLIT_SIZE:
		var second_n := roundi(ids.size() * SPLIT_SHARE)
		var order := ids.duplicate()
		var rank := {"cavalry": 0, "melee": 1, "ranged": 2}  # the flanking group: cavalry, then melee
		order.sort_custom(func(a: String, b: String) -> bool: return rank[_role(a)] < rank[_role(b)])
		var second: Array[String] = []
		second.assign(order.slice(0, second_n))
		var first: Array[String] = []
		first.assign(order.slice(second_n))
		groups = [first, second]
	for i in groups.size():
		var a := angle
		if i > 0:
			a += (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(0.5, 0.9) * PI
		if not _deploy_group(groups[i], a, center, free):
			push_warning("Enemy side full: not all enemies spawned")
			return

# What role a unit takes in a deployment: "ranged" (it has a range: shoots from behind),
# "cavalry" (flanks) or "melee" (front).
static func _role(card_id: String) -> String:
	if int(CardData.UNITS.get(card_id, {}).get("range", 1)) > 2:
		return "ranged"
	return "cavalry" if CardData.unit_types(card_id).has("cavalry") else "melee"

# Places ids attacking along angle (from center, see spawn_enemies) on cells of free (taken
# off it as they fill). False if it ran out of cells.
func _deploy_group(ids: Array[String], angle: float, center: Vector2, free: Dictionary) -> bool:
	# Each free cell's offset across the line of attack (signed, in cells) and its depth: 1 next
	# to the player's land (the front), 2 behind.
	var lateral := {}
	var depth := {}
	for c: Vector2i in free:
		var v := Vector2(c) - center
		lateral[c] = wrapf(v.angle() - angle, -PI, PI) * v.length()
		depth[c] = 2
		for d: Vector2i in GameState.NEIGHBOR_DIRS:
			if is_player_side(c + d):
				depth[c] = 1
				break
	var by_role := {"melee": [], "ranged": [], "cavalry": []}
	for id in ids:
		by_role[_role(id)].append(id)
	var width := 0.0
	for role: String in ["melee", "ranged"]:
		for id: String in by_role[role]:
			var best := _best_cell(free, func(c: Vector2i) -> float:
				var lat: float = absf(lateral[c])
				return lat + DEPTH_WEIGHT * (depth[c] if role == "melee" else 3 - int(depth[c])))
			if best == NO_CELL:
				return false
			width = maxf(width, absf(lateral[best]))
			free.erase(best)
			place_unit(best, id, true)
	var side := 1.0
	for id: String in by_role["cavalry"]:
		var goal := side * (width + FLANK_GAP)
		var best := _best_cell(free, func(c: Vector2i) -> float:
			return absf(float(lateral[c]) - goal) + float(depth[c]))
		if best == NO_CELL:
			return false
		free.erase(best)
		place_unit(best, id, true)
		side = -side
	return true

# The cell of free with the lowest score (ties: the first in grid order), or NO_CELL if empty.
static func _best_cell(free: Dictionary, score: Callable) -> Vector2i:
	var best := NO_CELL
	var best_s := INF
	for c: Vector2i in free:
		var s: float = score.call(c)
		if s < best_s or (s == best_s and (c.y < best.y or (c.y == best.y and c.x < best.x))):
			best = c
			best_s = s
	return best

# Pan with middle/right mouse drag; zoom with the mouse wheel, a trackpad pinch, or a
# trackpad's two-finger scroll (all towards the cursor).
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_panning = mb.pressed
			_stop_pan_to()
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
	_stop_pan_to()
	var new_scale := clampf(scale.x * factor, ZOOM_MIN, ZOOM_MAX)
	var ratio := new_scale / scale.x
	scale = Vector2(new_scale, new_scale)
	# Keep the point under the cursor fixed.
	position = screen_pos + (position - screen_pos) * ratio
	_pan = position - _base_position()

# Shows the view another map was left at (see Grid.get_view), at once. Both maps have the
# same size and place on screen, so the same pan and zoom show the same ground.
func set_view(view: Dictionary) -> void:
	_stop_pan_to()
	var zoom := clampf(float(view.get("zoom", scale.x)), ZOOM_MIN, ZOOM_MAX)
	scale = Vector2(zoom, zoom)
	_pan = view.get("pan", _pan)
	_update_position()

# Smoothly pans so that grid-local point p ends up where the grid's center sits unpanned,
# zooming to `zoom` (the default zoom unless given) on the way. Panning or zooming by hand
# stops it.
func pan_to(p: Vector2, zoom := ZOOM_INITIAL) -> void:
	_stop_pan_to()
	var from := -_pan / scale.x  # the point now where the grid's center sits unpanned
	var step := _pan_zoom_step.bind(from, p, scale.x, clampf(zoom, ZOOM_MIN, ZOOM_MAX))
	_pan_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pan_tween.tween_method(step, 0.0, 1.0, PAN_TO_TIME)

# One frame of pan_to, t from 0 to 1: the point in view moves straight from `from` to `to`,
# and the zoom goes from zoom_from to zoom_to at an even rate of scaling.
func _pan_zoom_step(t: float, from: Vector2, to: Vector2, zoom_from: float, zoom_to: float) -> void:
	var zoom := zoom_from * pow(zoom_to / zoom_from, t)
	scale = Vector2(zoom, zoom)
	_pan = -from.lerp(to, t) * zoom
	_update_position()

func _stop_pan_to() -> void:
	if _pan_tween != null:
		_pan_tween.kill()
		_pan_tween = null

func _draw() -> void:
	# Map row by map row, top to bottom: raised ground overlaps the row above it, and a lower
	# row's ground stops short of the row above's cliff face, leaving it visible.
	for y in Grid.GRID_ROWS:
		for x in Grid.GRID_COLS:
			var m := Vector2i(x, y)
			if _map_drawn(m):
				_draw_surface(self, m)
		if y > 0:
			_draw_row_cliffs(y - 1)
		# Then the row's shores, and its cliff edges over them.
		for x in Grid.GRID_COLS:
			var m := Vector2i(x, y)
			if _map_drawn(m):
				Grid.draw_shores(self, Transform2D.IDENTITY, m, _map_rect(m), _water)
		for x in Grid.GRID_COLS:
			var m := Vector2i(x, y)
			if _map_drawn(m):
				_draw_ridges(self, Transform2D.IDENTITY, m)
	_draw_row_cliffs(Grid.GRID_ROWS - 1)
	_draw_edges()
	for c in highlight_cells:
		_draw_highlight(self, c)
	if hover_cell != NO_CELL:
		_draw_outline(self, hover_cell, HOVER_LINE)
	for c in selected_cells:
		_draw_outline(self, c, SELECTED_LINE)
	if selected_cell != NO_CELL:
		_draw_outline(self, selected_cell, SELECTED_LINE)

# The cliff faces of a map row, once the ground of the row below is down: cut to the part
# that ground leaves showing, their foot over it (see Grid.CLIFF_FACE_TEX). They reach a
# little past their sides, over lower neighbors' ground.
func _draw_row_cliffs(row: int) -> void:
	for x in Grid.GRID_COLS:
		var m := Vector2i(x, row)
		if _map_drawn(m):
			_draw_cliff(self, m, _cliff_shown(m))

# A lip: the ground of each map cell in map row `row` that stands higher than the cell above
# it, drawn exactly as the ground below it so it only shows where it covers a unit, tree or
# building. All of that ground is in front of the row above, and a unit's sprite reaches
# well below its own ground (its feet, and further while stepping down a row in combat), so
# the whole map cell is redrawn, not just the part reaching up over the row above.
func _draw_lip(lip: Node2D, row: int) -> void:
	var xf := Transform2D(0.0, -lip.position)  # draw in grid coordinates
	lip.draw_set_transform_matrix(xf)
	for x in Grid.GRID_COLS:
		var m := Vector2i(x, row)
		if _has_lip(m):
			_draw_cliff(lip, m, _cliff_shown(m))
			_draw_surface(lip, m)
	for x in Grid.GRID_COLS:
		var m := Vector2i(x, row)
		if _has_lip(m):
			_draw_ridges(lip, xf, m)
	for c in highlight_cells:
		if _in_lip(c, row):
			_draw_highlight(lip, c)
	if _in_lip(hover_cell, row):
		_draw_outline(lip, hover_cell, HOVER_LINE)
	for c in selected_cells:
		if _in_lip(c, row):
			_draw_outline(lip, c, SELECTED_LINE)
	if _in_lip(selected_cell, row):
		_draw_outline(lip, selected_cell, SELECTED_LINE)

# Whether a drawn map cell stands higher than the cell above it, so its ground hides part of
# what stands there. Not if that cell is as high: what stands there is at or above this ground.
func _has_lip(m: Vector2i) -> bool:
	return m.y > 0 and _map_drawn(m) and _map_lift(m) > _map_lift(m + Vector2i.UP)

# Whether battle cell c is part of a lip of map row `row`.
func _in_lip(c: Vector2i, row: int) -> bool:
	if not in_bounds(c):
		return false
	var m := map_cell_of(c)
	return m.y == row and _has_lip(m)

# How much of a map cell's cliff face shows: the cell below's ground covers the rest (and
# isn't redrawn over a lip unless it's higher still, so a lip mustn't draw that part).
func _cliff_shown(m: Vector2i) -> float:
	var below := m + Vector2i.DOWN
	if not _map_in_bounds(below) or not _map_drawn(below):
		return INF
	return maxf(0.0, _map_lift(m) - _map_lift(below))

# Adds a short-lived node (e.g. a DamageText) above the units, positioned in grid coordinates.
func add_effect(n: Node2D) -> void:
	_overlay.add_child(n)

# Adds n among the units, sorted with them by its position (e.g. Sappers' barricades).
func add_prop(n: Node2D) -> void:
	_unit_layer.add_child(n)

func _draw_overlay() -> void:
	if show_enemy_side:
		_draw_enemy_side_outline()

# The cliff face below a raised map cell's ground, as in the town (Grid.draw_cliff_face), cut
# to its top `max_h` px.
func _draw_cliff(ci: CanvasItem, m: Vector2i, max_h := INF) -> void:
	var level := _map_elevation(m)
	Grid.draw_cliff_face(ci, _map_rect(m), level, max_h,
			_level_or_flat(m + Vector2i.LEFT) < level, _level_or_flat(m + Vector2i.RIGHT) < level)

# A map cell's ground onto ci: as in the town (Grid.ground_texture), tinted red on the enemy
# side (while show_enemy_side; under the units, unlike its outline), and grid lines on its
# battle cells where units can be placed. Its edge strips are drawn separately
# (_draw_ridges), once the neighbors' ground is down.
func _draw_surface(ci: CanvasItem, m: Vector2i) -> void:
	var rect := _map_rect(m)
	# Short of its far cliff edge, as in the town (see Grid.ridge_trimmed).
	var ground := Grid.ridge_trimmed(rect, _map_elevation(m), _level_or_flat(m + Vector2i.UP))
	Grid.draw_texture_part(ci, Grid.ground_texture(m, _water), rect, ground)
	if show_enemy_side and _enemy_land.has(m):
		ci.draw_rect(ground, ENEMY_SIDE_FILL)
	if show_lines and _player_land.has(m) and not _water.has(m):
		for dy in SUBDIV:
			for dx in SUBDIV:
				ci.draw_rect(_surface_rect(m * SUBDIV + Vector2i(dx, dy)), GRID_LINE, false, 1.0)

# A drop highlight on battle cell c onto ci.
func _draw_highlight(ci: CanvasItem, c: Vector2i) -> void:
	var rect := _surface_rect(c)
	ci.draw_rect(rect, HIGHLIGHT_FILL)
	ci.draw_rect(rect, HIGHLIGHT_LINE, false, 2.0)

# A 1px outline of battle cell c's ground onto ci (selected / hovered unit).
func _draw_outline(ci: CanvasItem, c: Vector2i, color: Color) -> void:
	ci.draw_rect(_surface_rect(c), color, false, 1.0)

# Edge strips (Grid.RIDGE_TEXS) just inside the far (top), left and right sides of a map
# cell's ground that sit above the neighbor's. The near (bottom) side already shows as the
# cliff face. Beyond the map counts as flat, so raised ground at the border gets edges too.
# xf: ci's transform to grid coordinates (the strips set their own and restore it).
func _draw_ridges(ci: CanvasItem, xf: Transform2D, m: Vector2i) -> void:
	var level := _map_elevation(m)
	if level == 0:
		return
	var surface := _map_rect(m)
	var top_left := surface.position
	if _level_or_flat(m + Vector2i.UP) < level:
		# Transposed: the strip's width runs down the screen, its length to the right.
		var t := Transform2D(Vector2(0.0, 1.0), Vector2(1.0, 0.0), top_left)
		_draw_ridge(ci, xf * t, _ridge_for(m, 0))
	if _level_or_flat(m + Vector2i.LEFT) < level:
		var t := Transform2D(Vector2(1.0, 0.0), Vector2(0.0, 1.0), top_left)
		_draw_ridge(ci, xf * t, _ridge_for(m, 1), Grid.RIDGE_SIDE_OUTSET)
	if _level_or_flat(m + Vector2i.RIGHT) < level:
		var t := Transform2D(Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(surface.end.x, top_left.y))
		_draw_ridge(ci, xf * t, _ridge_for(m, 2), Grid.RIDGE_SIDE_OUTSET)
	ci.draw_set_transform_matrix(xf)

# One edge strip in its own frame (outer side on x = -outset, inner side toward +x, running a
# map cell down y), at 1:1 across and stretched along.
static func _draw_ridge(ci: CanvasItem, t: Transform2D, tex: Texture2D, outset := 0.0) -> void:
	var width := tex.get_width()
	ci.draw_set_transform_matrix(t)
	ci.draw_texture_rect(tex, Rect2(-outset, 0.0, width, Grid.CELL_SIZE), false)

# Fixed per map cell and side (0 far, 1 left, 2 right), as in the town.
static func _ridge_for(m: Vector2i, side: int) -> Texture2D:
	return Grid.RIDGE_TEXS[hash(Vector3i(m.x, m.y, side)) % Grid.RIDGE_TEXS.size()]

# Grass lip (Grid.GRASS_EDGE_TEX) on the sides of the battlefield's ground that border ground
# that isn't part of it (or the map edge), as around the drawn ground in the town (and, as
# there, not on water or where the ground drops: see Grid.grass_edge_shown).
func _draw_edges() -> void:
	var half := Grid.CELL_SIZE / 2.0
	var strip := Rect2(half, -half, Grid.GRASS_EDGE_TEX.get_width(), Grid.CELL_SIZE)
	for y in Grid.GRID_ROWS:
		for x in Grid.GRID_COLS:
			var m := Vector2i(x, y)
			if not _map_drawn(m):
				continue
			for d in Grid.EDGE_DIRS:
				if _map_drawn(m + d):
					continue
				if not Grid.grass_edge_shown(_map_elevation(m), _level_or_flat(m + d), _water.has(m)):
					continue
				var center := _map_rect(m).get_center()
				draw_set_transform(center, Grid.EDGE_DIRS[d][0], Grid.EDGE_DIRS[d][1])
				draw_texture_rect(Grid.GRASS_EDGE_TEX, strip, false)
	draw_set_transform(Vector2.ZERO)

# Dotted red outline around the enemy side: along each side of its map cells' (raised)
# ground that doesn't border more of it, with a step where neighboring cells along the
# outline stand at different heights.
func _draw_enemy_side_outline() -> void:
	for m: Vector2i in _enemy_land:
		var r := _map_rect(m)
		var top_right := Vector2(r.end.x, r.position.y)
		var bottom_left := Vector2(r.position.x, r.end.y)
		var open_up := not _enemy_land.has(m + Vector2i.UP)
		var open_down := not _enemy_land.has(m + Vector2i.DOWN)
		if open_up:
			_dash(r.position, top_right)
		if open_down:
			_dash(bottom_left, r.end)
		if not _enemy_land.has(m + Vector2i.LEFT):
			_dash(r.position, bottom_left)
		var right := m + Vector2i.RIGHT
		if not _enemy_land.has(right):
			_dash(top_right, r.end)
			continue
		var rr := _map_rect(right)
		if open_up and not _enemy_land.has(right + Vector2i.UP):
			_dash(top_right, rr.position)
		if open_down and not _enemy_land.has(right + Vector2i.DOWN):
			_dash(r.end, Vector2(rr.position.x, rr.end.y))

func _dash(a: Vector2, b: Vector2) -> void:
	if a != b:
		_overlay.draw_dashed_line(a, b, ENEMY_SIDE_LINE, 1.0, ENEMY_SIDE_DASH)
