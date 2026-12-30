extends Node

var should_load_save := false
var saved_scene := "shop"  # "shop", "town" or "battlefield"; set by load_game()
var input_blocked := false  # true while a menu/settings overlay is open
# Battle playback speed (Menu > Settings > Graphics): how fast combat plays. Doesn't change
# its outcome (see Battle.TICK). Not saved.
const BATTLE_SPEEDS: Array[float] = [0.5, 1.0, 2.0, 4.0]
var battle_speed := 1.0

# In-memory state passed between scenes (not saved to disk automatically)
var hand_cards: Array[String] = []
# Gold and science a new game starts with (see MainMenu).
# const STARTING_GOLD := 8000
# const STARTING_SCIENCE := 10000
const STARTING_GOLD := 10
const STARTING_SCIENCE := 10

var gold := STARTING_GOLD
var science := STARTING_SCIENCE
# HP a new game starts with (see MainMenu). Losing a combat costs one per enemy left standing,
# at most MAX_HP_LOSS (see hp_loss).
const STARTING_HP := 21
const MAX_HP_LOSS := 7
var hp := STARTING_HP
# Launch progress: buildings' "launchProgress" (Launch Sites) add to it after each combat;
# reaching LAUNCH_GOAL wins the game (see Battlefield).
const LAUNCH_GOAL := 21
var launch_progress := 0
# Whether the run ended by launching (for the game over screen); set when it ends.
var run_won := false
# Tallies for the game over screen, counted as each combat's summary is closed.
const NEW_RUN_STATS := {"wins": 0, "losses": 0, "draws": 0, "enemies_defeated": 0}
var run_stats: Dictionary = NEW_RUN_STATS.duplicate()
# The openings a new game picks one of (see MainMenu), in the order they're offered: its name,
# a line on the plan it sets up, the card ids its hand starts with, the techs it starts with
# researched, and resources added to STARTING_RESOURCES.
const START_PACKAGES: Dictionary = {
	"hunters": {
		"name": "Hunters",
		"plan": "Bowmen massed behind a Clubman",
		"hand": ["bowman", "bowman", "clubman", "farm"],
		"techs": ["archery"],
		"resources": {"food": 2},
	},
	"herders": {
		"name": "Herders",
		"plan": "Chariots that run down looters",
		"hand": ["chariot", "pasture", "farm"],
		"techs": ["herding"],
		"resources": {"horse": 1},
	},
	"builders": {
		"name": "Builders",
		"plan": "A strong economy from the start",
		"hand": ["farm", "copper_mine", "lumber_camp", "worker", "clubman"],
		"techs": ["bronze_working"],
		"resources": {"lumber": 2},
	},
}
# Current turn; advances when a turn ends (after combat, or in town on the turns between).
var turn := 1
var techs_researched: Array[String] = []
# The shop's refresh state, saved so reloading mid-shop doesn't reset it: the next paid
# refresh's cost (0 = the shop's starting cost) and free refreshes left (-1 = this turn's full count).
var shop_refresh_cost := 0
var shop_free_refreshes := -1
# The run's random seed, drawn when a new game starts: rolls made with roll_rng (the shop's)
# come out the same however the game is saved and reloaded.
var run_seed := 0
# The resources stockpiled (resource -> amount, every one of RESOURCES): each turn's yields add
# to them after combat (add_turn_resources), and placing a building, worker or unit spends its
# "resourceCost" (see spend_resources). Enemies loot from them.
var resources := {}
# The shop's rolls so far this turn: 0 for the turn's first offer, +1 per refresh (see roll_rng).
var shop_roll := 0
# Placed town tiles: [{"x": int, "y": int, "card_id": String, "workers": int}], workers being
# how many worker cards are placed in the building (see CardData.worker_slots).
var tiles: Array = []
# Units placed on the battlefield: [{"x": int, "y": int, "card_id": String}]
var battle_units: Array = []
# Enemy units on the battlefield, same shape; spawned on entering, cleared on returning to the shop.
var battle_enemies: Array = []
# Town terrain height per cell, row-major (index y * cols + x); generated once per game,
# empty means not generated yet.
var town_elevation: Array[int] = []
# Town tree and water cells: [{"x": int, "y": int}]; generated with the elevation.
var town_trees: Array = []
var town_water: Array = []
# Lumber a forest gives when chopped down (Chop in the cell panel), at once.
const CHOP_LUMBER := 3
# Offers: when the stockpile holds the "threshold" of a resource in OFFERS (checked as a turn
# starts in town, and when chopping adds Lumber), OFFER_SIZE random cards of its card "types"
# (and, for units, of its "unit_types" if given) are offered, under its "kind". Food (any unit
# or a Worker) and Lumber (a building) for every town; each archetype's own resource for its
# own units: Horses (Pastures) for cavalry, Copper (Copper Mines) for melee. Taking one spends
# the threshold; skipping keeps it, and that resource isn't offered again until the next turn.
const OFFER_SIZE := 3
const OFFERS: Dictionary = {
	"food":   {"kind": "Unit or worker", "types": ["Unit", "Worker"], "threshold": 10},
	"lumber": {"kind": "Building", "types": ["Building"], "threshold": 10},
	"horse":  {"kind": "Cavalry unit", "types": ["Unit"], "unit_types": ["cavalry"], "threshold": 5},
	"copper": {"kind": "Melee unit", "types": ["Unit"], "unit_types": ["melee"], "threshold": 5},
}
var offers_taken := 0      # seeds each offer's draw, so a reload shows the same cards
var offer_skipped := {}    # resource -> the turn its offer was skipped
# The town map's view (Grid.get_view) when leaving for the battlefield, which starts from it
# before moving to the enemies; empty otherwise. Not saved.
var town_view: Dictionary = {}
# Explored grid cells: [{"x": int, "y": int}]; empty means a fresh map (center revealed).
var explored: Array = []
const SAVE_PATH := "user://save.json"
# Where the run is saved: SAVE_PATH, unless redirected (the autoplay test keeps its own).
var save_path := SAVE_PATH

