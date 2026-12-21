extends Node
class_name Battle

# Real-time auto-battle on a BattleGrid. Each unit targets the closest living opponent,
# walks toward it in 4 directions along a BFS path that routes around other units, and
# attacks once in reach. Ends when one side has no units left.

signal finished(victory: bool, player_left: int, enemy_left: int)

const COLLISION_RADIUS := 6.0   # body radius of every unit; bodies can't overlap
# How far a unit's attack reaches from its center; it can hit once this touches the target's
# body (centers within ATTACK_RADIUS + COLLISION_RADIUS). A unit's "range" stat overrides it.
const ATTACK_RADIUS := 8.0
const SPEED_PX := 60.0          # px/s per point of the unit's "speed" stat
# Path node spacing: one body width, so units on neighboring nodes just touch. Keep
# ATTACK_RADIUS + COLLISION_RADIUS >= NAV_STEP * sqrt(5) / 2 (~13.4 px) so a target moving
# along a lane always has a free node within reach.
const NAV_STEP := 2.0 * COLLISION_RADIUS
const REPATH_T := 0.25          # seconds between path refreshes
const BLOCKED_REPATH_T := 0.1   # sooner refresh after bumping into a unit
# A unit keeps its current target unless another is closer by more than this, so it doesn't
# flip-flop between two nearly equidistant opponents.
const TARGET_SWITCH_MARGIN := 6.0
# Two units targeting each other within this distance would mirror each other's moves and
# could keep swapping places forever, so one of them (the player's) holds still while the
# other closes in.
const YIELD_DIST := 4.0 * NAV_STEP
const END_DELAY := 1.0          # let the last death animation play before reporting
const EPS := 0.01
# px/s a unit rises or drops to the height of the ground under it (one level in 1/6 s).
const CLIMB_SPEED := 48.0
# Damage multiplier for a hit from higher ground than the target's (any number of levels).
const HIGH_GROUND_BONUS := 1.3
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

class Fighter:
	var unit: Unit
	var enemy := false
	var target: Fighter = null
	var path: Array[Vector2] = []  # grid-local waypoints (nav node centers)
	var repath_in := 0.0
	var bumped := false  # blocked by another unit since the last repath

	func center() -> Vector2:
		return unit.center()

var _fighters: Array[Fighter] = []  # living units only
var _grid: BattleGrid = null
var _origin := Vector2.ZERO  # grid-local position of nav node (0, 0): the grid's top-left
# Usable node range: nodes whose body would fit fully inside the field.
var _nav_min := Vector2i.ZERO
var _nav_max := Vector2i.ZERO
var _done := false

func start(grid: BattleGrid, players: Array, enemies: Array) -> void:
	_grid = grid
	var rect := grid.local_rect()
	_origin = rect.position
	var lo := Vector2(COLLISION_RADIUS, COLLISION_RADIUS)
	_nav_min = Vector2i((lo / NAV_STEP).ceil())
	_nav_max = Vector2i(((rect.size - lo) / NAV_STEP).floor())
	# Cell centers mostly fall between nav nodes (CELL_SIZE isn't a multiple of NAV_STEP), and
	# a unit standing off the lattice in both axes may have no free node within reach of it,
	# so nothing could path to it. Snap everyone onto the lattice (at most NAV_STEP / 2 per
	# axis); from then on units only move along it.
	for u in players + enemies:
		u.set_center(_node_center(_node_at(u.center())))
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

func _add(u: Unit, enemy: bool) -> void:
	var f := Fighter.new()
	f.unit = u
	f.enemy = enemy
	u.show_health = true
	u.cycle_finished.connect(_on_cycle_finished.bind(f))
	_fighters.append(f)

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

func _step(f: Fighter, delta: float) -> void:
	f.target = _pick_target(f)
	if f.target == null:
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		return
	var to := f.target.center() - f.center()
	if to.length() <= _reach(f) + EPS:
		f.path.clear()
		f.unit.play(Unit.Anim.ATTACK, _dir_of(to))
		return
	if _yields(f):
		f.path.clear()
		f.unit.play(Unit.Anim.IDLE, _dir_of(to))
		return
	f.repath_in -= delta
	# Paths are only replaced on a node (or after a bump / with no path): re-planning mid-edge
	# could flip between equally short routes and walk the unit back and forth forever.
	if f.repath_in <= 0.0 and (f.path.is_empty() or f.bumped or _at_node(f)):
		_repath(f)
	if f.path.is_empty():
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)  # no route right now; retry on next repath
		return
	_move(f, SPEED_PX * f.unit.speed * delta)

