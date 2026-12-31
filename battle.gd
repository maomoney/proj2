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
# A unit set to hold a post (Unit.hold_post) guards the cell it starts on: it attacks any
# opponent in range, goes after any that comes within its guard radius (Unit.guard_radius) of
# the post, and walks back to the post once none is left there. Bonuses for holding count while
# it's within that radius (Unit.on_post).
#
# Rout (see _rout): a unit routed runs for the field's edge like a fleeing one and counts as
# fleeing for bonuses and rewards (Chariots' Charge, Din, Raiders, Horn Blowers, ... rout either
# side). A routed enemy drops what it carries (given back) and can't loot; a routed player
# unit that gets away is out of the battle, back with the army after.
#
# Charge: a unit with a "charge" (Unit.charge) that has walked CHARGE_CELLS cells since its last
# strike adds it to its next hit.
#
# Walls (Palisades, Sappers' barricades) can't be walked through by enemies; Stake Fields slow
# enemies around them; Bastion Towers shoot the nearest enemy in reach.
#
# Units with a "projectile" (e.g. bowmen) shoot it at the end of each attack cycle; the
# damage lands when it does. A "piercing" one (e.g. the ballista's bolt) flies straight past
# its target to the end of the shooter's range, hitting every opponent it passes.
#
# Enemies loot, each at most once a battle: one that hasn't looted yet, arriving on a cell of
# a building not yet looted this battle, and not guarded (a player unit on it or on a cell next
# to it, diagonals included), takes its loot (see _building_loot) and carries it (Unit.loot)
# until it's killed, which gives it back (loot_returned). Loot never takes more than the player
# has: gold, science and stockpiled resources never go below 0. An enemy with
# no player unit within LOOT_THRESHOLD heads for the nearest building it could loot (else it
# fights). One carrying loot flees at once: it stops fighting and heads for the battlefield's
# edge (BattleGrid.is_escape_cell) at LOOTER_SPEED, escaping with what it carries. An enemy left standing idle
# (no target or way forward) for IDLE_FLEE_THRESHOLD seconds flees too.
#
# A unit killed mid-swing still lands that blow if it would within LAST_STRIKE_T, then dies:
# evenly matched units that started attacking a moment apart can take each other down. The
# battle ends when either side has no units left on the field; once the player has none, it
# goes on as a plunder first (see PLUNDER_TIMEOUT): the enemies loot what they can reach and
# flee with it. No one left on either side (all enemies killed or escaped too) is a draw.

signal finished(victory: bool, player_left: int, enemy_left: int)
# Loot amounts are by key: "gold", "science" or a resource (GameState.RESOURCES) -> amount.
signal looted(unit: Unit, amounts: Dictionary)         # an enemy took amounts from a building
signal loot_returned(unit: Unit, amounts: Dictionary)  # a killed enemy gave back what it carried
signal bounty_paid(unit: Unit, amounts: Dictionary)    # an enemy killed (killReward, plus fleeingKillReward if it fled) or routed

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
# Cells a unit must walk since its last strike for its next hit to be a Charge (Unit.charge).
const CHARGE_CELLS := 3
# Seconds from the start the policies' "openingAtk" counts (Ambushers).
const OPENING_T := 5.0
# Share of its hp below which a Charge with "chargeRout" routs the target (Chariots).
const CHARGE_ROUT_BELOW := 0.5
# Seconds after a stagger ends before the unit can be staggered again (no stun locks).
const STAGGER_IMMUNE_T := 0.5
# Seconds between a Bastion Tower's looks for a target while it has none in reach.
const TOWER_RETRY := 0.25
const TOWER_SHOT := preload("res://assets/units/arrow.png")
const TOWER_HEIGHT := 24.0  # px above its map cell's center a tower's shots leave from
const BARRICADE_COLOR := Color(0.45, 0.3, 0.15)
const BARRICADE_DARK := Color(0.25, 0.15, 0.08)
# Damage multiplier for a hit on a unit in a forest cell.
const FOREST_DAMAGE := 0.75
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
# Share of a building's total yield (each resource, gold and science it yields, workers and
# bonuses included) an enemy loots from it, rounded up; of its shop cost in gold for a
# building that yields nothing.
const LOOT_FRACTION := 1.0
# An enemy that hasn't looted goes looting while no player unit is within this many cells
# (attack distance, diagonals included); closer, it fights.
const LOOT_THRESHOLD := 2
# Seconds an enemy that found no building it could reach waits before looking again (each
# look searches for a route, the battle's costliest step).
const LOOT_RETRY_DELAY := 0.5
# Seconds an enemy may stand idle (not walking, attacking or holding position) before it flees.
const IDLE_FLEE_THRESHOLD := 5.0
# A unit killed this close (seconds) to the end of its attack cycle lands that hit before it
# dies (see _hit). Covers part of a step's head start (a step takes ~0.5 s at speed 1), so
# even 1v1 fights can end in a draw.
const LAST_STRIKE_T := 0.3
# The battle runs in fixed steps of TICK seconds, GameState.battle_speed of them per second
# of real time (at most MAX_TICKS a frame), so playback speed and frame rate never change
# what happens: units' attack cycles and projectiles are stepped with it (sim_clock).
const TICK := 1.0 / 60.0
const MAX_TICKS := 16
# A swing (attack cycle) started on a target in range is finished, and lands, as long as the
# target is within this many cells beyond the attacker's range when it ends: a target stepping
# away mid-swing (e.g. fleeing) still takes the blow instead of the attacker giving chase.
const SWING_GRACE := 1
# Walking speed (and walk animation speed) of fleeing enemies, so they can be caught: at this
# pace a step outlasts an attack cycle, so one stepping away mid-swing stays within SWING_GRACE.
const FLEE_SPEED := 0.8
# Walking speed (and walk animation speed) of enemies carrying loot, fleeing or not: weighed
# down, so pursuers have time to catch them. Instead of FLEE_SPEED, not on top of it.
const LOOTER_SPEED := 0.5
# Seconds a unit whose next cell was taken waits before looking for a route again. It still re-targets and attacks every tick meanwhile; only the
# path search, the battle's costliest step, is throttled.
const REPLAN_DELAY := 0.15
# The longer wait after a search found no route at all (or the unit is boxed in, so it didn't
# search): in a crowd that's usually still true a moment later, and failed searches are the
# costliest kind (they explore everything reachable).
const NO_ROUTE_DELAY := 0.6
# Steps a unit walks along a planned route before planning afresh (see _follow_path): routes
# were the battle's costliest work when planned at every cell. It replans sooner when its way
# or its goal changes.
const REPATH_STEPS := 4
# Cells beyond the fighters' bounding box a route may use (see _route_bounds): it keeps a
# search for a boxed-in target from flooding the whole field.
const ROUTE_MARGIN := 6
# A piercing projectile's speed (px/s), and how close (px) it must pass to a unit's body to hit it.
const PIERCE_SPEED := 400.0
const PIERCE_RADIUS := BattleGrid.CELL_SIZE * 0.5
# Once the player has no units left, at most this many seconds of plundering (see _plunder)
# before the battle ends anyway, in case enemies keep blocking each other's way out.
const PLUNDER_TIMEOUT := 20.0
# Seconds an escaping enemy takes to fade from the field.
const ESCAPE_FADE_T := 0.4

