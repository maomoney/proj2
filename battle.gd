extends Node
class_name Battle

# Real-time auto-battle on a BattleGrid. Each unit targets the closest living opponent,
# walks toward it cell by cell (4 directions, the quickest way around impassable ground,
# see BattleGrid.is_passable, and other units), and attacks once it's within range (8
# directions: diagonals count). Ends when one side has no units left.
#
# Forest (tree cells) slows units walking through it to FOREST_SPEED, and cuts the damage
# units standing in it take by FOREST_DAMAGE.
#
# Every unit occupies exactly one cell: the one it stands on, or, while walking, the one
# it's entering (the cell it left is free the moment it sets off, so another unit can
# follow right behind). Nobody may enter an occupied cell: a unit whose next cell is being
# entered waits for it to clear, and routes around units that stand still.
#
# A unit set to hold position (Unit.hold_position_seconds) stays on its cell for that long
# once combat starts, attacking any opponent that comes within range.
#
# Units with a "projectile" (e.g. bowmen) shoot it at the end of each attack cycle; the
# damage lands when it does.
#
# Enemies loot: one arriving on a cell of a building not yet looted this battle, and not
# guarded (a player unit on it or on a cell next to it, diagonals included), takes
# LOOT_FRACTION of the building's shop cost in gold (looted), and carries it (Unit.loot) until
# it's killed, which gives it back (loot_returned). Once FLEE_THRESHOLD or less of the enemies
# that started are left, the rest flee: they stop fighting and head for the battlefield's edge
# (BattleGrid.is_escape_cell), escaping with what they carry. An enemy left standing idle (no
# target or way forward) for IDLE_FLEE_THRESHOLD seconds flees too. The battle ends when either
# side has no units left on the field.

signal finished(victory: bool, player_left: int, enemy_left: int)
signal looted(unit: Unit, amount: int)         # an enemy took amount gold from a building
signal loot_returned(unit: Unit, amount: int)  # a killed enemy gave back the gold it carried

const SPEED_PX := 60.0          # px/s per point of the unit's "speed" stat
# A unit keeps its current target unless another is closer by more than this many cells,
# so it doesn't flip-flop between two nearly equidistant opponents.
const TARGET_SWITCH_MARGIN := 1
const END_DELAY := 1.0          # let the last death animation play before reporting
const EPS := 0.01
# px/s a unit rises or drops to the height of the ground under it (one level in 1/6 s).
const CLIMB_SPEED := BattleGrid.ELEVATION_STEP * 6.0
# Damage multiplier for a hit from higher ground than the target's (any number of levels).
const HIGH_GROUND_BONUS := 1.5
# Walking speed (and walk animation speed) while a unit's center is in a forest cell.
const FOREST_SPEED := 0.75
# Damage multiplier for a hit on a unit in a forest cell.
const FOREST_DAMAGE := 0.75
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
# Share of a building's shop cost an enemy loots from it, rounded down.
const LOOT_FRACTION := 0.25
# Enemies flee once this share (or less) of those that started the battle are left.
const FLEE_THRESHOLD := 0.25
# Seconds an enemy may stand idle (not walking, attacking or holding position) before it flees.
const IDLE_FLEE_THRESHOLD := 30.0
# Seconds an escaping enemy takes to fade from the field.
const ESCAPE_FADE_T := 0.4

class Fighter:
	var unit: Unit
	var enemy := false
	var target: Fighter = null
	var cell := Vector2i.ZERO  # the one cell it occupies: where it stands, or the one it's entering
	var moving := false        # walking into `cell` from the neighbor it left
	var from_cell := Vector2i.ZERO  # while moving: the neighbor it left
	var fleeing := false       # an enemy heading for the edge to escape (see FLEE_THRESHOLD)
	var idle_time := 0.0       # seconds an enemy has stood idle in a row (see IDLE_FLEE_THRESHOLD)

	func center() -> Vector2:
		return unit.center()

var _fighters: Array[Fighter] = []  # living units only
var _occupant := {}  # Vector2i -> Fighter: the unit occupying each cell (see Fighter.cell)
var _grid: BattleGrid = null
var _done := false
var _initial_enemies := 0
var escaped := 0         # enemies that fled off the field
var _escaped_loot := 0   # gold they took with them
var gold_looted := 0     # all gold enemies looted this battle
var gold_returned := 0   # what killed enemies gave back
var _escape_cells: Array[Vector2i] = []  # the field's edge, where fleeing enemies leave it