# f waits for its target to come to it (see YIELD_DIST): only a player unit, only while its
# target is after it, close, and actually on its way (so a stuck target can't stall both).
func _yields(f: Fighter) -> bool:
	var t := f.target
	return not f.enemy and t.target == f and not t.path.is_empty() \
		and f.center().distance_to(t.center()) <= YIELD_DIST

# Max center-to-center distance at which f can hit: its attack radius plus the target's body.
func _reach(f: Fighter) -> float:
	return f.unit.attack_radius + COLLISION_RADIUS

# Closest opponent, but the current target is kept unless another is clearly closer.
func _pick_target(f: Fighter) -> Fighter:
	var best := _closest_opponent(f)
	var cur := f.target
	if best == null or cur == null or cur == best or not cur.unit.alive:
		return best
	var c := f.center()
	if c.distance_to(cur.center()) <= c.distance_to(best.center()) + TARGET_SWITCH_MARGIN:
		return cur
	return best

func _closest_opponent(f: Fighter) -> Fighter:
	var best: Fighter = null
	var best_d := INF
	for o in _fighters:
		if o.enemy == f.enemy:
			continue
		var d := f.center().distance_squared_to(o.center())
		if d < best_d:
			best_d = d
			best = o
	return best

static func _dir_of(v: Vector2) -> Unit.Dir:
	if absf(v.x) >= absf(v.y):
		return Unit.Dir.RIGHT if v.x >= 0.0 else Unit.Dir.LEFT
	return Unit.Dir.DOWN if v.y > 0.0 else Unit.Dir.UP

# Walks up to `dist` px along the path, one axis at a time (x first, then y, per waypoint).
func _move(f: Fighter, dist: float) -> void:
	while dist > EPS and not f.path.is_empty():
		var c := f.center()
		var d := f.path[0] - c
		var step: Vector2
		if absf(d.x) > EPS:
			step = Vector2(signf(d.x) * minf(dist, absf(d.x)), 0.0)
		elif absf(d.y) > EPS:
			step = Vector2(0.0, signf(d.y) * minf(dist, absf(d.y)))
		else:
			f.path.pop_front()  # reached a node: a due repath can safely happen here
			if f.repath_in <= 0.0:
				_repath(f)
			continue
		if _collides(f, c + step):
			f.bumped = true
			f.repath_in = minf(f.repath_in, BLOCKED_REPATH_T)
			if f.unit.anim == Unit.Anim.ATTACK:
				f.unit.play(Unit.Anim.IDLE, f.unit.dir)  # target walked off; don't swing at air
			return
		f.unit.set_center(c + step)
		f.unit.play(Unit.Anim.MOVE, _dir_of(step))
		dist -= step.length()

# Moving f's center to p would overlap another unit (moves that separate overlapping units are allowed).
func _collides(f: Fighter, p: Vector2) -> bool:
	var here := f.center()
	for o in _fighters:
		if o == f:
			continue
		var oc := o.center()
		var nd := p.distance_to(oc)
		if nd < 2.0 * COLLISION_RADIUS - EPS and nd < here.distance_to(oc):
			return true
	return false

func _repath(f: Fighter) -> void:
	f.repath_in = REPATH_T
	f.bumped = false
	var blocked := _blocked_nodes(f)
	var start := _node_at(f.center())
	var heading := _dir_vec(f.unit.dir)
	var nodes := _bfs(start, _goal_nodes(f, f.target, blocked), blocked, heading)
	if nodes.is_empty():
		# The closest opponent is walled in: head for whichever opponent is nearest by path.
		var goals := {}
		for o in _fighters:
			if o.enemy != f.enemy:
				goals.merge(_goal_nodes(f, o, blocked))
		nodes = _bfs(start, goals, blocked, heading)
	f.path.clear()
	for n in nodes:
		f.path.append(_node_center(n))
	# Already partway along the first leg: don't step back to re-center on the start node.
	if f.path.size() >= 2 and _on_segment(f.center(), f.path[0], f.path[1]):
		f.path.pop_front()