# Resources produced by buildings and spent placing cards, in gold row order.
const RESOURCES: Array[String] = ["food", "lumber", "horse", "copper", "iron", "coal", "steel", "oil"]
# The stockpile a new run starts with: enough to field the starting hand's units.
const STARTING_RESOURCES := {"food": 4, "lumber": 2}

# Gold and science gained every turn before any buildings, added at the end of each combat phase.
# Base gold grows by BASE_GOLD_GROWTH each turn after the first.
const BASE_GOLD_YIELD := 4
const BASE_GOLD_GROWTH := 1
const BASE_SCIENCE_YIELD := 3
# The per-turn currencies, and the key card data uses for their yields.
const CURRENCY_KEYS: Dictionary[String, String] = {"gold": "coin", "science": "science"}

func base_yield(currency: String) -> int:
	if currency == "gold":
		return BASE_GOLD_YIELD + BASE_GOLD_GROWTH * (turn - 1)
	return BASE_SCIENCE_YIELD

# Gold or science gained per turn: the base yield plus buildings' yields.
func turn_yield(currency: String) -> int:
	var amount := base_yield(currency)
	for row: Dictionary in resource_breakdown(currency)["yield"]:
		amount += row["amount"]
	return amount

# Free shop refreshes per turn: the "freeRefreshes" of every building in town (e.g. Temples).
func free_refreshes() -> int:
	return building_bonus("freeRefreshes")

# Sum of a numeric card field over every building in town.
func building_bonus(field: String) -> int:
	var total := 0
	var all := CardData.get_all()
	for t in tiles:
		total += int(all.get(t["card_id"], {}).get(field, 0))
	return total

# Stats the town's buildings add to units of card_id's types (both sides', see CardData.unit_types): the summed
# "unitBonus" {"types", "atk", "def", "perWorker": {stat: n more per worker in it}} of every
# building targeting it, as {"atk", "def"}. With holding, those of the bonuses only units
# holding position get ("holding": true, e.g. the Drill Yard's), else the rest.
func unit_bonus(card_id: String, holding := false) -> Dictionary:
	var bonus := {"atk": 0, "def": 0}
	for src: Array in unit_bonus_sources(card_id, holding):
		for k in bonus:
			bonus[k] += int(src[2][k])
	return bonus

# Where unit_bonus comes from: [building name, count, {"atk", "def"} from them all] per kind of
# building in town giving card_id's type a bonus (holding: as in unit_bonus).
func unit_bonus_sources(card_id: String, holding := false) -> Array:
	var by_kind := {}
	var all := CardData.get_all()
	var types := CardData.unit_types(card_id)
	for t in tiles:
		var ub: Dictionary = all.get(t["card_id"], {}).get("unitBonus", {})
		if not _any_in(types, ub.get("types", [])) or bool(ub.get("holding", false)) != holding:
			continue
		var row: Array = by_kind.get_or_add(t["card_id"], [all[t["card_id"]].get("name", t["card_id"]), 0, {"atk": 0, "def": 0}])
		row[1] += 1
		var per: Dictionary = ub.get("perWorker", {})
		for k in row[2]:
			row[2][k] += int(ub.get(k, 0)) + int(t.get("workers", 0)) * int(per.get(k, 0))
	return by_kind.values()