class Fighter:
	var unit: Unit
	var enemy := false
	var target: Fighter = null
	var cell := Vector2i.ZERO  # the one cell it occupies: where it stands, or the one it's entering
	var moving := false        # walking into `cell` from the neighbor it left
	var from_cell := Vector2i.ZERO  # while moving: the neighbor it left
	var fleeing := false       # heading for the edge to escape (an enemy carrying loot or idle; anyone routed)
	var idle_time := 0.0       # seconds an enemy has stood idle in a row (see IDLE_FLEE_THRESHOLD)
	var replan_left := 0.0     # seconds until it may search for a route again (see REPLAN_DELAY)
	var has_looted := false    # an enemy that took loot from a building: it loots no more (see _loot)
	var no_loot := false       # an enemy whose last look found no building it could reach (see _loot_step)
	var loot_retry_left := 0.0 # seconds until it looks for one again (see LOOT_RETRY_DELAY)
	# The rest of its last planned route (next cell first; see _follow_path), what it was for
	# (the target fought, or null for looting) and how many steps of it were taken since.
	var path: Array[Vector2i] = []
	var path_target: Fighter = null
	var path_steps := 0
	# Killed mid-swing (see LAST_STRIKE_T): seconds until it dies anyway if its last strike
	# hasn't landed by then; -1 while it isn't dying. A dying unit no longer moves or decides.
	var dying_left := -1.0
	var routed := false        # routed (see _rout): fleeing too
	var post := Vector2i.ZERO  # the cell it started on: the post it guards if it holds one
	var walked := 0            # cells walked since its last strike (see CHARGE_CELLS)
	var stagger_left := 0.0    # seconds it stands staggered (Slingers' hits): no moving or attacking
	var stagger_cd := 0.0      # seconds until it can be staggered again
	var horn_left := 0.0       # seconds until its horn sounds (Horn Blowers)
	var rush_left := 0.0       # seconds of its War Camp rush left, at rush_speed
	var rush_speed := 1.0

	func center() -> Vector2:
		return unit.center()

var _fighters: Array[Fighter] = []  # living units only
var _occupant := {}  # Vector2i -> Fighter: the unit occupying each cell (see Fighter.cell)
var _grid: BattleGrid = null
var _done := false
var escaped := 0         # enemies that fled off the field
var _escaped_loot := {}  # loot amounts (see `looted`) they took with them
var looted_total := {}   # all loot enemies took this battle
var returned_total := {} # what killed enemies gave back
var bounty_total := {}   # what enemies killed paid (see bounty_paid)
var _building_loot := {} # map cell -> loot amounts its building gives at most (see _loot_for)
var _stock_cache := {}   # loot key -> what the player has to lose now (see _stocks); {}: stale
var _escape_cells: Array[Vector2i] = []  # the field's edge, where fleeing enemies leave it
var _projectiles: Array[Projectile] = []  # in flight, stepped with the battle
var _clock := 0.0  # real time scaled by the playback speed, not yet stepped through
var _foe_goals_cache := {}  # Vector2i(side, range) -> goals, this tick's (see _any_foe_goals)
var _route_bounds := Rect2i()  # where routes may go this tick: the fighters' box plus ROUTE_MARGIN
var _plunder := false     # the player has no units left: enemies loot what they can, then leave
var _plunder_time := 0.0  # seconds plundering so far (see PLUNDER_TIMEOUT)
var _time := 0.0          # seconds of combat so far
var routs := 0            # enemies routed this battle
var routed_players := 0   # player units routed this battle
var charges := 0          # Charges landed this battle
var _walls := {}          # Vector2i -> true: cells enemies can't enter (Palisades, barricades)
var _slow := {}           # Vector2i -> enemies' speed multiplier there (Stake Fields)
var _towers: Array = []   # Bastion Towers: {"rect": Rect2i of its cells, "range", "interval", "damage", "left", "from"}
var _isolation := {}      # Fighter -> cells to its nearest ally, this tick's (see _isolation_of)

func start(grid: BattleGrid, players: Array, enemies: Array) -> void:
	_grid = grid
	for u in players:
		_add(u, false)
	for u in enemies:
		_add(u, true)
	for m: Vector2i in grid.building_map_cells():
		var loot := _loot_for(m, grid.building_at(m * BattleGrid.SUBDIV))
		if not loot.is_empty():
			_building_loot[m] = loot
	for x in BattleGrid.GRID_COLS:
		for y in BattleGrid.GRID_ROWS:
			if grid.is_escape_cell(Vector2i(x, y)):
				_escape_cells.append(Vector2i(x, y))
	_add_buildings()
	_apply_position_bonuses()
	_add_barricades()
	_check_end()

# The town buildings' battle effects: walls (cells enemies can't enter), Stake Fields' slow
# zones and Bastion Towers.
func _add_buildings() -> void:
	var n := BattleGrid.SUBDIV
	for m: Vector2i in _grid.building_map_cells():
		var data: Dictionary = GameState.card_data(_grid.building_at(m * n))  # with its upgrades
		var rect := Rect2i(m * n, Vector2i.ONE * n)
		if bool(data.get("wall", false)):
			for x in range(rect.position.x, rect.end.x):
				for y in range(rect.position.y, rect.end.y):
					_walls[Vector2i(x, y)] = true
		var zone: Dictionary = data.get("slowZone", {})
		if not zone.is_empty():
			var area := rect.grow(int(zone.get("radius", 0)) * n)
			for x in range(area.position.x, area.end.x):
				for y in range(area.position.y, area.end.y):
					var c := Vector2i(x, y)
					_slow[c] = minf(float(_slow.get(c, 1.0)), float(zone.get("mult", 1.0)))
		var tower: Dictionary = data.get("tower", {})
		if not tower.is_empty():
			var from := _grid.cell_center(m * n) + Vector2.ONE * (BattleGrid.CELL_SIZE / 2.0)
			from.y -= _grid.lift_of(m * n) + TOWER_HEIGHT
			_towers.append({"rect": rect, "range": int(tower.get("range", 1)), "interval": float(tower.get("interval", 1.0)),
				"damage": float(tower.get("damage", 1)), "left": 0.0, "from": from})

# Sappers wall off the cells in front of them (toward the enemies: the cell ahead and the one
# beside it), if free and passable.
func _add_barricades() -> void:
	var foes := Vector2.ZERO
	var count := 0
	for f in _fighters:
		if f.enemy:
			foes += Vector2(f.cell)
			count += 1
	if count == 0:
		return
	foes /= count
	for f in _fighters:
		if f.enemy or f.unit.barricade <= 0:
			continue
		var ahead := _dir_vec(_dir_of(Vector2i((foes - Vector2(f.cell)).round())))
		var side := Vector2i(ahead.y, ahead.x)
		var cells: Array[Vector2i] = [f.cell + ahead, f.cell + ahead + side, f.cell + ahead - side, f.cell + ahead * 2]
		var placed := 0
		for c in cells:
			if placed >= f.unit.barricade:
				break
			if not _grid.is_passable(c) or _occupant.has(c) or _walls.has(c):
				continue
			_walls[c] = true
			placed += 1
			_grid.add_prop(_barricade_node(c))

# A row of sharpened stakes standing on battle cell c.
func _barricade_node(c: Vector2i) -> Node2D:
	var node := Node2D.new()
	var s := BattleGrid.CELL_SIZE
	node.position = _grid.cell_center(c) + Vector2(0.0, s / 2.0 - 1.0)
	var lift := _grid.lift_of(c)
	node.draw.connect(func() -> void:
		for i in 4:
			var x := -s / 2.0 + 4.0 + i * (s - 8.0) / 3.0
			var base := -lift - 4.0
			var tip := Vector2(x + 3.0, base - 14.0)
			node.draw_colored_polygon(PackedVector2Array([Vector2(x - 2.0, base), tip, Vector2(x + 2.0, base)]), BARRICADE_DARK)
			node.draw_line(Vector2(x, base), tip, BARRICADE_COLOR, 2.0)
		node.draw_rect(Rect2(-s / 2.0 + 2.0, -lift - 6.0, s - 4.0, 2.0), BARRICADE_DARK))
	return node

