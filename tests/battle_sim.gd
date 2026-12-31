extends RefCounted

# Offscreen battle simulation for the autoplay bot: the next battle, fought by the real Battle
# code on a hidden BattleGrid built from GameState (the town map, its buildings, and the
# enemies the battlefield will spawn this turn, on the same cells), stepped synchronously.
# Used to choose what to buy and where to stand: it's deterministic but for each unit's random
# idle frame at the start, so it matches the real battle closely, not exactly.
#
# A placement is an Array of {"card_id": String, "cell": Vector2i, "hold": float (> 0: holds a post)}.

const GRID_SCENE := preload("res://battlegrid.tscn")
const ENEMIES := preload("res://enemies.gd")
# Simulated seconds after which a battle counts as unfinished (a loss).
const MAX_T := 180.0
# What a lost HP is worth in gold, and what a battle not won costs on top (see cost()).
const HP_GOLD := 15.0
const NOT_WON_GOLD := 40.0

# A hidden BattleGrid under parent with the town map and this turn's enemies on it (as the
# battlefield sets them up). Free it when done.
static func make_grid(parent: Node) -> BattleGrid:
	var holder := Node2D.new()
	holder.visible = false
	holder.process_mode = Node.PROCESS_MODE_DISABLED  # no drawing upkeep; battles are stepped by hand
	parent.add_child(holder)
	var grid: BattleGrid = GRID_SCENE.instantiate()
	holder.add_child(grid)
	grid.set_map(GameState.town_elevation, GameState.town_water, GameState.town_trees,
			GameState.tiles, GameState.explored)
	if GameState.battle_enemies.is_empty():
		var t := GameState.next_combat_turn()  # the next battle's, on the turns between too
		var rng := GameState.roll_rng(["enemies", t])
		grid.spawn_enemies(ENEMIES.get_enemies(t, rng), rng)
	else:
		grid.load_units(GameState.battle_enemies, true)
	return grid

static func free_grid(grid: BattleGrid) -> void:
	grid.get_parent().queue_free()

# Fights placement against this turn's enemies: {"victory", "players_left", "enemies_left",
# "hp_lost", "loot" (gold worth of what the enemies kept), "cost" (see cost())}.
static func run(parent: Node, placement: Array) -> Dictionary:
	var grid := make_grid(parent)
	for p: Dictionary in placement:
		var c: Vector2i = p["cell"]
		if grid.has_unit(c):
			continue
		grid.place_unit(c, p["card_id"])
		grid.units[c].hold_post = float(p.get("hold", 0.0)) > 0.0
	var battle := Battle.new()
	grid.get_parent().add_child(battle)
	battle.start(grid, grid.units.values(), grid.enemies.values())
	var ticks := int(MAX_T / Battle.TICK)
	for i in ticks:
		if battle.get("_done"):
			break
		battle.call("_tick", Battle.TICK)
	var players := battle.survivors(false).size()
	var foes := battle.survivors(true).size()
	var victory: bool = battle.get("_done") and foes == 0 and players > 0
	var out := {"victory": victory, "players_left": players, "enemies_left": foes,
		"hp_lost": GameState.hp_loss(victory, foes), "loot": loot_worth(battle.loot_lost())}
	out["cost"] = cost(out)
	free_grid(grid)
	return out

# What a battle's outcome costs, in gold: the loot kept, the HP lost, and a flat NOT_WON_GOLD
# if it isn't a win.
static func cost(result: Dictionary) -> float:
	return float(result["loot"]) + HP_GOLD * int(result["hp_lost"]) \
		+ (0.0 if result["victory"] else NOT_WON_GOLD)

# The bot's gold worth of one unit of each resource (resources can't be sold: this only ranks
# loot kept and yields against gold).
const RESOURCE_WORTH := {
	"food": 2, "lumber": 3, "horse": 5, "copper": 5, "iron": 7, "coal": 10, "steel": 30, "oil": 20,
}

# Gold worth of loot amounts: gold and science 1 each, a resource its RESOURCE_WORTH.
static func loot_worth(amounts: Dictionary) -> float:
	var worth := 0.0
	for k: String in amounts:
		var each := float(RESOURCE_WORTH.get(k, 0)) if GameState.RESOURCES.has(k) else 1.0
		worth += each * int(amounts[k])
	return worth

# Cells for units card_ids (in order) in a formation on grid's player side: ranked by distance
# to anchor (a battle cell position), better ground first when use_terrain (raised ground for
# its damage bonus, forest for cover); melee units take the front cells, longer ranges the
# ones behind. Cells with enemies are skipped; the player's own units don't count. Fewer cells
# than units leaves the rest NO_CELL.
static func formation(grid: BattleGrid, card_ids: Array, anchor: Vector2, use_terrain: bool) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in BattleGrid.GRID_ROWS:
		for x in BattleGrid.GRID_COLS:
			var c := Vector2i(x, y)
			if grid.is_passable(c) and grid.is_player_side(c) and not grid.enemies.has(c):
				cells.append(c)
	var rank := func(c: Vector2i) -> float:
		var d := Vector2(c).distance_to(anchor)
		if use_terrain:
			d -= 1.5 * grid.elevation_at(c) + (1.0 if grid.has_tree(c) else 0.0)
		return d
	var keyed := cells.map(func(c: Vector2i) -> Array: return [rank.call(c), c])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var order := range(card_ids.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		return range_of(card_ids[a]) < range_of(card_ids[b]))
	var out: Array[Vector2i] = []
	out.resize(card_ids.size())
	out.fill(BattleGrid.NO_CELL)
	for i in mini(order.size(), keyed.size()):
		out[order[i]] = keyed[i][1]
	return out

static func range_of(id: String) -> int:
	return int(CardData.get_all().get(id, {}).get("range", 1))

# Where formations can face: the enemies' center, the buildings' center, and halfway between.
static func anchors(grid: BattleGrid) -> Array[Vector2]:
	var foe := _center(grid.enemies.keys())
	var town: Array = []
	for m: Vector2i in grid.building_map_cells():
		town.append(m * BattleGrid.SUBDIV + Vector2i.ONE * (BattleGrid.SUBDIV / 2))
	var home := _center(town) if not town.is_empty() else Vector2(BattleGrid.GRID_COLS, BattleGrid.GRID_ROWS) / 2.0
	return [foe, home.lerp(foe, 0.5), home]

static func _center(cells: Array) -> Vector2:
	var sum := Vector2.ZERO
	for c: Vector2i in cells:
		sum += Vector2(c)
	return sum / maxf(1.0, cells.size())

# Placement entries for card_ids on cells (NO_CELL ones left out), each holding a post if
# hold_melee or hold_ranged (by its range) is > 0.
static func placement(card_ids: Array, cells: Array[Vector2i], hold_melee: float, hold_ranged: float) -> Array:
	var out := []
	for i in card_ids.size():
		if cells[i] == BattleGrid.NO_CELL:
			continue
		var hold := hold_ranged if range_of(card_ids[i]) > 1 else hold_melee
		out.append({"card_id": card_ids[i], "cell": cells[i], "hold": hold})
	return out