# Stats the town's buildings give a unit of card_id standing on town cell m: each kind of
# building with a "siteBonus" {"radius", "types"/"cards" it's for (all units without), "atk",
# "def", "range"} within radius of m (diagonals counting as 1), once per kind. {"atk", "def",
# "range", "rows": [building name, "+1 def"] per stat given}.
func site_bonus(card_id: String, m: Vector2i) -> Dictionary:
	var out := {"atk": 0, "def": 0, "range": 0, "rows": []}
	var all := CardData.get_all()
	var types := CardData.unit_types(card_id)
	var counted := {}
	for t in tiles:
		var id: String = t["card_id"]
		var sb: Dictionary = all.get(id, {}).get("siteBonus", {})
		if sb.is_empty() or counted.has(id):
			continue
		var d := Vector2i(t["x"], t["y"]) - m
		if maxi(absi(d.x), absi(d.y)) > int(sb.get("radius", 0)):
			continue
		if (sb.has("types") and not _any_in(types, sb["types"])) or (sb.has("cards") and not sb["cards"].has(card_id)):
			continue
		counted[id] = true
		for stat: String in ["atk", "def", "range"]:
			var n := int(sb.get(stat, 0))
			if n != 0:
				out[stat] += n
				out["rows"].append([all[id].get("name", id), "%+d %s" % [n, stat]])
	return out

# Whether any of items is in pool.
static func _any_in(items: Array, pool: Array) -> bool:
	return items.any(func(x) -> bool: return pool.has(x))

# What the player gets for each fleeing enemy killed: the summed "fleeingKillReward" (resource
# -> amount) of every building in town (Bounty Posts).
func fleeing_kill_reward() -> Dictionary:
	var out := {}
	var all := CardData.get_all()
	for t in tiles:
		var reward: Dictionary = all.get(t["card_id"], {}).get("fleeingKillReward", {})
		for r: String in reward:
			out[r] = int(out.get(r, 0)) + int(reward[r])
	return out

# The 4 cells sharing a side with a town cell: "adjacent" doesn't include diagonals.
const ADJACENT_DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]
# The 8 cells around a town cell, diagonals included: where an "adjacentBonus" reaches.
const NEIGHBOR_DIRS: Array[Vector2i] = [Vector2i(-1, -1), Vector2i.UP, Vector2i(1, -1), Vector2i.LEFT,
	Vector2i.RIGHT, Vector2i(-1, 1), Vector2i.DOWN, Vector2i(1, 1)]

# Kinds of cell a "terrainBonus" or "placement" (card data) can name, with the name a bonus from it shows
# under: "hill" is raised ground, "water" is next to a water cell (see ADJACENT_DIRS), "forest"
# a forest cell.
const TERRAIN_NAMES: Dictionary[String, String] = {"hill": "Hill", "water": "Water", "forest": "Forest"}

var _water_cells := {}  # Vector2i -> true, built from town_water (see _is_water)
var _water_cells_of: Array = []  # the town_water array _water_cells was built from

func _is_water(c: Vector2i) -> bool:
	if not is_same(_water_cells_of, town_water) or _water_cells.size() != town_water.size():
		_water_cells_of = town_water
		_water_cells.clear()
		for w in town_water:
			_water_cells[Vector2i(w["x"], w["y"])] = true
	return _water_cells.has(c)

func _elevation_at(c: Vector2i) -> int:
	var i := c.y * Grid.GRID_COLS + c.x
	if c.x < 0 or c.x >= Grid.GRID_COLS or i < 0 or i >= town_elevation.size():
		return 0
	return town_elevation[i]

# Whether town cell c is the kind of cell a "terrainBonus" key names (see TERRAIN_NAMES).
func cell_is(c: Vector2i, terrain: String) -> bool:
	match terrain:
		"hill":
			return _elevation_at(c) > 0
		"water":
			return ADJACENT_DIRS.any(func(d: Vector2i) -> bool: return _is_water(c + d))
		"forest":
			return town_trees.any(func(t: Dictionary) -> bool: return int(t["x"]) == c.x and int(t["y"]) == c.y)
	return false

# The terrain bonuses card_id gets standing on town cell c: [[name, amount]] (see TERRAIN_NAMES).
func terrain_bonuses(card_id: String, c: Vector2i) -> Array:
	var bonuses := []
	var terrain: Dictionary = CardData.get_all().get(card_id, {}).get("terrainBonus", {})
	for t: String in terrain:
		if cell_is(c, t):
			bonuses.append([TERRAIN_NAMES.get(t, t), int(terrain[t])])
	return bonuses