# Each unit's position bonus (see position_bonus), from where it and its allies stand as
# combat starts, kept all combat.
func _apply_position_bonuses() -> void:
	var aura_radius := 0
	for f in _fighters:
		aura_radius = maxi(aura_radius, int(f.unit.aura.get("radius", 0)))
	for f in _fighters:
		var allies: Array[Unit] = []
		var nearby: Array[Unit] = []
		for o in _fighters:
			if o == f or o.enemy != f.enemy:
				continue
			var d := _reach_dist(f.cell, o.cell)
			if d <= 1:
				allies.append(o.unit)
			if d <= aura_radius:
				nearby.append(o.unit)
		var bonus := position_bonus(f.unit, allies, nearby)
		f.unit.neighbor_atk = bonus["atk"]
		f.unit.neighbor_def = bonus["def"]
		f.unit.range_bonus = bonus["range"]
		f.unit.neighbor_rows = bonus["rows"]
		f.unit.guard_radius = Unit.GUARD_RADIUS + int(bonus["guardRadius"])
		f.unit.fire_rate_bonus = float(bonus["fireRate"])
		if bool(bonus["freeCharge"]):
			f.walked = CHARGE_CELLS
		f.rush_left = float(bonus["rushTime"])
		f.rush_speed = float(bonus["rushSpeed"])
		if not f.enemy:  # Railways
			var rush := GameState.track_rush()
			f.rush_left = maxf(f.rush_left, float(rush["time"]))
			f.rush_speed = maxf(f.rush_speed, float(rush["speed"]))
		f.horn_left = float(f.unit.horn.get("interval", 0.0))

# What u gets from where it stands: its neighbor bonus (see neighbor_bonus) with allies (the
# 8 cells around it), the auras of the allies nearby (within their radius; see aura_bonus),
# plus the site bonus of the town buildings around its map cell (see GameState.site_bonus).
# {"atk", "def", "range", "guardRadius", "rows"} and the site's other effects
# (GameState.SITE_EFFECTS).
static func position_bonus(u: Unit, allies: Array[Unit], nearby: Array[Unit] = []) -> Dictionary:
	var out := neighbor_bonus(u, allies)
	out["guardRadius"] = 0
	var aura := aura_bonus(u, nearby)
	for stat: String in ["atk", "def", "guardRadius"]:
		out[stat] = int(out.get(stat, 0)) + int(aura[stat])
	out["rows"].append_array(aura["rows"])
	var site := GameState.site_bonus(u.card_id, BattleGrid.map_cell_of(u.cell))
	for stat: String in ["atk", "def", "range"]:
		out[stat] = int(out.get(stat, 0)) + int(site[stat])
	out["rows"].append_array(site["rows"])
	for k: String in GameState.SITE_EFFECTS:
		out[k] = site[k]
	return out

# What the "aura" of allies in nearby (Standard Bearers) gives u: each kind's stats once, if u is
# within its radius. {"atk", "def", "guardRadius", "rows"}.
static func aura_bonus(u: Unit, nearby: Array[Unit]) -> Dictionary:
	var out := {"atk": 0, "def": 0, "guardRadius": 0, "rows": []}
	var counted := {}
	for a in nearby:
		if a == u or a.aura.is_empty() or counted.has(a.card_id):
			continue
		var r := int(a.aura.get("radius", 0))
		if maxi(absi(a.cell.x - u.cell.x), absi(a.cell.y - u.cell.y)) > r:
			continue
		counted[a.card_id] = true
		var name: String = CardData.UNITS.get(a.card_id, {}).get("name", a.card_id)
		for stat: String in ["atk", "def", "guardRadius"]:
			var n := int(a.aura.get(stat, 0))
			if n != 0:
				out[stat] += n
				out["rows"].append([name, "%+d %s" % [n, "guard radius" if stat == "guardRadius" else stat]])
	return out

# What u's card "neighborBonus" (neighbor card id or unit type -> {"atk"/"def": n}) adds with
# allies on the 8 cells around it: n per ally of that card or type (both, if it matches both);
# plus each ally's "givesNeighborBonus" ({"atk"/"def": n} for every unit around it).
# {"atk", "def", "rows": [label, value] per key matched, e.g. ["Near Bowman x2", "+2 atk"]}.
static func neighbor_bonus(u: Unit, allies: Array[Unit]) -> Dictionary:
	var out := {"atk": 0, "def": 0, "rows": []}
	var all := CardData.get_all()
	var bonus: Dictionary = all.get(u.card_id, {}).get("neighborBonus", {})
	for key: String in bonus:
		var n := 0
		for a in allies:
			if a.card_id == key or a.unit_types.has(key):
				n += 1
		if n == 0:
			continue
		var stats: Dictionary = bonus[key]
		var name: String = CardData.UNITS[key]["name"] if CardData.UNITS.has(key) else key.capitalize()
		for stat in ["atk", "def"]:
			var amount := n * int(stats.get(stat, 0))
			if stats.has("max"):  # e.g. Bowmen: at most +2 however many
				amount = mini(amount, int(stats["max"]))
			if amount != 0:
				out[stat] += amount
				out["rows"].append(["Near %s x%d" % [name, n], "%+d %s" % [amount, stat]])
	# What allies give the units around them (their "givesNeighborBonus", e.g. Shieldbearers).
	var givers := {}  # card id -> how many around u
	for a in allies:
		if all.get(a.card_id, {}).has("givesNeighborBonus"):
			givers[a.card_id] = int(givers.get(a.card_id, 0)) + 1
	for id: String in givers:
		# The player's givers with their upgrades (Bronze Shields).
		var gives: Dictionary = (all[id] if u.enemy else GameState.card_data(id))["givesNeighborBonus"]
		# Shieldbearers give twice as much to allies holding a post.
		var mult := 2 if bool(all[id].get("holdingDouble", false)) and u.hold_post else 1
		for stat in ["atk", "def"]:
			var amount: int = givers[id] * int(gives.get(stat, 0)) * mult
			if amount != 0:
				out[stat] += amount
				out["rows"].append(["Near %s x%d" % [all[id].get("name", id), givers[id]], "%+d %s" % [amount, stat]])
	return out

# Loot the enemies took and kept (amounts by key, see `looted`): what escaped with them, plus
# what the ones still on the field carry (all of it once the battle is over).
func loot_lost() -> Dictionary:
	var total := _escaped_loot.duplicate()
	for f in _fighters:
		if f.enemy:
			_add_amounts(total, f.unit.loot)
	return total

# Adds amounts (loot key -> int) into into.
static func _add_amounts(into: Dictionary, amounts: Dictionary) -> void:
	for k: String in amounts:
		into[k] = int(into.get(k, 0)) + int(amounts[k])

# Surviving units of one side.
func survivors(enemy: bool) -> Array[Unit]:
	var out: Array[Unit] = []
	for f in _fighters:
		if f.enemy == enemy and f.dying_left < 0.0:  # the dying are as good as dead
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
	u.on_post = true
	f.post = f.cell
	u.cycle_finished.connect(_on_cycle_finished.bind(f))
	if u.release_frame >= 0:
		u.released.connect(_on_released.bind(f))
	u.sim_clock = true
	_fighters.append(f)
	_occupant[f.cell] = f

func _process(delta: float) -> void:
	_clock += delta * GameState.battle_speed
	var ticks := 0
	while _clock >= TICK and ticks < MAX_TICKS:
		_clock -= TICK
		ticks += 1
		_tick(TICK)
	if ticks == MAX_TICKS:
		_clock = minf(_clock, TICK)  # too far behind (a long frame): drop it rather than catch up