func start(grid: BattleGrid, players: Array, enemies: Array) -> void:
	_grid = grid
	for u in players:
		_add(u, false)
	for u in enemies:
		_add(u, true)
	_initial_enemies = enemies.size()
	for x in BattleGrid.GRID_COLS:
		for y in BattleGrid.GRID_ROWS:
			if grid.is_escape_cell(Vector2i(x, y)):
				_escape_cells.append(Vector2i(x, y))
	_check_end()

# Gold the enemies looted and kept: what escaped with them, plus what the ones still on the
# field carry (all of it once the battle is over).
func gold_lost() -> int:
	var total := _escaped_loot
	for f in _fighters:
		if f.enemy:
			total += f.unit.loot
	return total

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
	u.hold_left = u.hold_position_seconds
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
	for f in _fighters:
		if f.unit.hold_left > 0.0:
			f.unit.hold_left -= delta
	for f in _fighters.duplicate():
		if f.unit.alive:
			_step(f, delta)
	_check_idle(delta)

# Walks f for this frame's time. A unit on its way to a cell always finishes that step; on
# arriving it decides again (and may set off for the next cell in the same frame). The
# first half of a step is in the cell left, the second in the one entered: each half goes
# at the speed of its cell (slower in forest), and so does the walk animation.
func _step(f: Fighter, delta: float) -> void:
	var time := delta
	while true:
		if f.moving:
			var goal := _grid.cell_center(f.cell)
			var c := f.center()
			var d := c.distance_to(goal)
			var half := BattleGrid.CELL_SIZE / 2.0
			var leaving := d > half + EPS  # still in the first half (the cell left)
			var here := f.from_cell if leaving else f.cell
			var slow := FOREST_SPEED if _grid.has_tree(here) else 1.0
			f.unit.move_anim_scale = slow
			var v := SPEED_PX * f.unit.speed * slow
			var seg := d - half if leaving else d  # to the cells' border, or to the center
			if seg > v * time:
				f.unit.set_center(c.move_toward(goal, v * time))
				return
			f.unit.set_center(c.move_toward(goal, seg))
			time -= seg / v
			if not leaving:
				f.moving = false
				if f.enemy:
					_loot(f)
			continue
		if not _decide(f):
			return

# An enemy arriving on a building's cell loots it, if no one has this battle and no player unit
# guards it (see _guarded): LOOT_FRACTION of its shop cost (no more than the player has),
# carried until the enemy dies or escapes. A guarded building stays unlooted for later.
func _loot(f: Fighter) -> void:
	var card_id := _grid.building_at(f.cell)
	if card_id.is_empty() or _grid.is_looted(f.cell) or _guarded(f.cell):
		return
	_grid.set_looted(f.cell)
	var cost := int(CardData.get_all().get(card_id, {}).get("cost", 0))
	var amount := mini(floori(cost * LOOT_FRACTION), GameState.gold)
	if amount > 0:
		f.unit.loot += amount
		gold_looted += amount
		looted.emit(f.unit, amount)

# Times how long each enemy has stood idle; one idle for IDLE_FLEE_THRESHOLD seconds flees.
func _check_idle(delta: float) -> void:
	for f in _fighters:
		if not f.enemy or f.fleeing:
			continue
		if f.moving or f.unit.anim != Unit.Anim.IDLE or f.unit.hold_left > 0.0:
			f.idle_time = 0.0
			continue
		f.idle_time += delta
		if f.idle_time >= IDLE_FLEE_THRESHOLD:
			f.fleeing = true
			f.target = null

# Whether a player unit occupies a cell of the building on battle cell c (its map cell's
# SUBDIV x SUBDIV cells) or one next to them, diagonals included.
func _guarded(c: Vector2i) -> bool:
	var area := Rect2i(BattleGrid.map_cell_of(c) * BattleGrid.SUBDIV, Vector2i.ONE * BattleGrid.SUBDIV).grow(1)
	for o in _fighters:
		if not o.enemy and area.has_point(o.cell):
			return true
	return false