# Where each building's yield comes from: [{"target", "cell", "card_id", "kind", "amounts"}]
# for the building at target. Kind "own" is its base yield (cell and card_id are its own);
# "workers" the yield of the workers in it, each its yieldPerWorker plus every bonus the
# building gets (card_id is the worker card, "count" how many); "adjacent" a bonus from one of
# the 8 cells around, one per kind (card_id is the bonus building, e.g. a Granary, at cell); "terrain" a bonus from the
# cell it stands on (card_id is the terrain's name, e.g. "Hill"; cell is its own). A bonus
# adds "bonus" to the base yield and to each worker's: its amounts are only its part in the
# base yield (the workers' part counts under "workers"; "worker_amounts" says how much of that
# is this bonus's). Amounts use card data keys (gold is "coin").
func yield_sources() -> Array:
	var all := CardData.get_all()
	var at := {}  # Vector2i -> card_id
	var workers := {}  # Vector2i -> workers in the building
	for t in tiles:
		var tc := Vector2i(t["x"], t["y"])
		at[tc] = t["card_id"]
		workers[tc] = int(t.get("workers", 0))
	var sources := []
	for c: Vector2i in at:
		var data: Dictionary = all.get(at[c], {})
		var base: Dictionary = data.get("yield", {})
		var per: Dictionary = data.get("yieldPerWorker", {})
		var n: int = workers[c] if not per.is_empty() else 0
		if base.is_empty() and per.is_empty():
			continue
		var bonuses := []  # the bonus sources, amounts still to fill in
		var got := {}  # bonus building kinds already counted: the same kind doesn't stack
		for d in NEIGHBOR_DIRS:
			var bonus: Dictionary = all.get(at.get(c + d, ""), {}).get("adjacentBonus", {})
			if bonus.get("targets", []).has(at[c]) and not got.has(at[c + d]):
				got[at[c + d]] = true
				bonuses.append({"target": c, "cell": c + d, "card_id": at[c + d], "kind": "adjacent", "bonus": int(bonus["amount"])})
		for tb: Array in terrain_bonuses(at[c], c):
			bonuses.append({"target": c, "cell": c, "card_id": tb[0], "kind": "terrain", "bonus": int(tb[1])})
		var each := per.duplicate()  # one worker's yield, bonuses included
		for b: Dictionary in bonuses:
			for k: String in per:
				each[k] += b["bonus"]
		if not base.is_empty():
			sources.append({"target": c, "cell": c, "card_id": at[c], "kind": "own", "amounts": base})
		if n > 0:
			sources.append({"target": c, "cell": c, "card_id": CardData.WORKER_ID, "kind": "workers",
				"amounts": _scaled(each, n), "count": n})
		for b: Dictionary in bonuses:
			b["amounts"] = _on_each(base, b["bonus"])
			b["worker_amounts"] = _on_each(per, n * b["bonus"]) if n > 0 else {}
			sources.append(b)
	return sources

# Each amount in amounts times n.
static func _scaled(amounts: Dictionary, n: int) -> Dictionary:
	var out := {}
	for k: String in amounts:
		out[k] = int(amounts[k]) * n
	return out

# amount on each key of keys.
static func _on_each(keys: Dictionary, amount: int) -> Dictionary:
	var out := {}
	for k: String in keys:
		out[k] = amount
	return out

# The yield bonuses a building would get on town cell c, from the cell itself (terrain) and the
# buildings around it: {"totals": {card_id: bonus} for each building with a yield that gets
# one there, "sources": names of what gives them (e.g. "Hill", "Granary")}.
func cell_bonuses(c: Vector2i) -> Dictionary:
	var all := CardData.get_all()
	var at := {}
	for t in tiles:
		at[Vector2i(t["x"], t["y"])] = t["card_id"]
	var totals := {}
	var sources := {}
	for id: String in CardData.BUILDINGS:
		if CardData.BUILDINGS[id].get("yield", {}).is_empty():
			continue
		for tb: Array in terrain_bonuses(id, c):
			totals[id] = totals.get(id, 0) + tb[1]
			sources[tb[0]] = true
		var got := {}  # bonus building kinds already counted: the same kind doesn't stack
		for d in NEIGHBOR_DIRS:
			var src: String = at.get(c + d, "")
			var bonus: Dictionary = all.get(src, {}).get("adjacentBonus", {})
			if bonus.get("targets", []).has(id) and not got.has(src):
				got[src] = true
				totals[id] = totals.get(id, 0) + int(bonus["amount"])
				sources[all[src].get("name", src)] = true
	return {"totals": totals, "sources": sources.keys()}

# Every yield in town by card data key (resources, "coin", "science"), bonuses included.
func all_yields() -> Dictionary:
	var total := {}
	for src: Dictionary in yield_sources():
		for k: String in src["amounts"]:
			total[k] = total.get(k, 0) + int(src["amounts"][k])
	return total