# One fixed step of the battle: projectiles fly, units animate (an attack cycle ending lands a
# hit), then each unit walks or decides.
func _tick(delta: float) -> void:
	for p in _projectiles:
		if is_instance_valid(p):
			p.advance(delta)
	_projectiles = _projectiles.filter(func(p: Projectile) -> bool: return is_instance_valid(p) and not p.is_queued_for_deletion())
	for f in _fighters.duplicate():
		f.unit.advance_anim(delta)
	# Units walk the flat field and are just drawn at the ground's height; elevation only
	# matters for damage (high ground bonus, see _on_cycle_finished).
	for f in _fighters:
		f.unit.lift = move_toward(f.unit.lift, _grid.lift_at(f.center()), CLIMB_SPEED * delta)
	if _done:
		return
	_time += delta
	for f in _fighters:
		f.replan_left = maxf(0.0, f.replan_left - delta)
		f.loot_retry_left = maxf(0.0, f.loot_retry_left - delta)
		f.stagger_left = maxf(0.0, f.stagger_left - delta)
		f.stagger_cd = maxf(0.0, f.stagger_cd - delta)
		f.rush_left = maxf(0.0, f.rush_left - delta)
		if f.unit.hold_post:
			f.unit.on_post = _reach_dist(f.cell, f.post) <= f.unit.guard_radius
	_route_bounds = _fighters_box().grow(ROUTE_MARGIN)
	_foe_goals_cache.clear()
	_isolation.clear()
	_sound_horns(delta)
	_fire_towers(delta)
	_update_marks()
	for f in _fighters.duplicate():
		if not f.unit.alive:
			continue
		if f.dying_left >= 0.0:
			f.dying_left -= delta
			if f.dying_left < 0.0:
				_kill(f)
		else:
			_step(f, delta)
	_check_idle(delta)
	if _plunder:
		_plunder_time += delta
		if _plunder_over():
			_finish()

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
			var slow := FOREST_SPEED if _grid.has_tree(here) and not f.unit.forest_stride else 1.0
			if not f.unit.loot.is_empty():
				slow *= LOOTER_SPEED
			elif f.fleeing:
				slow *= FLEE_SPEED
			if f.enemy:
				slow *= float(_slow.get(here, 1.0))
			if f.rush_left > 0.0:
				slow *= f.rush_speed
			# Walk animation pace matches the ground speed: speed 2 (cavalry) steps twice as fast.
			f.unit.move_anim_scale = slow * f.unit.speed
			var v := SPEED_PX * f.unit.speed * slow
			var seg := d - half if leaving else d  # to the cells' border, or to the center
			if seg > v * time:
				f.unit.set_center(c.move_toward(goal, v * time))
				return
			f.unit.set_center(c.move_toward(goal, seg))
			time -= seg / v
			if not leaving:
				f.moving = false
				f.walked += 1
				if f.enemy:
					_loot(f)
			continue
		if f.stagger_left > 0.0:
			f.unit.play(Unit.Anim.IDLE, f.unit.dir)
			return
		if not _decide(f):
			return

# An enemy arriving on a building's cell loots it, if the enemy hasn't looted yet this battle,
# no one has looted the building, no player unit guards it (see _guarded), and there's something
# to take (see _loot_take): carried until the enemy dies or escapes, fleeing with it at once. A
# guarded building stays unlooted for later.
func _loot(f: Fighter) -> void:
	if f.has_looted:
		return
	if _grid.building_at(f.cell).is_empty() or _grid.is_looted(f.cell) or _guarded(f.cell):
		return
	var take := _loot_take(f.cell)
	if take.is_empty():
		return
	_grid.set_looted(f.cell)
	f.has_looted = true
	var carried := f.unit.loot.duplicate()
	_add_amounts(carried, take)
	f.unit.loot = carried
	_add_amounts(looted_total, take)
	_stock_cache = {}
	f.fleeing = true
	f.target = null
	looted.emit(f.unit, take)

# The most the building card_id on map cell m gives up (loot key -> amount, zeros left out):
# LOOT_FRACTION of each part of its total yield (its own, its workers' and the bonuses it gets),
# rounded up; for a building that yields nothing, of its shop cost in gold. Nothing from a
# "lootProof" one, nor from a wall (Palisades: enemies can't get in). The policies' lootFraction scales it.
static func _loot_for(m: Vector2i, card_id: String) -> Dictionary:
	var data: Dictionary = CardData.get_all().get(card_id, {})
	if card_id.is_empty() or bool(data.get("lootProof", false)) or bool(data.get("wall", false)):
		return {}
	var info := GameState.building_yields(m)
	var total := {}
	for part: String in ["own", "workers", "received"]:
		for k: String in info[part]:
			var key := "gold" if k == "coin" else k
			total[key] = int(total.get(key, 0)) + int(info[part][k])
	var fraction := LOOT_FRACTION * GameState.policy_mult("lootFraction")
	var loot := {}
	for k: String in total:
		if total[k] > 0:
			loot[k] = ceili(total[k] * fraction)
	if total.values().all(func(v: int) -> bool: return v <= 0):
		var gold := ceili(int(CardData.get_all().get(card_id, {}).get("storeCost", 0)) * fraction)
		if gold > 0:
			loot["gold"] = gold
	return loot

# The terrain of battle cell c's map cell, for the stats panels: water, forest, hill, both
# ("Forest, Hill") or grassland.
static func terrain_name(grid: BattleGrid, c: Vector2i) -> String:
	if grid.has_water(c):
		return "Water"
	var hill := grid.elevation_at(c) > 0
	if grid.has_tree(c):
		return "Forest, Hill" if hill else "Forest"
	return "Hill" if hill else "Grassland"

# The combat effects of the ground on battle cell c, as [label, value] rows for the stats panels:
# water can't be crossed; forest cuts the damage taken there (FOREST_DAMAGE) and slows walking
# (FOREST_SPEED); raised ground adds HIGH_GROUND_BONUS to hits on lower ground. Empty for none.
static func terrain_effects(grid: BattleGrid, c: Vector2i) -> Array:
	var rows := []
	if grid.has_water(c):
		rows.append(["Impassable", ""])
		return rows
	if grid.has_tree(c):
		rows.append(["Dmg taken", "-%d%%" % roundi((1.0 - FOREST_DAMAGE) * 100.0)])
		rows.append(["Speed", "-%d%%" % roundi((1.0 - FOREST_SPEED) * 100.0)])
	if grid.elevation_at(c) > 0:
		rows.append(["Dmg to non-hill", "+%d%%" % roundi((HIGH_GROUND_BONUS - 1.0) * 100.0)])
	return rows

# What an enemy looting the building on battle cell c would take now: its loot (see _loot_for),
# each part capped at what the player has (see _stocks); zeros left out.
func _loot_take(c: Vector2i) -> Dictionary:
	var loot: Dictionary = _building_loot.get(BattleGrid.map_cell_of(c), {})
	var take := {}
	if loot.is_empty():
		return take
	var stocks := _stocks()
	for k: String in loot:
		var amount := mini(int(loot[k]), int(stocks.get(k, 0)))
		if amount > 0:
			take[k] = amount
	return take

# What the player has to lose, by loot key: gold, science, and each resource's stockpile (what
# enemies took off already is gone from it, see Battlefield), none below 0. Cached until loot
# changes hands.
func _stocks() -> Dictionary:
	if _stock_cache.is_empty():
		_stock_cache = {"gold": maxi(0, GameState.gold), "science": maxi(0, GameState.science)}
		var avail := GameState.available_resources()
		for r in GameState.RESOURCES:
			_stock_cache[r] = maxi(0, int(avail.get(r, 0)))
	return _stock_cache

# Times how long each enemy has stood idle; one idle for IDLE_FLEE_THRESHOLD seconds flees.
func _check_idle(delta: float) -> void:
	if _plunder:  # no one left to flee from
		return
	for f in _fighters:
		if not f.enemy or f.fleeing:
			continue
		if f.moving or f.unit.anim != Unit.Anim.IDLE:
			f.idle_time = 0.0
			continue
		f.idle_time += delta
		if f.idle_time >= IDLE_FLEE_THRESHOLD:
			f.fleeing = true
			f.target = null

# Whether a player unit occupies a cell of the building on battle cell c (its map cell's
# SUBDIV x SUBDIV cells) or one next to them, diagonals included.
func _guarded(c: Vector2i) -> bool:
	var m := BattleGrid.map_cell_of(c)
	var area := Rect2i(m * BattleGrid.SUBDIV, Vector2i.ONE * BattleGrid.SUBDIV).grow(1)
	for o in _fighters:
		if not o.enemy and area.has_point(o.cell):
			return true
	return false

