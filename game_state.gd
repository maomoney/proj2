extends Node

const FONT_SIZE := 24

var should_load_save := false
var saved_scene := "shop"  # "shop", "town" or "battlefield"; set by load_game()
var input_blocked := false  # true while a menu/settings overlay is open

# In-memory state passed between scenes (not saved to disk automatically)
var hand_cards: Array[String] = []
var gold := 1000
var science := 200
# Current turn; advances each time the player returns to the shop from the battlefield.
var turn := 1
var techs_researched: Array[String] = []
# Placed town tiles: [{"x": int, "y": int, "card_id": String}]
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
# The town map's view (Grid.get_view) when leaving for the battlefield, which starts from it
# before moving to the enemies; empty otherwise. Not saved.
var town_view: Dictionary = {}
# Explored grid cells: [{"x": int, "y": int}]; empty means a fresh map (center revealed).
var explored: Array = []
const SAVE_PATH := "user://save.json"

# Resources produced by buildings and spent as upkeep, in gold row order.
const RESOURCES: Array[String] = ["food", "horse", "copper", "iron", "coal", "steel", "oil"]

# Gold and science gained every turn before any buildings, added at the end of each combat phase.
const BASE_GOLD_YIELD := 10
const BASE_SCIENCE_YIELD := 10
# The per-turn currencies, and the key card data uses for their yields and upkeep.
const CURRENCY_KEYS: Dictionary[String, String] = {"gold": "coin", "science": "science"}

func base_yield(currency: String) -> int:
	return BASE_GOLD_YIELD if currency == "gold" else BASE_SCIENCE_YIELD

# Gold or science gained per turn: the base yield, plus buildings' yields, minus upkeep.
func turn_yield(currency: String) -> int:
	var breakdown := resource_breakdown(currency)
	var amount := base_yield(currency)
	for row: Dictionary in breakdown["yield"]:
		amount += row["amount"]
	for row: Dictionary in breakdown["upkeep"]:
		amount -= row["amount"]
	return amount

# Base gold each surplus unit of a resource sells for after combat.
const RESOURCE_SELL_VALUES: Dictionary[String, int] = {
	"food": 5, "horse": 10, "copper": 10, "iron": 15, "coal": 20, "steel": 30, "oil": 50,
}

# Gold one unit of resource r sells for: its base value plus the "sellBonus" of every building
# in town (e.g. Markets).
func sell_value(r: String) -> int:
	return RESOURCE_SELL_VALUES.get(r, 0) + building_bonus("sellBonus")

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

# Surplus resources (available after upkeep, above 0) and what they sell for, in RESOURCES
# order: [{"resource": String, "quantity": int, "gold": int}].
func surplus_sales() -> Array:
	var avail := available_resources()
	var sales := []
	for r in RESOURCES:
		if avail[r] > 0:
			sales.append({"resource": r, "quantity": avail[r], "gold": avail[r] * sell_value(r)})
	return sales

# The 8 cells around a town cell: "adjacent" includes diagonals.
const ADJACENT_DIRS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
	Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]
# Cell of a building placed nowhere in particular (lacking_resources without a cell).
const NO_TILE_CELL := Vector2i(-1000, -1000)

# Kinds of cell a "terrainBonus" (card data) can name, with the name a bonus from it shows
# under: "hill" is raised ground, "water" is next to a water cell (diagonals count).
const TERRAIN_NAMES: Dictionary[String, String] = {"hill": "Hill", "water": "Fresh Water"}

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
# "adjacent" a bonus from a neighbor (card_id is the bonus building, e.g. a Granary, at cell);
# "terrain" a bonus from the cell it stands on (card_id is the terrain's name, e.g. "Hill";
# cell is its own). Amounts use card data keys (gold is "coin").
func yield_sources() -> Array:
	var all := CardData.get_all()
	var at := {}  # Vector2i -> card_id
	for t in tiles:
		at[Vector2i(t["x"], t["y"])] = t["card_id"]
	var sources := []
	for c: Vector2i in at:
		var base: Dictionary = all.get(at[c], {}).get("yield", {})
		if base.is_empty():
			continue
		sources.append({"target": c, "cell": c, "card_id": at[c], "kind": "own", "amounts": base})
		for d in ADJACENT_DIRS:
			var bonus: Dictionary = all.get(at.get(c + d, ""), {}).get("adjacentBonus", {})
			if bonus.get("targets", []).has(at[c]):
				sources.append({"target": c, "cell": c + d, "card_id": at[c + d], "kind": "adjacent",
					"amounts": _on_each(base, bonus["amount"])})
		for tb: Array in terrain_bonuses(at[c], c):
			sources.append({"target": c, "cell": c, "card_id": tb[0], "kind": "terrain",
				"amounts": _on_each(base, tb[1])})
	return sources

# amount on each key of base.
static func _on_each(base: Dictionary, amount: int) -> Dictionary:
	var out := {}
	for k: String in base:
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
		for d in ADJACENT_DIRS:
			var src: String = at.get(c + d, "")
			var bonus: Dictionary = all.get(src, {}).get("adjacentBonus", {})
			if bonus.get("targets", []).has(id):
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
# "received" (all bonuses to it), "bonuses" ({source name: amounts} for each neighbor or
# terrain giving one) and "given" (bonuses it gives its neighbors).
func building_yields(cell: Vector2i) -> Dictionary:
	var all := CardData.get_all()
	var info := {"own": {}, "received": {}, "bonuses": {}, "given": {}}
	for src: Dictionary in yield_sources():
		var parts: Array = []
		if src["target"] == cell:
			if src["kind"] == "own":
				parts = [info["own"]]
			else:
				var source_name: String = all.get(src["card_id"], {}).get("name", src["card_id"])
				if not info["bonuses"].has(source_name):
					info["bonuses"][source_name] = {}
				parts = [info["received"], info["bonuses"][source_name]]
		elif src["cell"] == cell and src["kind"] == "adjacent":
			parts = [info["given"]]
		for part: Dictionary in parts:
			for k: String in src["amounts"]:
				part[k] = part.get(k, 0) + int(src["amounts"][k])
	return info