# Starts the retreat once FLEE_THRESHOLD or less of the enemies that started are left.
func _check_flee() -> void:
	var left := survivors(true).size()
	if left == 0 or float(left) > FLEE_THRESHOLD * _initial_enemies:
		return
	for f in _fighters:
		if f.enemy and not f.fleeing:
			f.fleeing = true
			f.target = null
			f.unit.hold_left = 0.0

# A fleeing enemy on its cell: escape if it's on the edge, else set off along the quickest way
# to it (true), or wait for one to open up.
func _flee(f: Fighter) -> bool:
	if f.cell in _escape_cells:
		_escape(f)
		return false
	var blocked := {}
	var goals := {}
	for o in _fighters:
		if o != f and not o.moving:
			blocked[o.cell] = true
	for c in _escape_cells:
		if _occupant.get(c, f) == f:
			goals[c] = true
	var path := _route(f.cell, goals, blocked, _dir_vec(f.unit.dir))
	var next := path[1] if path.size() >= 2 else BattleGrid.NO_CELL
	if next == BattleGrid.NO_CELL or _occupant.has(next) or f.unit.speed <= 0:
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		return false
	_set_off(f, next)
	return true

# Leaves the battle off the field's edge, keeping its loot; fades out.
func _escape(f: Fighter) -> void:
	escaped += 1
	_escaped_loot += f.unit.loot
	_fighters.erase(f)
	_occupant.erase(f.cell)
	f.unit.play(Unit.Anim.IDLE, f.unit.dir)
	f.unit.alive = false  # out of the fight (hides its bars)
	var u := f.unit
	var tw := u.create_tween()
	tw.tween_property(u, "modulate:a", 0.0, ESCAPE_FADE_T)
	tw.tween_callback(func() -> void: u.visible = false)
	_check_end()

# Starts f walking into the neighboring cell next.
func _set_off(f: Fighter, next: Vector2i) -> void:
	var dir := _dir_of(next - f.cell)
	_occupant.erase(f.cell)
	f.from_cell = f.cell
	f.cell = next
	f.moving = true
	_occupant[next] = f
	f.unit.play(Unit.Anim.MOVE, dir)

# For a unit standing on its cell: attack, wait, or set off for the next cell. True if it
# set off.
func _decide(f: Fighter) -> bool:
	if f.fleeing:
		return _flee(f)
	if f.unit.hold_left > 0.0:
		f.target = _target_in_range(f)
		if f.target == null:
			f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		else:
			f.unit.play(Unit.Anim.ATTACK, _attack_dir(f.target.cell - f.cell))
		return false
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
	_set_off(f, next)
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

# For a unit holding position: its current target while in range, else the closest
# opponent in range (attack distance), else null.
func _target_in_range(f: Fighter) -> Fighter:
	var cur := f.target
	if cur != null and cur.unit.alive and _in_range(f, cur):
		return cur
	var best: Fighter = null
	var best_d := 0
	for o in _fighters:
		if o.enemy == f.enemy or not _in_range(f, o):
			continue
		var d := _reach_dist(f.cell, o.cell)
		if best == null or d < best_d:
			best = o
			best_d = d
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
# NO_CELL if there is none. Impassable ground and units standing still are routed around;
# cells being entered aren't, since they'll clear (or the entering unit stops there and is
# routed around then).
func _next_cell(f: Fighter) -> Vector2i:
	var blocked := {}
	for o in _fighters:
		if o != f and not o.moving:
			blocked[o.cell] = true
	var heading := _dir_vec(f.unit.dir)
	var path := _route(f.cell, _goal_cells(f, f.target), blocked, heading)
	if path.is_empty():
		# The closest opponent is walled in: head for whichever opponent is nearest by path.
		var goals := {}
		for o in _fighters:
			if o.enemy != f.enemy:
				goals.merge(_goal_cells(f, o))
		path = _route(f.cell, goals, blocked, heading)
	return path[1] if path.size() >= 2 else BattleGrid.NO_CELL

# Unoccupied passable cells (f's own aside) from which f could hit target.
func _goal_cells(f: Fighter, target: Fighter) -> Dictionary:
	var goals := {}
	var r := f.unit.attack_range
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var c := target.cell + Vector2i(dx, dy)
			if _grid.is_passable(c) and _occupant.get(c, f) == f:
				goals[c] = true
	return goals