# A fleeing enemy on its cell: escape if it's on the edge, else set off along the quickest way
# to it (true), or wait for one to open up.
func _flee(f: Fighter) -> bool:
	if f.cell in _escape_cells:
		_escape(f)
		return false
	if f.replan_left > 0.0:
		return false
	var next := BattleGrid.NO_CELL
	if not _boxed_in(f):
		var blocked := _blocked_cells(f)
		var goals := {}
		for c in _escape_cells:
			if _occupant.get(c, f) == f:
				goals[c] = true
		var path := _route(f.cell, goals, blocked, _dir_vec(f.unit.dir), Rect2i())  # to the edge: unbounded
		next = path[1] if path.size() >= 2 else BattleGrid.NO_CELL
	if next == BattleGrid.NO_CELL or _occupant.has(next) or f.unit.speed <= 0:
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		f.replan_left = NO_ROUTE_DELAY if next == BattleGrid.NO_CELL else REPLAN_DELAY
		return false
	_set_off(f, next)
	return true

# Leaves the battle off the field's edge, keeping its loot; fades out. (A routed player unit
# just leaves.)
func _escape(f: Fighter) -> void:
	if f.enemy:
		escaped += 1
		_add_amounts(_escaped_loot, f.unit.loot)
	_fighters.erase(f)
	_occupant.erase(f.cell)
	f.unit.play(Unit.Anim.IDLE, f.unit.dir)
	f.unit.alive = false  # out of the fight (hides its bars)
	f.unit.sim_clock = false  # its idle plays on through the fade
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
	# Mid-swing at a target that may have stepped out of range: finish the swing (SWING_GRACE).
	if _swing_reaches(f):
		_play_attack(f, f.target.cell - f.cell)
		return false
	if f.unit.skirmish > 0:
		var back := _fall_back_cell(f)
		if back != BattleGrid.NO_CELL:
			_set_off(f, back)
			return true
	if f.unit.hold_post:
		return _guard(f)
	if f.enemy and not f.has_looted and not _foe_within(f, LOOT_THRESHOLD):
		var step := _loot_step(f)
		if step != LootStep.NONE:
			return step == LootStep.SET_OFF
	f.target = _pick_target(f)
	if f.target == null:
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		return false
	if _in_range(f, f.target):
		_attack_or_await(f)
		return false
	if f.replan_left > 0.0:  # found no way forward a moment ago
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		return false
	var next := _next_cell(f)
	# No route right now, or the next cell is being entered: wait and try again shortly (longer
	# with no route at all, see NO_ROUTE_DELAY).
	if next == BattleGrid.NO_CELL or _occupant.has(next) or f.unit.speed <= 0:
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		f.replan_left = NO_ROUTE_DELAY if next == BattleGrid.NO_CELL else REPLAN_DELAY
		return false
	_set_off(f, next)
	return true

# A unit holding a post (see the top): attacks an opponent in range, else goes after the
# nearest one within its guard radius of the post, else walks back to the post. True if it set off.
func _guard(f: Fighter) -> bool:
	f.target = _target_in_range(f)
	if f.target != null:
		_attack_or_await(f)
		return false
	var r := f.unit.guard_radius
	var best: Fighter = null
	var best_d := 0
	for o in _fighters:
		if o.enemy == f.enemy or _reach_dist(f.post, o.cell) > r:
			continue
		var d := _dist(f.cell, o.cell)
		if best == null or d < best_d:
			best = o
			best_d = d
	if f.replan_left > 0.0:
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		return false
	var next := BattleGrid.NO_CELL
	if best != null:
		f.target = best
		next = _next_cell(f)
	elif f.cell != f.post:
		next = _return_step(f)
	else:
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		return false
	if next == BattleGrid.NO_CELL or _occupant.has(next) or f.unit.speed <= 0:
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		f.replan_left = NO_ROUTE_DELAY if next == BattleGrid.NO_CELL else REPLAN_DELAY
		return false
	_set_off(f, next)
	return true

# The next step of f's way back to its post (or, if another unit stands on it, to a free cell
# next to it), or NO_CELL. The path's target is f itself, marking it as the way back.
func _return_step(f: Fighter) -> Vector2i:
	var goals := {}
	if _occupant.get(f.post, f) == f:
		goals[f.post] = true
	else:
		for d: Vector2i in GameState.NEIGHBOR_DIRS:
			var c: Vector2i = f.post + d
			if _grid.is_passable(c) and _occupant.get(c, f) == f:
				goals[c] = true
	if goals.has(f.cell):
		return BattleGrid.NO_CELL
	var next := _follow_path(f, f, func(end: Vector2i) -> bool: return goals.has(end))
	if next != BattleGrid.NO_CELL:
		return next
	if _boxed_in(f):
		return BattleGrid.NO_CELL
	return _start_path(f, _route(f.cell, goals, _blocked_cells(f), _dir_vec(f.unit.dir), _route_bounds), f)

# For a skirmisher (Slingers): a free neighboring cell that takes it further from the melee
# opponents within its skirmish distance, the furthest such; NO_CELL if none is near (or no
# step helps). One holding a post doesn't leave its guard radius.
func _fall_back_cell(f: Fighter) -> Vector2i:
	if f.moving or f.unit.speed <= 0 or f.unit.anim == Unit.Anim.ATTACK:
		return BattleGrid.NO_CELL
	var threats: Array[Vector2i] = []
	for o in _fighters:
		if o.enemy != f.enemy and o.unit.projectile_tex == null and o.unit.spotter <= 0.0 \
				and not o.fleeing and _reach_dist(f.cell, o.cell) <= f.unit.skirmish:
			threats.append(o.cell)
	if threats.is_empty():
		return BattleGrid.NO_CELL
	var score := func(c: Vector2i) -> int:
		var m := 1 << 20
		for t in threats:
			m = mini(m, _reach_dist(c, t))
		return m
	var best := BattleGrid.NO_CELL
	var best_s: int = score.call(f.cell)
	for d in DIRS:
		var c: Vector2i = f.cell + d
		if not _grid.is_passable(c) or _occupant.has(c) or _walls_block(f, c):
			continue
		if f.unit.hold_post and _reach_dist(c, f.post) > f.unit.guard_radius:
			continue
		var s: int = score.call(c)
		if s > best_s:
			best = c
			best_s = s
	return best

# Whether cell c is a wall to f (enemies can't enter walls).
func _walls_block(f: Fighter, c: Vector2i) -> bool:
	return f.enemy and _walls.has(c)

# Whether an opponent of f is within n cells of it (attack distance, diagonals included).
func _foe_within(f: Fighter, n: int) -> bool:
	for o in _fighters:
		if o.enemy != f.enemy and _reach_dist(f.cell, o.cell) <= n:
			return true
	return false

# An enemy going looting (see LOOT_THRESHOLD): loots the building it stands on (and flees with
# it), sets off along the quickest way to the nearest one it could loot (SET_OFF), or waits for
# its way to clear (WAIT). NONE if no such building is left or none can be reached even with
# every unit out of the way (no_loot): it fights instead.
enum LootStep { NONE, WAIT, SET_OFF }

func _loot_step(f: Fighter) -> LootStep:
	if f.loot_retry_left > 0.0:
		return LootStep.NONE
	var goals := _loot_goals(f)
	f.no_loot = goals.is_empty()
	if f.no_loot:
		f.loot_retry_left = LOOT_RETRY_DELAY
		return LootStep.NONE
	if goals.has(f.cell):
		_loot(f)
		if f.fleeing:
			return LootStep.SET_OFF if _flee(f) else LootStep.WAIT
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		return LootStep.WAIT
	f.target = null
	var next := _follow_path(f, null, func(end: Vector2i) -> bool: return goals.has(end))
	if next != BattleGrid.NO_CELL:
		_set_off(f, next)
		return LootStep.SET_OFF
	if f.replan_left > 0.0:  # found no way forward a moment ago
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		return LootStep.WAIT
	var heading := _dir_vec(f.unit.dir)
	var path := _route(f.cell, goals, _blocked_cells(f), heading, Rect2i())
	next = _start_path(f, path, null)
	if next == BattleGrid.NO_CELL or _occupant.has(next) or f.unit.speed <= 0:
		if f.unit.speed <= 0 or _route(f.cell, goals, _walls if f.enemy else {}, heading, Rect2i()).is_empty():
			f.no_loot = true  # nothing left it could ever reach
			f.loot_retry_left = LOOT_RETRY_DELAY
			return LootStep.NONE
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
		f.replan_left = REPLAN_DELAY  # other units in the way: try again shortly
		return LootStep.WAIT
	_set_off(f, next)
	return LootStep.SET_OFF

