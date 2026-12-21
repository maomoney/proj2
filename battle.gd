extends Node
class_name Battle

# Real-time auto-battle on a BattleGrid. Each unit targets the closest living opponent,
# walks toward it cell by cell (4 directions, BFS around other units), and attacks once
# it's within range (8 directions: diagonals count). Ends when one side has no units left.
#
# Every unit occupies exactly one cell: the one it stands on, or, while walking, the one
# it's entering (the cell it left is free the moment it sets off, so another unit can
# follow right behind). Nobody may enter an occupied cell: a unit whose next cell is being
# entered waits for it to clear, and routes around units that stand still.

signal finished(victory: bool, player_left: int, enemy_left: int)

const SPEED_PX := 60.0          # px/s per point of the unit's "speed" stat
# A unit keeps its current target unless another is closer by more than this many cells,
# so it doesn't flip-flop between two nearly equidistant opponents.
const TARGET_SWITCH_MARGIN := 1
const END_DELAY := 1.0          # let the last death animation play before reporting
const EPS := 0.01
# px/s a unit rises or drops to the height of the ground under it (one level in 1/6 s).
const CLIMB_SPEED := 48.0
# Damage multiplier for a hit from higher ground than the target's (any number of levels).
const HIGH_GROUND_BONUS := 1.5
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

class Fighter:
	var unit: Unit
	var enemy := false
	var target: Fighter = null
	var cell := Vector2i.ZERO  # the one cell it occupies: where it stands, or the one it's entering
	var moving := false        # walking into `cell` from the neighbor it left

	func center() -> Vector2:
		return unit.center()

var _fighters: Array[Fighter] = []  # living units only
var _occupant := {}  # Vector2i -> Fighter: the unit occupying each cell (see Fighter.cell)
var _grid: BattleGrid = null
var _done := false

func start(grid: BattleGrid, players: Array, enemies: Array) -> void:
	_grid = grid
	for u in players:
		_add(u, false)
	for u in enemies:
		_add(u, true)
	_check_end()

# Surviving units of one side.
func survivors(enemy: bool) -> Array[Unit]:
	var out: Array[Unit] = []
	for f in _fighters:
		if f.enemy == enemy:
			out.append(f.unit)
	return out

# The cell a living unit occupies (the one it's entering while walking), or NO_CELL.
func cell_of(u: Unit) -> Vector2i:
	for f in _fighters:
		if f.unit == u:
			return f.cell
	return BattleGrid.NO_CELL

func _add(u: Unit, enemy: bool) -> void:
	var f := Fighter.new()
	f.unit = u
	f.enemy = enemy
	f.cell = u.cell
	u.set_center(_grid.cell_center(f.cell))
	u.show_health = true
	u.cycle_finished.connect(_on_cycle_finished.bind(f))
	_fighters.append(f)
	_occupant[f.cell] = f

func _process(delta: float) -> void:
	# Units walk the flat field and are just drawn at the ground's height; elevation only
	# matters for damage (high ground bonus, see _on_cycle_finished).
	for f in _fighters:
		f.unit.lift = move_toward(f.unit.lift, _grid.lift_at(f.center()), CLIMB_SPEED * delta)
	if _done:
		return
	for f in _fighters.duplicate():
		if f.unit.alive:
			_step(f, delta)

# Walks f up to this frame's distance. A unit on its way to a cell always finishes that
# step; on arriving it decides again (and may set off for the next cell in the same frame).
func _step(f: Fighter, delta: float) -> void:
	var budget := SPEED_PX * f.unit.speed * delta
	while true:
		if f.moving:
			var goal := _grid.cell_center(f.cell)
			var c := f.center()
			var d := c.distance_to(goal)
			if d > budget:
				f.unit.set_center(c.move_toward(goal, budget))
				return
			f.unit.set_center(goal)
			budget -= d
			f.moving = false
		if not _decide(f):
			return

# For a unit standing on its cell: attack, wait, or set off for the next cell. True if it
# set off.
func _decide(f: Fighter) -> bool:
	f.target = _pick_target(f)
	if f.target == null:
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		return false
	if _in_range(f, f.target):
		f.unit.play(Unit.Anim.ATTACK, _attack_dir(f.target.cell - f.cell))
		return false
	var next := _next_cell(f)
	# No route right now, or the next cell is being entered: wait and try again next frame.
	if next == BattleGrid.NO_CELL or _occupant.has(next) or f.unit.speed <= 0:
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		return false
	var dir := _dir_of(next - f.cell)
	_occupant.erase(f.cell)
	f.cell = next
	f.moving = true
	_occupant[next] = f
	f.unit.play(Unit.Anim.MOVE, dir)
	return true

# Walking distance: 4-directional steps.
static func _dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

# Attack distance: 8-directional steps, so diagonal neighbors are 1 away.
static func _reach_dist(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))

# Whether f can hit o: o's cell is within f's range (diagonals included).
func _in_range(f: Fighter, o: Fighter) -> bool:
	return _reach_dist(f.cell, o.cell) <= f.unit.attack_range