# Nav nodes another unit's body covers (f itself excluded).
func _blocked_nodes(f: Fighter) -> Dictionary:
	var blocked := {}
	for o in _fighters:
		if o == f:
			continue
		var oc := o.center()
		var n := _node_at(oc)
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var m := n + Vector2i(dx, dy)
				if _node_center(m).distance_to(oc) < 2.0 * COLLISION_RADIUS - EPS:
					blocked[m] = true
	return blocked

# Free nav nodes from which f could hit target.
func _goal_nodes(f: Fighter, target: Fighter, blocked: Dictionary) -> Dictionary:
	var goals := {}
	var reach := _reach(f)
	var tc := target.center()
	var n := _node_at(tc)
	var k := ceili(reach / NAV_STEP) + 1
	for dx in range(-k, k + 1):
		for dy in range(-k, k + 1):
			var m := n + Vector2i(dx, dy)
			if _valid(m) and not blocked.has(m) and _node_center(m).distance_to(tc) <= reach:
				goals[m] = true
	return goals

func _at_node(f: Fighter) -> bool:
	var c := f.center()
	return c.distance_to(_node_center(_node_at(c))) < EPS

static func _dir_vec(d: Unit.Dir) -> Vector2i:
	match d:
		Unit.Dir.LEFT:
			return Vector2i.LEFT
		Unit.Dir.UP:
			return Vector2i.UP
		Unit.Dir.DOWN:
			return Vector2i.DOWN
	return Vector2i.RIGHT

# Shortest 4-directional node path from start to any goal, start included; empty if none.
# Among equally short paths, prefers ones that keep going in `heading` (fewer turns).
func _bfs(start: Vector2i, goals: Dictionary, blocked: Dictionary, heading: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if goals.is_empty():
		return out
	var dirs: Array[Vector2i] = [heading]
	for d in DIRS:
		if d != heading:
			dirs.append(d)
	var prev := {start: start}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var n := queue[head]
		head += 1
		if goals.has(n):
			while n != start:
				out.push_front(n)
				n = prev[n]
			out.push_front(start)
			return out
		for d in dirs:
			var m := n + d
			if prev.has(m) or blocked.has(m) or not _valid(m):
				continue
			prev[m] = n
			queue.append(m)
	return out

# Nodes too close to the edge are excluded so a unit's body never pokes outside the field.
func _valid(n: Vector2i) -> bool:
	return n.x >= _nav_min.x and n.y >= _nav_min.y and n.x <= _nav_max.x and n.y <= _nav_max.y

func _node_center(n: Vector2i) -> Vector2:
	return _origin + Vector2(n) * NAV_STEP

func _node_at(p: Vector2) -> Vector2i:
	var n := Vector2i(((p - _origin) / NAV_STEP).round())
	return n.clamp(_nav_min, _nav_max)

static func _on_segment(p: Vector2, a: Vector2, b: Vector2) -> bool:
	if absf(a.y - b.y) < EPS and absf(p.y - a.y) < EPS:
		return p.x >= minf(a.x, b.x) - EPS and p.x <= maxf(a.x, b.x) + EPS
	if absf(a.x - b.x) < EPS and absf(p.x - a.x) < EPS:
		return p.y >= minf(a.y, b.y) - EPS and p.y <= maxf(a.y, b.y) + EPS
	return false

# One hit per attack animation cycle, if the target is still alive and in reach.
func _on_cycle_finished(f: Fighter) -> void:
	if _done or not f.unit.alive or f.unit.anim != Unit.Anim.ATTACK:
		return
	var t := f.target
	if t == null or not t.unit.alive or f.center().distance_to(t.center()) > _reach(f) + EPS:
		return
	var base := float(maxi(1, f.unit.atk - t.unit.def))
	var bonus := 0.0
	if _grid.elevation_under(f.center()) > _grid.elevation_under(t.center()):
		bonus = base * (HIGH_GROUND_BONUS - 1.0)
	t.unit.hp -= base + bonus
	_grid.add_effect(DamageText.create(t.unit.damage_text_pos(), base, bonus, f.unit.health_color()))  # attacker's side color
	if t.unit.hp <= 0:
		_kill(t)

func _kill(f: Fighter) -> void:
	f.unit.alive = false
	f.unit.play(Unit.Anim.DEATH, f.unit.dir)
	_fighters.erase(f)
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