# Cells f could loot from: passable, free (or f's own) cells of buildings not yet looted or
# guarded (see _guarded) that have something to take.
func _loot_goals(f: Fighter) -> Dictionary:
	var goals := {}
	for m: Vector2i in _grid.building_map_cells():
		var corner := m * BattleGrid.SUBDIV
		if _grid.is_looted(corner) or _guarded(corner) or _loot_take(corner).is_empty():
			continue
		for dx in BattleGrid.SUBDIV:
			for dy in BattleGrid.SUBDIV:
				var c := corner + Vector2i(dx, dy)
				if _grid.is_passable(c) and _occupant.get(c, f) == f and not _walls_block(f, c):
					goals[c] = true
	return goals

# Whether plundering is over: every enemy left stands with nothing it could loot (no_loot),
# or PLUNDER_TIMEOUT has passed. Those carrying loot flee, and the battle ends (a draw) once
# no one is left.
func _plunder_over() -> bool:
	if _plunder_time >= PLUNDER_TIMEOUT:
		return true
	return _fighters.all(func(f: Fighter) -> bool:
		return not f.moving and not f.fleeing and (f.has_looted or f.no_loot))

# f attacks its target (in range), unless it hasn't started swinging and the target is still
# walking in to fight it: then it waits, facing it, so the two start together when it arrives
# (else the one standing would always strike first; see also LAST_STRIKE_T).
func _attack_or_await(f: Fighter) -> void:
	var dir := _attack_dir(f.target.cell - f.cell)
	if f.unit.anim != Unit.Anim.ATTACK and f.target.moving and f.target.target == f:
		f.unit.play(Unit.Anim.IDLE, dir)
	else:
		_play_attack(f, f.target.cell - f.cell)

# f attacks toward offset v (its target's cell less its own): the row for v's direction
# (see _attack_dir), mirrored if the target is to screen-left (an up/down attack too, see
# Unit.attack_left).
func _play_attack(f: Fighter, v: Vector2i) -> void:
	f.unit.attack_left = v.x < 0
	f.unit.play(Unit.Anim.ATTACK, _attack_dir(v))

# Walking distance: 4-directional steps.
static func _dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

# Attack distance: 8-directional steps, so diagonal neighbors are 1 away.
static func _reach_dist(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))

# Whether f can hit o: o's cell is within f's range (diagonals included), plus extra cells.
func _in_range(f: Fighter, o: Fighter, extra := 0) -> bool:
	return _reach_dist(f.cell, o.cell) <= f.unit.combat_range() + extra

# Whether f is mid-swing at a living target still within its range plus SWING_GRACE.
func _swing_reaches(f: Fighter) -> bool:
	return f.unit.anim == Unit.Anim.ATTACK and not f.moving and f.target != null \
		and f.target.unit.alive and _in_range(f, f.target, SWING_GRACE)

# Keeps the current target while it's in range; otherwise the closest opponent (any one in
# range first), but the current target is kept unless another is clearly closer. A taunting
# opponent within its taunt distance (Wardens) must be targeted first; a unit that
# targetsIsolated (Raiders) goes for the opponent furthest from its own allies.
func _pick_target(f: Fighter) -> Fighter:
	var taunter := _taunter(f)
	if taunter != null:
		return taunter
	var cur := f.target
	if cur != null and cur.unit.alive and _in_range(f, cur):
		return cur
	if f.unit.targets_isolated:
		return _most_isolated(f)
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

# For a unit holding position: a taunting opponent (see _taunter), else its current target
# while in range, else the closest opponent in range (attack distance), else null.
func _target_in_range(f: Fighter) -> Fighter:
	var taunter := _taunter(f)
	if taunter != null and _in_range(f, taunter):
		return taunter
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

# The nearest opponent of f with a taunt (Unit.taunt) that f is within, or null. Fleeing
# units pay no heed.
func _taunter(f: Fighter) -> Fighter:
	if f.fleeing:
		return null
	var best: Fighter = null
	var best_d := 0
	for o in _fighters:
		if o.enemy == f.enemy or o.unit.taunt <= 0 or o.dying_left >= 0.0:
			continue
		var d := _reach_dist(f.cell, o.cell)
		if d <= o.unit.taunt and (best == null or d < best_d):
			best = o
			best_d = d
	return best

# The opponent of f furthest from its nearest ally (see _isolation_of), the nearer to f among
# equals; null if none.
func _most_isolated(f: Fighter) -> Fighter:
	var best: Fighter = null
	var best_key := Vector2i.ZERO
	for o in _fighters:
		if o.enemy == f.enemy:
			continue
		var key := Vector2i(_isolation_of(o), -_dist(f.cell, o.cell))
		if best == null or key > best_key:
			best = o
			best_key = key
	return best

# Cells (attack distance) from o to its nearest living ally, cached for the tick; a large
# number with none.
func _isolation_of(o: Fighter) -> int:
	if _isolation.has(o):
		return _isolation[o]
	var m := 1000
	for a in _fighters:
		if a != o and a.enemy == o.enemy:
			m = mini(m, _reach_dist(a.cell, o.cell))
	_isolation[o] = m
	return m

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
	var r := f.unit.combat_range()
	var t := f.target
	var cached := _follow_path(f, t, func(end: Vector2i) -> bool: return _reach_dist(end, t.cell) <= r)
	if cached != BattleGrid.NO_CELL:
		return cached
	if _boxed_in(f):
		return BattleGrid.NO_CELL
	var blocked := _blocked_cells(f)
	var heading := _dir_vec(f.unit.dir)
	var path := _route(f.cell, _goal_cells(f, f.target), blocked, heading, _route_bounds)
	if path.is_empty():
		# The closest opponent is walled in: head for whichever opponent is nearest by path.
		path = _route(f.cell, _any_foe_goals(f), blocked, heading, _route_bounds)
	return _start_path(f, path, f.target)

# Keeps route (from f's cell on) as f's path, for target (null: looting), and returns its first
# step, or NO_CELL if it has none.
func _start_path(f: Fighter, route: Array[Vector2i], target: Fighter) -> Vector2i:
	f.path = route.slice(1)
	f.path_target = target
	f.path_steps = 0
	return _follow_path(f, target, func(_end: Vector2i) -> bool: return true)

# The next cell of f's planned path, taken off it, if the path still holds: planned for
# target, fewer than REPATH_STEPS steps of it taken, its next cell next to f and free, and its
# end free and still a goal (still_goal). Else NO_CELL (and the path is dropped): plan afresh.
func _follow_path(f: Fighter, target: Fighter, still_goal: Callable) -> Vector2i:
	if f.path.is_empty() or f.path_target != target or f.path_steps >= REPATH_STEPS:
		f.path.clear()
		return BattleGrid.NO_CELL
	var next: Vector2i = f.path[0]
	var end: Vector2i = f.path[-1]
	var d := next - f.cell
	if absi(d.x) + absi(d.y) != 1 or _occupant.has(next) or _occupant.get(end, f) != f or not still_goal.call(end):
		f.path.clear()
		return BattleGrid.NO_CELL
	f.path.remove_at(0)
	f.path_steps += 1
	return next

# Cells routes can't go through: those of units standing still (f aside), and walls for an
# enemy. Walking units are on their way out of theirs.
func _blocked_cells(f: Fighter) -> Dictionary:
	var blocked := _walls.duplicate() if f.enemy else {}
	for o in _fighters:
		if o != f and not o.moving:
			blocked[o.cell] = true
	return blocked

# Whether f can't take a single step: each of the 4 cells around it is impassable or held by a
# unit standing still. No route can exist then, so there's no point searching for one.
func _boxed_in(f: Fighter) -> bool:
	for d in DIRS:
		var c: Vector2i = f.cell + d
		if not _grid.is_passable(c) or _walls_block(f, c):
			continue
		var o: Fighter = _occupant.get(c)
		if o == null or o.moving:
			return false
	return true