# How placing building card_id at cell would change all_yields(): its own yield with the bonuses
# it gets there (terrain and neighbors), plus the bonuses it gives its neighbors. Only nonzero changes, by card data key.
func yield_delta(card_id: String, cell: Vector2i) -> Dictionary:
	var before := all_yields()
	tiles.append({"x": cell.x, "y": cell.y, "card_id": card_id})
	var after := all_yields()
	tiles.pop_back()
	var delta := {}
	for k: String in after:
		var d: int = after[k] - before.get(k, 0)
		if d != 0:
			delta[k] = d
	return delta

# The building at cell's part in the town's yields, by card data key: "own" (its base yield),
# "workers" (its workers' yield, bonuses included), "received" (the bonuses to its base yield),
# "bonuses" ({source name: amounts} for each neighbor or terrain giving one, on the base yield),
# "given" (bonuses it gives its neighbors, on their base and workers' yield alike),
# "per_worker" (what one more worker would add: its yieldPerWorker with the bonuses; empty if it
# takes no workers) and "per_worker_bonuses" ({source name: bonus} in that).
func building_yields(cell: Vector2i) -> Dictionary:
	var all := CardData.get_all()
	var per: Dictionary = all.get(building_at(cell), {}).get("yieldPerWorker", {})
	var info := {"own": {}, "workers": {}, "received": {}, "bonuses": {}, "given": {},
		"per_worker": per.duplicate(), "per_worker_bonuses": {}}
	for src: Dictionary in yield_sources():
		var parts: Array = []
		var amounts: Dictionary = src["amounts"]
		if src["target"] == cell:
			if src["kind"] == "own":
				parts = [info["own"]]
			elif src["kind"] == "workers":
				parts = [info["workers"]]
			else:
				var source_name: String = all.get(src["card_id"], {}).get("name", src["card_id"])
				if not per.is_empty():
					for k: String in per:
						info["per_worker"][k] += src["bonus"]
					info["per_worker_bonuses"][source_name] = info["per_worker_bonuses"].get(source_name, 0) + src["bonus"]
				if not amounts.is_empty():
					if not info["bonuses"].has(source_name):
						info["bonuses"][source_name] = {}
					parts = [info["received"], info["bonuses"][source_name]]
		elif src["cell"] == cell and src["kind"] == "adjacent":
			parts = [info["given"]]
			amounts = amounts.duplicate()
			for k: String in src["worker_amounts"]:
				amounts[k] = amounts.get(k, 0) + int(src["worker_amounts"][k])
		for part: Dictionary in parts:
			for k: String in amounts:
				part[k] = part.get(k, 0) + int(amounts[k])
	return info

# The building card id on town cell c, or "" for none.
func building_at(c: Vector2i) -> String:
	for t in tiles:
		if t["x"] == c.x and t["y"] == c.y:
			return t["card_id"]
	return ""

# Workers placed in the building on town cell c (0 for none, or no building).
func workers_at(c: Vector2i) -> int:
	for t in tiles:
		if t["x"] == c.x and t["y"] == c.y:
			return int(t.get("workers", 0))
	return 0

# fn's result with the workers in town changed by `changes` ({cell: +n or -n}) for its call.
func _with_workers(changes: Dictionary, fn: Callable) -> Variant:
	var saved := tiles
	tiles = tiles.duplicate(true)
	for t in tiles:
		var c := Vector2i(t["x"], t["y"])
		if changes.has(c):
			t["workers"] = int(t.get("workers", 0)) + int(changes[c])
	var result = fn.call()
	tiles = saved
	return result

# The resource cost of changing the workers in town by `changes` ({cell: +n or -n}): each
# worker added costs the worker card's "resourceCost", each taken out refunds it (a worker moved
# between buildings costs nothing). Negative amounts are refunds.
func workers_cost(changes: Dictionary) -> Dictionary:
	var net := 0
	for c: Vector2i in changes:
		net += int(changes[c])
	var out := {}
	var each := cost_of(CardData.WORKER_ID)
	for r: String in each:
		out[r] = int(each[r]) * net
	return out

# Resources the stockpile can't cover for changing the workers by `changes` (see workers_cost);
# empty if the change can be made.
func workers_lacking(changes: Dictionary) -> Array[String]:
	return lacking(workers_cost(changes))

# How changing the workers in town by `changes` ({cell: +n or -n}) would change all_yields().
# Only nonzero changes, by card data key.
func workers_yield_delta(changes: Dictionary) -> Dictionary:
	var before := all_yields()
	var after: Dictionary = _with_workers(changes, all_yields)
	var delta := {}
	for k: String in after:
		var d: int = after[k] - before.get(k, 0)
		if d != 0:
			delta[k] = d
	for k: String in before:
		if not after.has(k):
			delta[k] = -int(before[k])
	return delta

