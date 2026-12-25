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

# Base gold each surplus unit of a resource sells for after combat.
const RESOURCE_SELL_VALUES: Dictionary[String, int] = {
	"food": 5, "horse": 10, "copper": 10, "iron": 15, "coal": 20, "steel": 30, "oil": 50,
}

# Surplus resources (available after upkeep, above 0) and what they sell for, in RESOURCES
# order: [{"resource": String, "quantity": int, "gold": int}].
func surplus_sales() -> Array:
	var avail := available_resources()
	var sales := []
	for r in RESOURCES:
		if avail[r] > 0:
			sales.append({"resource": r, "quantity": avail[r], "gold": avail[r] * RESOURCE_SELL_VALUES.get(r, 0)})
	return sales

# Per-resource sum of the yields of all buildings in town.
func total_yield() -> Dictionary:
	var total := _zero_resources()
	for t in tiles:
		_add_resources(total, CardData.get_all().get(t["card_id"], {}).get("yield", {}), 1)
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

# Resources that would go negative if card_id were placed (its own yield counts), empty if it can be.
func lacking_resources(card_id: String) -> Array[String]:
	var data: Dictionary = CardData.get_all().get(card_id, {})
	var after := available_resources()
	_add_resources(after, data.get("yield", {}), 1)
	_add_resources(after, data.get("upkeep", {}), -1)
	var lacking: Array[String] = []
	for r: String in data.get("upkeep", {}):
		if after.get(r, 0) < 0:
			lacking.append(r)
	return lacking

# Where resource r comes from and goes: {"yield": rows, "upkeep": rows}, each row
# {"card_id", "count", "amount"} for one card type (buildings in town, units on the battlefield),
# largest amount first.
func resource_breakdown(r: String) -> Dictionary:
	var all := CardData.get_all()
	var yields := {}  # card_id -> row
	var upkeep := {}
	for t in tiles:
		var data: Dictionary = all.get(t["card_id"], {})
		_tally(yields, t["card_id"], int(data.get("yield", {}).get(r, 0)))
		_tally(upkeep, t["card_id"], int(data.get("upkeep", {}).get(r, 0)))
	for u in battle_units:
		_tally(upkeep, u["card_id"], int(all.get(u["card_id"], {}).get("upkeep", {}).get(r, 0)))
	return {"yield": _sorted_rows(yields), "upkeep": _sorted_rows(upkeep)}

static func _tally(rows: Dictionary, card_id: String, amount: int) -> void:
	if amount == 0:
		return
	if not rows.has(card_id):
		rows[card_id] = {"card_id": card_id, "count": 0, "amount": 0}
	rows[card_id]["count"] += 1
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

# Adds sign * amounts into into, for the tracked RESOURCES only.
static func _add_resources(into: Dictionary, amounts: Dictionary, sign: int) -> void:
	for r: String in amounts:
		if into.has(r):
			into[r] += sign * int(amounts[r])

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