# Free passable cells from which a unit of f's side with f's range could hit any opponent:
# worked out once per tick for each side and range (_foe_goals_cache), as units of a crowd
# often all need it in the same tick.
func _any_foe_goals(f: Fighter) -> Dictionary:
	var r := f.unit.combat_range()
	var key := Vector2i(int(f.enemy), r)
	if _foe_goals_cache.has(key):
		return _foe_goals_cache[key]
	var goals := {}
	for o in _fighters:
		if o.enemy == f.enemy:
			continue
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var c := o.cell + Vector2i(dx, dy)
				if not goals.has(c) and not _occupant.has(c) and _grid.is_passable(c):
					goals[c] = true
	_foe_goals_cache[key] = goals
	return goals

# Unoccupied passable cells (f's own aside) from which f could hit target.
func _goal_cells(f: Fighter, target: Fighter) -> Dictionary:
	var goals := {}
	var r := f.unit.combat_range()
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var c := target.cell + Vector2i(dx, dy)
			if _grid.is_passable(c) and _occupant.get(c, f) == f:
				goals[c] = true
	return goals

# The smallest box holding every fighter's cell (and the one it's leaving, if walking).
func _fighters_box() -> Rect2i:
	var box := Rect2i()
	for f in _fighters:
		for c in ([f.cell, f.from_cell] if f.moving else [f.cell]):
			box = Rect2i(c, Vector2i.ONE) if not box.has_area() else box.expand(c).expand(c + Vector2i.ONE)
	return box

# Half-steps of walking time through a cell: 1 on open ground, more in (slower) forest.
func _half_cost(c: Vector2i) -> int:
	return roundi(1.0 / FOREST_SPEED) if _grid.has_tree(c) else 1

# Quickest 4-directional cell path from from_cell to any goal, from_cell included; empty if
# none. A step costs the time of its two halves (see _step), so forest is avoided when going
# around is quicker. Among equally quick paths, prefers ones that keep going in `heading`
# (fewer turns). Only cells inside bounds are searched, unless it's empty. Dijkstra with a
# bucket queue, as costs are small whole numbers.
func _route(from_cell: Vector2i, goals: Dictionary, blocked: Dictionary, heading: Vector2i, bounds: Rect2i) -> Array[Vector2i]:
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
				if bounds.has_area() and not bounds.has_point(m):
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
# An attack cycle ended: the blow lands (see _strike). A dying unit dies after its last one.
func _on_cycle_finished(f: Fighter) -> void:
	if f.unit.release_frame < 0:  # else it shot on its release frame (_on_released)
		_strike(f)
	if f.dying_left >= 0.0 and f.unit.alive:
		_kill(f)
	elif f.unit.alive and f.unit.anim == Unit.Anim.ATTACK \
			and (f.target == null or not f.target.unit.alive or not _in_range(f, f.target)):
		# The grace covers one swing only: with the target out of range, chase or retarget.
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)

# A ranged unit's attack reached its release frame: the shot leaves (see _strike). A dying
# unit dies once it's away.
func _on_released(f: Fighter) -> void:
	_strike(f)
	if f.dying_left >= 0.0 and f.unit.alive:
		_kill(f)

func _strike(f: Fighter) -> void:
	if _done or not f.unit.alive or f.moving or f.unit.anim != Unit.Anim.ATTACK:
		return
	var t := f.target
	if t == null or not t.unit.alive or not _in_range(f, t, SWING_GRACE):
		return
	if f.unit.spotter > 0.0:  # Spotters only mark (see _update_marks)
		return
	# A Charge: the first strike after walking CHARGE_CELLS cells (see Unit.charge).
	var charged := f.unit.charge > 0 and f.walked >= CHARGE_CELLS
	f.walked = 0
	if charged:
		charges += 1
	if f.unit.projectile_tex == null:
		_hit(f, f.cell, t, charged)
		return
	if f.unit.piercing:
		_shoot_piercing(f, t)
		return
	# Ranged: the damage lands with the projectile (if the target is still alive by then),
	# from the height the shooter fired from.
	var from_cell := f.cell
	var p: Projectile = Projectile.create(f.unit.projectile_tex, f.unit.body_center(), t.unit.body_center)
	p.landed.connect(func():
		if not _done and t.unit.alive:
			_hit(f, from_cell, t))
	p.sim_clock = true
	_projectiles.append(p)
	_grid.add_effect(p)

# f shoots a piercing projectile at t: it flies straight (no arc, not following t) on past it
# to the end of f's range (range + half a cell, along the aim, measured like _reach_dist),
# hitting each opponent it passes within PIERCE_RADIUS once. The aim is set at launch, so a
# target stepping aside is missed. The damage is from the height f fired from.
func _shoot_piercing(f: Fighter, t: Fighter) -> void:
	var attacker := f.unit
	var from_cell := f.cell
	var from := attacker.body_center()
	var dir := (t.unit.body_center() - from).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2(_dir_vec(attacker.dir))
	var reach := (attacker.combat_range() + 0.5) * BattleGrid.CELL_SIZE / maxf(absf(dir.x), absf(dir.y))
	var p := Projectile.create_straight(attacker.projectile_tex, from, from + dir * reach, PIERCE_SPEED)
	var foes_enemy := not f.enemy
	var struck := {}  # Fighter -> true: already hit by this shot
	p.moved.connect(func(a: Vector2, b: Vector2):
		if _done:
			return
		for o in _fighters.duplicate():
			if o.enemy != foes_enemy or struck.has(o) or not o.unit.alive or o.dying_left >= 0.0:
				continue
			var c: Vector2 = o.unit.body_center()
			if Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) <= PIERCE_RADIUS:
				struck[o] = true
				_hit(f, from_cell, o))
	p.sim_clock = true
	_projectiles.append(p)
	_grid.add_effect(p)

# Deals af's damage to t from battle cell from_cell (where it struck or fired from): its atk
# against t (see Unit.atk_against), its fleeingAtkBonus if t is fleeing (or routed), its
# forestAtkBonus if from_cell is forest, its charge if charged, its openingAtk early on and its
# loneAtkBonus with no ally next to it; less t's defense in combat (unless it ignoresDef; at
# least 1), more from higher ground, less if t is in forest, more if t is marked (Spotters).
# Then the hit's effects: stagger, and routing t (Charge, Din, isolated).
func _hit(af: Fighter, from_cell: Vector2i, t: Fighter, charged := false) -> void:
	var attacker := af.unit
	var atk := attacker.atk_against(t.unit) + (attacker.fleeing_atk_bonus if t.fleeing else 0)
	if _grid.has_tree(from_cell):
		atk += attacker.forest_atk_bonus
	if charged:
		atk += attacker.charge
	if _time < OPENING_T:
		atk += attacker.opening_atk_bonus
	if attacker.lone_atk_bonus != 0 and not _has_ally_within(af, af.cell, 1):
		atk += attacker.lone_atk_bonus
	var base := float(maxi(1, atk - (0 if attacker.ignores_def else maxi(0, t.unit.combat_def() - attacker.def_pierce))))
	var total := base
	if _grid.elevation_at(from_cell) > _grid.elevation_at(t.cell):
		total *= HIGH_GROUND_BONUS
	if _grid.has_tree(t.cell):
		total *= FOREST_DAMAGE
	total *= _mark_mult(t, af.enemy)
	_deal(t, total, total - base, attacker.health_color())
	if not t.unit.alive or t.dying_left >= 0.0:
		if charged and attacker.charge_kill_rout > 0:  # Lancers: the target's neighbors break
			for o in _fighters.duplicate():
				if o.enemy == t.enemy and o != t and _reach_dist(o.cell, t.cell) <= attacker.charge_kill_rout:
					_rout(o)
		return
	if attacker.stagger > 0.0 and t.stagger_cd <= 0.0:
		t.stagger_left = attacker.stagger
		t.stagger_cd = attacker.stagger + STAGGER_IMMUNE_T
		if t.unit.anim == Unit.Anim.ATTACK and not t.moving:
			t.unit.play(Unit.Anim.IDLE, t.unit.dir)  # its swing is lost
	var frac := t.unit.hp / maxf(1.0, t.unit.max_hp)
	if (charged and attacker.charge_rout and frac < CHARGE_ROUT_BELOW) \
			or (attacker.rout_below > 0.0 and frac < attacker.rout_below) \
			or (attacker.rout_isolated > 0 and not _has_ally_within(t, t.cell, attacker.rout_isolated)):
		_rout(t)