# Per-resource sum of the yields of all buildings in town, bonuses included.
func total_yield() -> Dictionary:
	var total := _zero_resources()
	for src: Dictionary in yield_sources():
		_add_resources(total, src["amounts"], 1)
	return total

# The resources stockpiled, every one of RESOURCES (0 for none).
func available_resources() -> Dictionary:
	var out := _zero_resources()
	for r: String in resources:
		if out.has(r):
			out[r] = int(resources[r])
	return out

# The resources placing card_id costs (its "resourceCost"; empty for none).
func cost_of(card_id: String) -> Dictionary:
	return CardData.get_all().get(card_id, {}).get("resourceCost", {})

# Resources the stockpile can't cover for placing card_id; empty if it can be placed.
func lacking_resources(card_id: String) -> Array[String]:
	return lacking(cost_of(card_id))

# Resources in cost (resource -> amount) the stockpile has less of.
func lacking(cost: Dictionary) -> Array[String]:
	var have := available_resources()
	var lacking: Array[String] = []
	for r: String in cost:
		if int(cost[r]) > 0 and int(have.get(r, 0)) < int(cost[r]):
			lacking.append(r)
	return lacking

# Takes cost (resource -> amount; negative amounts give back, as a refund) off the stockpile,
# none below 0.
func spend_resources(cost: Dictionary) -> void:
	var have := available_resources()
	for r: String in cost:
		if have.has(r):
			have[r] = maxi(0, int(have[r]) - int(cost[r]))
	resources = have

# Gives back what placing card_id cost (it went back to the hand).
func refund_resources(card_id: String) -> void:
	var cost := cost_of(card_id)
	var back := {}
	for r: String in cost:
		back[r] = -int(cost[r])
	spend_resources(back)

# Adds this turn's yield of every resource (total_yield) to the stockpile; returns what it added
# (resource -> amount, nonzero only).
func add_turn_resources() -> Dictionary:
	var added := {}
	var yields := total_yield()
	var have := available_resources()
	for r: String in yields:
		if int(yields[r]) != 0:
			added[r] = int(yields[r])
			have[r] = maxi(0, int(have[r]) + int(yields[r]))
	resources = have
	return added

# Where resource r (or currency "gold"/"science") comes from: {"yield": rows}, each row
# {"card_id", "count", "amount"} for one card type, largest amount first: buildings in town,
# with workers' yields credited to the worker card (count: how many workers), adjacency bonuses
# to the bonus building (count: how many give one) and terrain bonuses to the terrain, e.g.
# "Hill" (count: how many buildings get one).
func resource_breakdown(r: String) -> Dictionary:
	r = CURRENCY_KEYS.get(r, r)  # gold yields are "coin" in card data
	var yields := {}  # card_id -> row
	for src: Dictionary in yield_sources():
		_tally(yields, src["card_id"], int(src["amounts"].get(r, 0)), src["cell"], src.get("count", 1))
	for row: Dictionary in yields.values():
		var count := 0
		for n: int in row["cells"].values():
			count += n
		row["count"] = count
		row.erase("cells")
	return {"yield": _sorted_rows(yields)}

# Adds amount to card_id's row, noting the cell it came from and how many of the card are
# there (rows count those over distinct cells: a building giving several bonuses counts once).
static func _tally(rows: Dictionary, card_id: String, amount: int, cell: Vector2i, n := 1) -> void:
	if amount == 0:
		return
	if not rows.has(card_id):
		rows[card_id] = {"card_id": card_id, "cells": {}, "amount": 0}
	rows[card_id]["cells"][cell] = n
	rows[card_id]["amount"] += amount

static func _sorted_rows(rows: Dictionary) -> Array:
	var list := rows.values()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["amount"] > b["amount"])
	return list

static func _zero_resources() -> Dictionary:
	var d := {}
	for r in RESOURCES:
		d[r] = 0
	return d

# Adds factor * amounts into into (factor -1 subtracts), for the tracked RESOURCES only.
static func _add_resources(into: Dictionary, amounts: Dictionary, factor: int) -> void:
	for r: String in amounts:
		if into.has(r):
			into[r] += factor * int(amounts[r])

const ENEMIES := preload("res://enemies.gd")

# Combat comes every COMBAT_INTERVAL turns, on the turns it divides (3, 6, 9, ...); on the turns
# between, the town's Done ends the turn without one and the next turn starts in town (see
# Town._end_turn_without_combat): the shop opens only after a battle.
const COMBAT_INTERVAL := 3