# Half-steps of walking time through a cell: 1 on open ground, more in (slower) forest.
func _half_cost(c: Vector2i) -> int:
	return roundi(1.0 / FOREST_SPEED) if _grid.has_tree(c) else 1

# Quickest 4-directional cell path from from_cell to any goal, from_cell included; empty if
# none. A step costs the time of its two halves (see _step), so forest is avoided when going
# around is quicker. Among equally quick paths, prefers ones that keep going in `heading`
# (fewer turns). Dijkstra with a bucket queue, as costs are small whole numbers.
func _route(from_cell: Vector2i, goals: Dictionary, blocked: Dictionary, heading: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if goals.is_empty():
		return out
	var dirs: Array[Vector2i] = [heading]
	for d in DIRS:
		if d != heading:
			dirs.append(d)
	var cost := {from_cell: 0}
	var prev := {from_cell: from_cell}
	var buckets: Array = [[from_cell]]  # buckets[k]: cells reached at cost k (maybe stale)
	var k := 0
	while k < buckets.size():
		var bucket: Array = buckets[k]
		var i := 0
		while i < bucket.size():
			var n: Vector2i = bucket[i]
			i += 1
			if cost[n] != k:
				continue  # reached more cheaply since
			if goals.has(n):
				while n != from_cell:
					out.push_front(n)
					n = prev[n]
				out.push_front(from_cell)
				return out
			for d in dirs:
				var m := n + d
				if blocked.has(m) or not _grid.is_passable(m):
					continue
				var c := k + _half_cost(n) + _half_cost(m)
				if cost.has(m) and cost[m] <= c:
					continue
				cost[m] = c
				prev[m] = n
				while buckets.size() <= c:
					buckets.append([])
				buckets[c].append(m)
		k += 1
	return out

# One hit per attack animation cycle, if the target is still alive and in range.
func _on_cycle_finished(f: Fighter) -> void:
	if _done or not f.unit.alive or f.moving or f.unit.anim != Unit.Anim.ATTACK:
		return
	var t := f.target
	if t == null or not t.unit.alive or not _in_range(f, t):
		return
	if f.unit.projectile_tex == null:
		_hit(f.unit, _grid.elevation_at(f.cell), t)
		return
	# Ranged: the damage lands with the projectile (if the target is still alive by then),
	# from the height the shooter fired from.
	var elev := _grid.elevation_at(f.cell)
	var p: Projectile = Projectile.create(f.unit.projectile_tex, f.unit.body_center(), t.unit.body_center)
	p.landed.connect(func():
		if not _done and t.unit.alive:
			_hit(f.unit, elev, t))
	_grid.add_effect(p)

# Deals attacker's damage to t: less t's defense (at least 1), more from higher ground
# (attacker_elev is the attacker's height), less if t is in forest.
func _hit(attacker: Unit, attacker_elev: int, t: Fighter) -> void:
	var base := float(maxi(1, attacker.atk - t.unit.def))
	var total := base
	if attacker_elev > _grid.elevation_at(t.cell):
		total *= HIGH_GROUND_BONUS
	if _grid.has_tree(t.cell):
		total *= FOREST_DAMAGE
	t.unit.hp -= total
	t.unit.flash()
	# The total dealt, and how much the terrain added or took off. Attacker's side color.
	_grid.add_effect(DamageText.create(t.unit.damage_text_pos(), total, total - base, attacker.health_color()))
	if t.unit.hp <= 0:
		_kill(t)

func _kill(f: Fighter) -> void:
	f.unit.alive = false
	f.unit.play(Unit.Anim.DEATH, f.unit.dir)
	_fighters.erase(f)
	_occupant.erase(f.cell)
	if f.unit.loot > 0:
		var amount := f.unit.loot
		f.unit.loot = 0
		gold_returned += amount
		loot_returned.emit(f.unit, amount)
	if f.enemy:
		_check_flee()
	_check_end()

func _check_end() -> void:
	var players := survivors(false).size()
	var foes := survivors(true).size()
	if _done or (players > 0 and foes > 0):
		return
	_done = true
	for f in _fighters:
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		f.unit.hold_left = 0.0  # stop the countdown display
	await get_tree().create_timer(END_DELAY).timeout
	finished.emit(foes == 0, players, foes)