# Takes total damage off t: flash, floating number (the terrain's part as bonus, in color), and
# its death (after its last strike if it's mid-swing, see LAST_STRIKE_T).
func _deal(t: Fighter, total: float, bonus: float, color: Color) -> void:
	t.unit.hp -= total
	t.unit.flash()
	_grid.add_effect(DamageText.create(t.unit.damage_text_pos(), total, bonus, color))
	if t.unit.hp <= 0 and t.dying_left < 0.0:
		if _swing_lands_within(t, LAST_STRIKE_T):
			# Its last strike lands first (at the end of this cycle, see _on_cycle_finished);
			# the margin keeps the fallback from beating the animation's frame.
			t.dying_left = t.unit.strike_time_left() + END_DELAY
		else:
			_kill(t)

# Whether a living ally of f (its side, not f) stands within n cells of cell c.
func _has_ally_within(f: Fighter, c: Vector2i, n: int) -> bool:
	for o in _fighters:
		if o != f and o.enemy == f.enemy and o.dying_left < 0.0 and _reach_dist(o.cell, c) <= n:
			return true
	return false

# Damage multiplier on t for hits from side enemy: 1 plus the mark of the strongest Spotter of
# that side marking it (see _update_marks).
func _mark_mult(t: Fighter, enemy: bool) -> float:
	var mark := 0.0
	for o in _fighters:
		if o.enemy == enemy and o.unit.spotter > 0.0 and o.target == t and _in_range(o, t):
			mark = maxf(mark, o.unit.spotter)
	return 1.0 + mark

# Marks (Unit.marked, drawn over them) the units a Spotter targets within its range.
func _update_marks() -> void:
	var marked := {}
	for o in _fighters:
		if o.unit.spotter > 0.0 and o.target != null and o.target.unit.alive and _in_range(o, o.target):
			marked[o.target] = true
	for o in _fighters:
		o.unit.marked = marked.has(o)

# Routs t (see the top): it flees for the field's edge, counting as fleeing. A routed enemy
# drops what it carries (given back), can't loot, and pays the rout reward (Trophy Halls) and
# what killing a fleeing enemy pays (Bounty Posts, ...: not again if it's killed). A routed
# player unit leaves the battle if it gets away (it's back with the army after).
func _rout(t: Fighter) -> void:
	if t.routed or not t.unit.alive or t.dying_left >= 0.0 or _done:
		return
	t.routed = true
	t.unit.routed = true
	t.fleeing = true
	t.has_looted = true
	t.target = null
	t.stagger_left = 0.0
	if not t.enemy:
		routed_players += 1
		return
	routs += 1
	if not t.unit.loot.is_empty():
		var amounts := t.unit.loot
		t.unit.loot = {}
		_add_amounts(returned_total, amounts)
		_stock_cache = {}
		loot_returned.emit(t.unit, amounts)
	# Routing pays what a fleeing enemy's kill would (Bounty Posts, ...) right away, once.
	var reward := GameState.rout_reward()
	_add_amounts(reward, GameState.fleeing_kill_reward())
	if not reward.is_empty():
		_add_amounts(bounty_total, reward)
		_stock_cache = {}
		bounty_paid.emit(t.unit, reward)

# Horn Blowers: each one's horn sounds every interval, routing the opponents within its radius
# below its hp share.
func _sound_horns(delta: float) -> void:
	for f in _fighters.duplicate():
		if f.unit.horn.is_empty() or f.dying_left >= 0.0:
			continue
		f.horn_left -= delta
		if f.horn_left > 0.0:
			continue
		f.horn_left = float(f.unit.horn.get("interval", 5.0))
		var r := int(f.unit.horn.get("radius", 0))
		var below := float(f.unit.horn.get("below", 0.0))
		for o in _fighters.duplicate():
			if o.enemy != f.enemy and _reach_dist(f.cell, o.cell) <= r and o.unit.hp / maxf(1.0, o.unit.max_hp) < below:
				_rout(o)

# Bastion Towers: each shoots the nearest enemy within its range (of any of its cells) every
# interval; the damage lands with the shot.
func _fire_towers(delta: float) -> void:
	for tw: Dictionary in _towers:
		tw["left"] = float(tw["left"]) - delta
		if float(tw["left"]) > 0.0:
			continue
		var rect: Rect2i = tw["rect"]
		var best: Fighter = null
		var best_d := 0
		for o in _fighters:
			if not o.enemy or o.dying_left >= 0.0:
				continue
			var dx := maxi(0, maxi(rect.position.x - o.cell.x, o.cell.x - (rect.end.x - 1)))
			var dy := maxi(0, maxi(rect.position.y - o.cell.y, o.cell.y - (rect.end.y - 1)))
			var d := maxi(dx, dy)
			if d <= int(tw["range"]) and (best == null or d < best_d):
				best = o
				best_d = d
		if best == null:
			tw["left"] = TOWER_RETRY
			continue
		tw["left"] = float(tw["interval"])
		var t := best
		var damage := float(tw["damage"])
		var p: Projectile = Projectile.create(TOWER_SHOT, tw["from"], t.unit.body_center)
		p.landed.connect(func():
			if not _done and t.unit.alive and t.dying_left < 0.0:
				_deal(t, damage, 0.0, Unit.HEALTH_BAR_PLAYER))
		p.sim_clock = true
		_projectiles.append(p)
		_grid.add_effect(p)

# Whether f is mid-swing at a target in range, its blow landing within t seconds.
func _swing_lands_within(f: Fighter, t: float) -> bool:
	return _swing_reaches(f) and f.unit.strike_time_left() <= t

func _kill(f: Fighter) -> void:
	f.unit.alive = false
	f.unit.sim_clock = false  # the death animation is just for show
	f.unit.play(Unit.Anim.DEATH, f.unit.dir)
	_fighters.erase(f)
	_occupant.erase(f.cell)
	if not f.unit.loot.is_empty():
		var amounts := f.unit.loot
		f.unit.loot = {}
		_add_amounts(returned_total, amounts)
		_stock_cache = {}
		loot_returned.emit(f.unit, amounts)
	if f.enemy:
		var reward := GameState.kill_reward()
		if f.fleeing and not f.routed:  # a routed one's was paid as it was routed
			_add_amounts(reward, GameState.fleeing_kill_reward())
		if f.routed:
			_add_amounts(reward, GameState.routed_kill_reward())
		if not reward.is_empty():
			_add_amounts(bounty_total, reward)
			_stock_cache = {}
			bounty_paid.emit(f.unit, reward)
	_check_end()

func _check_end() -> void:
	var players := survivors(false).size()
	var foes := survivors(true).size()
	if _done or (players > 0 and foes > 0):
		return
	# Wait for any last strike still to land: it may take the other side's last unit too (each
	# dying unit checks again when it dies).
	if _fighters.any(func(f: Fighter) -> bool: return f.dying_left >= 0.0):
		return
	if players == 0 and foes > 0:
		# The player's army is gone: the enemies plunder before the battle ends (_tick ends it).
		if not _plunder:
			_plunder = true
			for f in _fighters:
				f.fleeing = f.routed or (f.fleeing and not f.unit.loot.is_empty())  # idle ones go looting instead
				f.target = null
		return
	_finish()

# Ends the battle: everyone left stops, and after END_DELAY it reports the result.
func _finish() -> void:
	if _done:
		return
	var players := survivors(false).size()
	var foes := survivors(true).size()
	_done = true
	for f in _fighters:
		f.unit.play(Unit.Anim.IDLE, f.unit.dir)
	await get_tree().create_timer(END_DELAY).timeout
	finished.emit(foes == 0 and players > 0, players, foes)  # none left on either side: a draw