func is_combat_turn(t := -1) -> bool:
	return (turn if t < 0 else t) % COMBAT_INTERVAL == 0

# The turn of the next combat: this one, if it's a combat turn.
func next_combat_turn() -> int:
	return turn + (COMBAT_INTERVAL - turn % COMBAT_INTERVAL) % COMBAT_INTERVAL

# Turns until the next combat: 0 on a combat turn.
func turns_until_combat() -> int:
	return next_combat_turn() - turn

# The enemies of the next battle, unit id -> count: the ones already placed on the
# battlefield (battle_enemies), else the ones it will spawn, drawn as the battlefield draws
# them (same seeded rolls, see Battlefield), so the two always match.
func incoming_enemies() -> Dictionary:
	var counts := {}
	if not battle_enemies.is_empty():
		for u: Dictionary in battle_enemies:
			counts[u["card_id"]] = int(counts.get(u["card_id"], 0)) + 1
		return counts
	var t := next_combat_turn()
	return ENEMIES.get_enemies(t, roll_rng(["enemies", t]))

# A fresh seed for run_seed: positive and below 2^31, so it survives JSON (stored as a double).
static func new_run_seed() -> int:
	return 1 + randi() % 0x7ffffffe

# A random number generator for one roll, seeded from run_seed and keys (e.g. ["shop", turn,
# roll]): the same keys always give the same results within a run.
func roll_rng(keys: Array) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed] + keys)
	return rng

# p_hp, p_launch: the HP and launch progress to save, or -1 for the current ones; p_resources:
# the stockpile to save, or empty for the current one.
func save_game(p_cards: Array, p_hand_cards: Array[String], p_gold: int, p_science: int = 0, p_scene: String = "shop", p_hp := -1, p_launch := -1, p_resources := {}) -> void:
	var data := {
		"resources":        resources if p_resources.is_empty() else p_resources,
		"hp":               hp if p_hp < 0 else p_hp,
		"run_stats":        run_stats,
		"launch_progress":  launch_progress if p_launch < 0 else p_launch,
		"offers_taken":     offers_taken,
		"offer_skipped":    offer_skipped,
		"gold":             p_gold,
		"science":          p_science,
		"hand_cards":       p_hand_cards,
		"techs_researched": techs_researched,
		"cards":            [],
		"card_counts":      [],  # per shop card: how many are left in its stack
		"scene":            p_scene,
		"tiles":            tiles,
		"explored":         explored,
		"town_elevation":   town_elevation,
		"town_trees":       town_trees,
		"town_water":       town_water,
		"battle_units":     battle_units,
		"battle_enemies":   battle_enemies,
		"turn":             turn,
		"refresh_cost":     shop_refresh_cost,
		"free_refreshes":   shop_free_refreshes,
		"run_seed":         run_seed,
		"shop_roll":        shop_roll,
	}
	for card in p_cards:
		data["cards"].append(card.card_id)  # just the id: the shop lays its cards out by index
		data["card_counts"].append(card.stack_count)
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))