# Per-resource sum of the yields of all buildings in town, bonuses included.
func total_yield() -> Dictionary:
	var total := _zero_resources()
	for src: Dictionary in yield_sources():
		_add_resources(total, src["amounts"], 1)
	return total

# Per-resource yield left after the upkeep of all buildings in town and all units on the battlefield.
func available_resources() -> Dictionary:
	var avail := total_yield()
	var all := CardData.get_all()
	for t in tiles:
		_add_resources(avail, all.get(t["card_id"], {}).get("upkeep", {}), -1)
	for u in battle_units:
		_add_resources(avail, all.get(u["card_id"], {}).get("upkeep", {}), -1)
	return avail

# Resources in card_id's upkeep that would go negative if it were placed, empty if it can be.
# A building counts at `cell` in town, with its own yield and the bonuses it gives or gets there.
func lacking_resources(card_id: String, cell := NO_TILE_CELL) -> Array[String]:
	var data: Dictionary = CardData.get_all().get(card_id, {})
	var after: Dictionary
	if CardData.get_type(card_id) == "Building":
		tiles.append({"x": cell.x, "y": cell.y, "card_id": card_id})
		after = available_resources()
		tiles.pop_back()
	else:
		after = available_resources()
		_add_resources(after, data.get("yield", {}), 1)
		_add_resources(after, data.get("upkeep", {}), -1)
	var lacking: Array[String] = []
	for r: String in data.get("upkeep", {}):
		if after.get(r, 0) < 0:
			lacking.append(r)
	return lacking

# Where resource r (or currency "gold"/"science") comes from and goes: {"yield": rows,
# "upkeep": rows}, each row {"card_id", "count", "amount"} for one card type, largest amount
# first. Yields are buildings in town, with adjacency bonuses credited to the bonus building
# (count: how many give one) and terrain bonuses to the terrain, e.g. "Hill" (count: how many
# buildings get one); upkeep is buildings in town and units on the battlefield.
func resource_breakdown(r: String) -> Dictionary:
	r = CURRENCY_KEYS.get(r, r)  # gold yields are "coin" in card data
	var all := CardData.get_all()
	var yields := {}  # card_id -> row
	var upkeep := {}
	for src: Dictionary in yield_sources():
		_tally(yields, src["card_id"], int(src["amounts"].get(r, 0)), src["cell"])
	for t in tiles:
		_tally(upkeep, t["card_id"], int(all.get(t["card_id"], {}).get("upkeep", {}).get(r, 0)), Vector2i(t["x"], t["y"]))
	for u in battle_units:
		_tally(upkeep, u["card_id"], int(all.get(u["card_id"], {}).get("upkeep", {}).get(r, 0)), Vector2i(u["x"], u["y"]))
	for rows: Dictionary in [yields, upkeep]:
		for row: Dictionary in rows.values():
			row["count"] = row["cells"].size()
			row.erase("cells")
	return {"yield": _sorted_rows(yields), "upkeep": _sorted_rows(upkeep)}

# Adds amount to card_id's row, noting the cell it came from (rows count distinct cells).
static func _tally(rows: Dictionary, card_id: String, amount: int, cell: Vector2i) -> void:
	if amount == 0:
		return
	if not rows.has(card_id):
		rows[card_id] = {"card_id": card_id, "cells": {}, "amount": 0}
	rows[card_id]["cells"][cell] = true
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

func save_game(p_cards: Array, p_hand_cards: Array[String], p_gold: int, p_science: int = 0, p_scene: String = "shop") -> void:
	var data := {
		"gold":             p_gold,
		"science":          p_science,
		"hand_cards":       p_hand_cards,
		"techs_researched": techs_researched,
		"cards":            [],
		"scene":            p_scene,
		"tiles":            tiles,
		"explored":         explored,
		"town_elevation":   town_elevation,
		"town_trees":       town_trees,
		"town_water":       town_water,
		"battle_units":     battle_units,
		"battle_enemies":   battle_enemies,
		"turn":             turn,
	}
	for card in p_cards:
		data["cards"].append({"x": card.position.x, "y": card.position.y, "card_id": card.card_id})
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))

func load_game() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var json := JSON.new()
	json.parse(file.get_as_text())
	var raw = json.get_data()
	var card_states: Array = []
	for c in raw.get("cards", []):
		card_states.append({"position": Vector2(c["x"], c["y"]), "card_id": c.get("card_id", "")})
	tiles = []
	for t in raw.get("tiles", []):
		tiles.append({"x": int(t["x"]), "y": int(t["y"]), "card_id": str(t["card_id"])})
	turn = int(raw.get("turn", 1))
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
	techs_researched = Array(raw.get("techs_researched", []), TYPE_STRING, "", null)
	return {
		"gold":             int(raw.get("gold", 10)),
		"science":          int(raw.get("science", 0)),
		"hand_cards":       raw.get("hand_cards", []),
		"techs_researched": techs_researched,
		"cards":            card_states,
		"scene":            raw.get("scene", "shop"),
	}

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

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
