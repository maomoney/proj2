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

# Where each building's yield comes from: [{"cell", "card_id", "amounts"}], one entry for each
# building's own yield (card_id is the building) and one for each adjacent bonus to it (card_id
# is the bonus building, e.g. a Granary, at cell). Amounts use card data keys (gold is "coin").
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
		sources.append({"cell": c, "card_id": at[c], "amounts": base})
		for d in ADJACENT_DIRS:
			var bonus: Dictionary = all.get(at.get(c + d, ""), {}).get("adjacentBonus", {})
			if not bonus.get("targets", []).has(at[c]):
				continue
			var extra := {}
			for r: String in base:
				extra[r] = bonus["amount"]
			sources.append({"cell": c + d, "card_id": at[c + d], "amounts": extra})
	return sources

# Per-resource sum of the yields of all buildings in town, adjacency bonuses included.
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
# A building counts at `cell` in town, with its own yield and the adjacency bonuses it gives or
# gets there.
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
# first. Yields are buildings in town, adjacency bonuses credited to the bonus building (count is
# how many of them give one); upkeep is buildings in town and units on the battlefield.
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