func load_game() -> Dictionary:
	if not FileAccess.file_exists(save_path):
		return {}
	var file := FileAccess.open(save_path, FileAccess.READ)
	var json := JSON.new()
	json.parse(file.get_as_text())
	var raw = json.get_data()
	var card_ids: Array[String] = []
	for c in raw.get("cards", []):
		# Older saves stored {"x", "y", "card_id"} per card; only the id is used.
		card_ids.append(str(c.get("card_id", "")) if c is Dictionary else str(c))
	tiles = []
	for t in raw.get("tiles", []):
		tiles.append({"x": int(t["x"]), "y": int(t["y"]), "card_id": str(t["card_id"]),
				"workers": int(t.get("workers", 0))})
	turn = int(raw.get("turn", 1))
	hp = int(raw.get("hp", STARTING_HP))
	launch_progress = int(raw.get("launch_progress", 0))
	offers_taken = int(raw.get("offers_taken", 0))
	offer_skipped = {}
	var skipped: Dictionary = raw.get("offer_skipped", {})
	for r: String in skipped:
		offer_skipped[r] = int(skipped[r])
	run_stats = NEW_RUN_STATS.duplicate()
	var saved_stats: Dictionary = raw.get("run_stats", {})
	for k: String in run_stats:
		run_stats[k] = int(saved_stats.get(k, 0))
	battle_enemies = []
	for u in raw.get("battle_enemies", []):
		battle_enemies.append({"x": int(u["x"]), "y": int(u["y"]), "card_id": str(u["card_id"])})
	battle_units = []
	for u in raw.get("battle_units", []):
		battle_units.append({"x": int(u["x"]), "y": int(u["y"]), "card_id": str(u["card_id"]),
				"hold": float(u.get("hold", 0.0))})
	explored = []
	for e in raw.get("explored", []):
		explored.append({"x": int(e["x"]), "y": int(e["y"])})
	town_elevation.clear()
	for e in raw.get("town_elevation", []):
		town_elevation.append(int(e))
	town_trees = []
	for t in raw.get("town_trees", []):
		town_trees.append({"x": int(t["x"]), "y": int(t["y"])})
	town_water = []
	for w in raw.get("town_water", []):
		town_water.append({"x": int(w["x"]), "y": int(w["y"])})
	saved_scene = raw.get("scene", "shop")
	shop_refresh_cost = int(raw.get("refresh_cost", 0))
	shop_free_refreshes = int(raw.get("free_refreshes", -1))
	resources = _zero_resources()
	var saved_resources: Dictionary = raw.get("resources", {})
	for r: String in saved_resources:
		if resources.has(r):
			resources[r] = int(saved_resources[r])
	run_seed = int(raw.get("run_seed", 0))
	if run_seed <= 0:  # saves from before run seeds: one from now on
		run_seed = new_run_seed()
	shop_roll = int(raw.get("shop_roll", 0))
	techs_researched = Array(raw.get("techs_researched", []), TYPE_STRING, "", null)
	return {
		"gold":             int(raw.get("gold", 10)),
		"science":          int(raw.get("science", 0)),
		"hand_cards":       raw.get("hand_cards", []),
		"techs_researched": techs_researched,
		"cards":            card_ids,
		"card_counts":      raw.get("card_counts", []),
		"scene":            raw.get("scene", "shop"),
	}

# How much of resource r its offer needs (see OFFERS); 0 for a resource with no offer.
static func offer_threshold(r: String) -> int:
	return int(OFFERS.get(r, {}).get("threshold", 0))

# The resource whose offer is due (see OFFERS), in OFFERS order (Food first), or "" if none is.
func pending_offer() -> String:
	for r: String in OFFERS:
		if int(resources.get(r, 0)) >= offer_threshold(r) and int(offer_skipped.get(r, 0)) < turn:
			return r
	return ""

# The cards resource r's offer shows: up to OFFER_SIZE distinct cards of its types (and unit
# types) whose techs are researched, drawn from their own seed (the same however often it's
# loaded).
func offer_cards(r: String) -> Array[String]:
	var all := CardData.get_all()
	var offer: Dictionary = OFFERS[r]
	var pool: Array[String] = []
	for id: String in all:
		if not offer["types"].has(CardData.get_type(id)):
			continue
		if offer.has("unit_types") and not _any_in(CardData.unit_types(id), offer["unit_types"]):
			continue
		if CardData.requirements_met(id, techs_researched):
			pool.append(id)
	var out: Array[String] = []
	var rng := roll_rng(["offer", r, offers_taken])
	while not pool.is_empty() and out.size() < OFFER_SIZE:
		out.append(pool.pop_at(rng.randi() % pool.size()))
	return out

# A card of resource r's offer was taken: its threshold of r is spent.
func take_offer(r: String) -> void:
	spend_resources({r: offer_threshold(r)})
	offers_taken += 1

func skip_offer(r: String) -> void:
	offer_skipped[r] = turn

# Chops down the forest on town cell c: removes its tree and adds CHOP_LUMBER to the stockpile.
func chop(c: Vector2i) -> void:
	town_trees = town_trees.filter(func(t: Dictionary) -> bool:
		return Vector2i(int(t["x"]), int(t["y"])) != c)
	spend_resources({"lumber": -CHOP_LUMBER})

# HP lost to a combat: none for a win or draw, else one per enemy left, at most MAX_HP_LOSS.
func hp_loss(victory: bool, enemy_left: int) -> int:
	return 0 if victory else mini(enemy_left, MAX_HP_LOSS)

func has_save() -> bool:
	return FileAccess.file_exists(save_path)

# Launch progress gained each turn: the "launchProgress" of every building (Launch Sites).
func launch_yield() -> int:
	return building_bonus("launchProgress")

# Removes the save file (the run is over).
func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))

# Swaps the current scene synchronously. change_scene_to_file removes the old scene
# immediately but adds the new one deferred, which renders an empty frame when called
# late in a frame (e.g. from a tween's finished signal).
func swap_scene(path: String) -> void:
	var tree := get_tree()
	var old := tree.current_scene
	var new_scene := (load(path) as PackedScene).instantiate()
	tree.root.remove_child(old)
	tree.root.add_child(new_scene)
	tree.current_scene = new_scene
	old.queue_free()