# Keeps the current target while it's in range; otherwise the closest opponent (any one in
# range first), but the current target is kept unless another is clearly closer.
func _pick_target(f: Fighter) -> Fighter:
	var cur := f.target
	if cur != null and cur.unit.alive and _in_range(f, cur):
		return cur
	var best: Fighter = null
	var best_d := 0
	for o in _fighters:
		if o.enemy == f.enemy:
			continue
		var d := _dist(f.cell, o.cell)
		if best == null or d < best_d:
			best = o
			best_d = d
	if best == null or cur == null or cur == best or not cur.unit.alive or _in_range(f, best):
		return best
	if _dist(f.cell, cur.cell) <= best_d + TARGET_SWITCH_MARGIN:
		return cur
	return best

# Facing for an attack along v. Exact diagonals have no sprite row of their own: up ones use
# the attack-up row, down ones the side row (left/right).
static func _attack_dir(v: Vector2i) -> Unit.Dir:
	if v.x != 0 and absi(v.x) == absi(v.y) and v.y < 0:
		return Unit.Dir.UP
	return _dir_of(v)

static func _dir_of(v: Vector2i) -> Unit.Dir:
	if absi(v.x) >= absi(v.y):
		return Unit.Dir.RIGHT if v.x >= 0 else Unit.Dir.LEFT
	return Unit.Dir.DOWN if v.y > 0 else Unit.Dir.UP

static func _dir_vec(d: Unit.Dir) -> Vector2i:
	match d:
		Unit.Dir.LEFT:
			return Vector2i.LEFT
		Unit.Dir.UP:
			return Vector2i.UP
		Unit.Dir.DOWN:
			return Vector2i.DOWN
	return Vector2i.RIGHT

# First step of the shortest route to a free cell from which f could hit its target, or
# NO_CELL if there is none. Units standing still are routed around; cells being entered
# aren't, since they'll clear (or the entering unit stops there and is routed around then).
func _next_cell(f: Fighter) -> Vector2i:
	var blocked := {}
	for o in _fighters:
		if o != f and not o.moving:
			blocked[o.cell] = true
	var heading := _dir_vec(f.unit.dir)
	var path := _bfs(f.cell, _goal_cells(f, f.target), blocked, heading)
	if path.is_empty():
		# The closest opponent is walled in: head for whichever opponent is nearest by path.
		var goals := {}
		for o in _fighters:
			if o.enemy != f.enemy:
				goals.merge(_goal_cells(f, o))
		path = _bfs(f.cell, goals, blocked, heading)
	return path[1] if path.size() >= 2 else BattleGrid.NO_CELL

# Unoccupied cells (f's own aside) from which f could hit target.
func _goal_cells(f: Fighter, target: Fighter) -> Dictionary:
	var goals := {}
	var r := f.unit.attack_range
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var c := target.cell + Vector2i(dx, dy)
			if _grid.in_bounds(c) and _occupant.get(c, f) == f:
				goals[c] = true
	return goals

# Shortest 4-directional cell path from from_cell to any goal, from_cell included; empty if none.
# Among equally short paths, prefers ones that keep going in `heading` (fewer turns).
func _bfs(from_cell: Vector2i, goals: Dictionary, blocked: Dictionary, heading: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if goals.is_empty():
		return out
	var dirs: Array[Vector2i] = [heading]
	for d in DIRS:
		if d != heading:
			dirs.append(d)
	var prev := {from_cell: from_cell}
	var queue: Array[Vector2i] = [from_cell]
	var head := 0
	while head < queue.size():
		var n := queue[head]
		head += 1
		if goals.has(n):
			while n != from_cell:
				out.push_front(n)
				n = prev[n]
			out.push_front(from_cell)
			return out
		for d in dirs:
			var m := n + d
			if prev.has(m) or blocked.has(m) or not _grid.in_bounds(m):
				continue
			prev[m] = n
			queue.append(m)
	return out

# One hit per attack animation cycle, if the target is still alive and in range.
func _on_cycle_finished(f: Fighter) -> void:
	if _done or not f.unit.alive or f.moving or f.unit.anim != Unit.Anim.ATTACK:
		return
	var t := f.target
	if t == null or not t.unit.alive or not _in_range(f, t):
		return
	var base := float(maxi(1, f.unit.atk - t.unit.def))
	var bonus := 0.0
	if _grid.elevation_at(f.cell) > _grid.elevation_at(t.cell):
		bonus = base * (HIGH_GROUND_BONUS - 1.0)
	t.unit.hp -= base + bonus
	t.unit.flash()
	_grid.add_effect(DamageText.create(t.unit.damage_text_pos(), base, bonus, f.unit.health_color()))  # attacker's side color
	if t.unit.hp <= 0:
		_kill(t)

func _kill(f: Fighter) -> void:
	f.unit.alive = false
	f.unit.play(Unit.Anim.DEATH, f.unit.dir)
	_fighters.erase(f)
	_occupant.erase(f.cell)
	_check_end()

func _check_end() -> void:
	var players := survivors(false).size()
	var foes := survivors(true).size()
	if _done or (players > 0 and foes > 0):
		return
	_done = true
	for f in _fighters:
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
	await get_tree().create_timer(END_DELAY).timeout
	finished.emit(foes == 0, players, foes)
