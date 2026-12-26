class_name CardData

# Gold added to every resource's sell value by each Market in town.
const MARKET_SELL_BONUS := 2
# Free shop refreshes each turn from each Temple in town.
const TEMPLE_FREE_REFRESHES := 1
# Yield added to each adjacent target building (sharing a side) by each Granary (farms,
# pastures), Treadwheel Crane (mines) and Train Station (farms, mines): +amount on every
# resource the target yields.
const GRANARY_YIELD_BONUS := 1
const CRANE_YIELD_BONUS := 1
const TRAIN_YIELD_BONUS := 3
# Gold off the cost of exploring a cell from each Scout Camp in town (costs never go below 0).
const SCOUT_CAMP_EXPLORE_DISCOUNT := 5
# Yield added by the cell a building stands on: +amount on every resource it yields. Mines on
# a hill (raised ground); farms next to water (sharing a side).
const HILL_MINE_YIELD_BONUS := 1
const WATER_FARM_YIELD_BONUS := 1

const UNITS: Dictionary = {
	"clubman": {
		"name":        "Clubman",
		"description": "Ancient melee unit",
		"cost":        5,
		"icon_png": 	preload("res://assets/icons/Icons_RPG.png"),  # optional png override
		"icon":    	 	Vector2i(10, 0),
		"upkeep": 		{"food": 1 },
		"atk":			2,
		"hp":			20,
		"def":          0,
		"speed": 		1,
		"sprite": 		"assets/units/clubman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1"
	},
	"bowman": {
		"name":        "Bowman",
		"description": "Ancient ranged unit",
		"cost":        7,
		"requires":	   ["archery"],
		"icon_png": 	preload("res://assets/icons/Icons_RPG.png"),  # optional png override
		"icon":    	 	Vector2i(5, 0),
		"upkeep": 		{"food": 1},
		"atk":			2,
		"hp":			10,
		"def":          0,
		"range":		4,  # cells
		"speed": 		1,
		"sprite": 		"assets/units/templates_archer.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"projectile": 	"assets/units/arrow.png"
	},
	# "horseman": {
	# 	"name":        "Horseman",
	# 	"description": "Cavalry unit",
	# 	"cost":        5,
	# 	"icon_png": 	preload("res://assets/icons/Icons_RPG.png"),  # optional png override
	# 	"icon":    	 	Vector2i(10, 0),
	# 	"upkeep": 		{"food": 2, "iron": 1 },
	# 	"atk":			5,
	# 	"hp":			50,
	# 	"def":          1,
	# 	"speed": 		2,
	# 	"sprite": 		"assets/units/horseman.png",
	# 	"spriteRes": 	"64,80",
	# 	"spriteFPS": 	"8",
	# 	"spriteRow": 	"1"
	# }
	# "chariot": {
	# 	"name":        "Chariot",
	# 	"description": "Ancient cavalry unit",
	# 	"cost":        5,
	# 	"icon_png": 	preload("res://assets/icons/Icons_RPG.png"),  # optional png override
	# 	"icon":    	 	Vector2i(10, 0),
	# 	"upkeep": 		{"food": 1, "horse": 1},
	# 	"atk":			2,
	# 	"hp":			20,
	# 	"def":          1,
	# 	"speed": 		2,
	# 	"sprite": 		"assets/units/chariot.png",
	# 	"spriteRes": 	"64,80",
	# 	"spriteFPS": 	"12",
	# 	"spriteRow": 	"1"
	# },
}

const BUILDINGS: Dictionary = {
	"farm": {
		"name":        	"Farm",
		"description": 	"Produces Food",
		"cost":        	12,
		"upkeep": 		{},
		"yield": 			{"food": 2},
		"yieldPerWorker":	{"food": 2},
		"terrainBonus":		{"water": WATER_FARM_YIELD_BONUS},  # see GameState.TERRAIN_NAMES
		"sprite": 			"assets/buildings/farm4.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"granary": {
		"name":        	"Granary",
		"description": 	"Adjacent Farms, Pastures +%d Yield" % GRANARY_YIELD_BONUS,
		"cost":        	24,
		"requires":	   	["pottery"],
		"adjacentBonus":	{"targets": ["farm", "pasture"], "amount": GRANARY_YIELD_BONUS},
		"sprite": 			"assets/buildings/granary2.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"library": {
		"name":        	"Library",
		"description": 	"Produces Science",
		"cost":        	24,
		"requires":	   ["writing"],
		"upkeep": 		{},
		"yield": 			{"science": 5},
		"yieldPerWorker":	{"science": 3},
		"sprite": 			"assets/buildings/library2.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	# "university": {
	# 	"name":        	"University",
	# 	"description": 	"Produces Science",
	# 	"cost":        	8,
	# 	"requires":	   [],
	# 	"upkeep": 		{},
	# 	"yield": 			{"science": 10},
	# 	"yieldPerWorker":	{"science": 5},
	# 	"sprite": 			"assets/buildings/university.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64"
	# },
	# "pasture": {
	# 	"name":        	"Pasture",
	# 	"description": 	"Produces Horses. Consumes Food",
	# 	"cost":        	15,
	# 	"requires":	   	[],
	# 	"upkeep": 		{"food": 1},
	# 	"icon":    	 	Vector2i(10, 3),
	# 	"yield": 			{"horse": 1},
	# 	"yieldPerWorker":	{"horse": 1},
	# 	"sprite": 			"assets/buildings/pasture.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64" 
	# },
	# "market": {
	# 	"name":        	"Market",
	# 	"description": 	"Resources sell for +%d Gold" % MARKET_SELL_BONUS,
	# 	"cost":        	20,
	# 	"requires":	   	[],
	# 	"sellBonus":		MARKET_SELL_BONUS,  # gold added to every resource's sell value
	# 	"sprite": 			"assets/buildings/market.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64"
	# },
	# "copper_mine": {
	# 	"name":        	"Copper Mine",
	# 	"description": 	"Produces Copper. Consumes Food",
	# 	"cost":        	15,
	# 	"requires":	   	[],
	# 	"upkeep": 		{"food": 1},
	# 	"terrainBonus":		{"hill": HILL_MINE_YIELD_BONUS},  # see GameState.TERRAIN_NAMES
	# 	"icon":    	 	Vector2i(10, 3),
	# 	"yield": 			{"copper": 1},
	# 	"yieldPerWorker":	{"copper": 1},
	# 	"sprite": 			"assets/buildings/copper_mine.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64" 
	# },
	# "iron_mine": {
	# 	"name":        	"Iron Mine",
	# 	"description": 	"Produces Iron. Consumes Food",
	# 	"cost":        	15,
	# 	"requires":	   	[],
	# 	"upkeep": 		{"food": 1},
	# 	"terrainBonus":		{"hill": HILL_MINE_YIELD_BONUS},  # see GameState.TERRAIN_NAMES
	# 	"icon":    	 	Vector2i(10, 3),
	# 	"yield": 			{"iron": 1},
	# 	"yieldPerWorker":	{"iron": 1},
	# 	"sprite": 			"assets/buildings/iron_mine.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64" 
	# },
	# "coal_mine": {
	# 	"name":        	"Coal Mine",
	# 	"description": 	"Produces Coal. Consumes Food",
	# 	"cost":        	15,
	# 	"requires":	   	[],
	# 	"upkeep": 		{"food": 1},
	# 	"terrainBonus":		{"hill": HILL_MINE_YIELD_BONUS},  # see GameState.TERRAIN_NAMES
	# 	"icon":    	 	Vector2i(10, 3),
	# 	"yield": 			{"coal": 1},
	# 	"yieldPerWorker":	{"coal": 1},
	# 	"sprite": 			"assets/buildings/coal_mine.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64" 
	# },
	# "temple": {
	# 	"name":        	"Temple",
	# 	"description": 	"+%d free Refresh per turn" % TEMPLE_FREE_REFRESHES,
	# 	"cost":        	20,
	# 	"requires":	   	[],
	# 	"freeRefreshes":	TEMPLE_FREE_REFRESHES,  # free shop refreshes per turn
	# 	"sprite": 			"assets/buildings/temple.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64"
	# },
	# "blacksmith": {
	# 	"name":        	"Blacksmith",
	# 	"description": 	"Melee, Cav units +1 atk",
	# 	"cost":        	20,
	# 	"requires":	   	[],
	# 	"upkeep": 		{"iron": 3},
	# 	"sprite": 			"assets/buildings/blacksmith.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64"
	# },
	# "fletcher": {
	# 	"name":        	"Fletcher",
	# 	"description": 	"Ranged units +1 atk",
	# 	"cost":        	20,
	# 	"requires":	   	[],
	# 	"upkeep": 		{"iron": 3},
	# 	"sprite": 			"assets/buildings/fletcher.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64"
	# },
	# "armorer": {
	# 	"name":        	"Armorer",
	# 	"description": 	"Melee, Cav units +1 def",
	# 	"cost":        	10,
	# 	"requires":	   	[],
	# 	"upkeep": 		{"iron": 2},
	# 	"sprite": 			"assets/buildings/armorer.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64"
	# },
	# "crane": {
	# 	"name":        	"Treadwheel Crane",
	# 	"description": 	"Adjacent mines +%d Yield" % CRANE_YIELD_BONUS,
	# 	"cost":        	15,
	# 	"requires":	   	[],
	# 	"adjacentBonus":	{"targets": ["copper_mine", "iron_mine", "coal_mine"], "amount": CRANE_YIELD_BONUS},
	# 	"upkeep": 		{},
	# 	"icon":    	 	Vector2i(10, 3),
	# 	"sprite": 			"assets/buildings/crane.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64" 
	# },
	# "bank": {
	# 	"name":        	"Bank",
	# 	"description": 	"Produces Gold",
	# 	"cost":        	10,
	# 	"requires":	   [],
	# 	"upkeep": 		{},
	# 	"yield": 			{"coin": 20},
	# 	"yieldPerWorker":	{"coin": 10},
	# 	"sprite": 			"assets/buildings/bank.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64"
	# },
	# "foundry": {
	# 	"name":        	"Steel Foundry",
	# 	"description": 	"Produces Steel",
	# 	"cost":        	15,
	# 	"requires":	   	[],
	# 	"upkeep": 		{"iron": 2, "coal": 1},
	# 	"icon":    	 	Vector2i(10, 3),
	# 	"yield": 			{"steel": 3},
	# 	"sprite": 			"assets/buildings/foundry.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64" 
	# },
	# "factory": {
	# 	"name":        	"Factory",
	# 	"description": 	"Gunpowder units +1 atk, +1 def",
	# 	"cost":        	15,
	# 	"requires":	   	[],
	# 	"upkeep": 		{"steel": 2},
	# 	"icon":    	 	Vector2i(10, 3),
	# 	"sprite": 			"assets/buildings/factory.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64" 
	# },
	# "pumpjack": {
	# 	"name":        	"Pumpjack",
	# 	"description": 	"Produces Oil",
	# 	"cost":        	15,
	# 	"requires":	   	[],
	# 	"icon":    	 	Vector2i(10, 3),
	# 	"yield": 			{"oil": 1},
	# 	"sprite": 			"assets/buildings/pumpjack.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64" 
	# },
	# "train": {
	# 	"name":        	"Train Station",
	# 	"description": 	"Adjacent farms, mines +%d Yield" % TRAIN_YIELD_BONUS,
	# 	"cost":        	15,
	# 	"requires":	   	[],
	# 	"adjacentBonus":	{"targets": ["farm", "copper_mine", "iron_mine", "coal_mine"], "amount": TRAIN_YIELD_BONUS},
	# 	"upkeep": 		{"steel": 1, "coal": 1},
	# 	"icon":    	 	Vector2i(10, 3),
	# 	"sprite": 			"assets/buildings/train.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64" 
	# },
	# "monastery": {
	# 	"name":        	"Monastery",
	# 	"description": 	"Remove 1 non-tech card from Shop",
	# 	"cost":        	15,
	# 	"requires":	   	[],
	# 	"upkeep": 		{},
	# 	"icon":    	 	Vector2i(10, 3),
	# 	"sprite": 			"assets/buildings/monastery.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64" 
	# },
	# "scout_camp": {
	# 	"name":        	"Scout Camp",
	# 	"description": 	"Exploring costs -%d Gold" % SCOUT_CAMP_EXPLORE_DISCOUNT,
	# 	"cost":        	15,
	# 	"requires":	   	[],
	# 	"exploreDiscount":	SCOUT_CAMP_EXPLORE_DISCOUNT,  # gold off each explore
	# 	"upkeep": 		{"horse": 1},
	# 	"icon":    	 	Vector2i(10, 3),
	# 	"sprite": 			"assets/buildings/scout_camp.png",
	# 	"spriteFPS": 		"4",
	# 	"spriteRes": 		"64,64" 
	# },
	"launch_site": {
		"name":        	"Launch Site",
		"description": 	"+1 Launch Progress / turn",
		"launchProgress": 1,
		"cost":        	1,
		"requires":	   	[],
		# "upkeep": 		{"copper": 1, "steel": 1, "oil": 1},
		"icon":    	 	Vector2i(10, 3),
		"sprite": 			"assets/buildings/launch_site.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
}

const TECHS: Dictionary = {
	"archery": {
		"name":        "Archery",
		"cost":        10,
	},
	"pottery": {
		"name":        "Pottery",
		"cost":        10,
	},
	"writing": {
		"name":        "Writing",
		"cost":        20,
		"requires":	   ["pottery"],
		"additionalCards": 1
	},
}
const WORKERS: Dictionary = {
	"worker": {
		"name":        "Worker",
		"description": "Increases Yield. Consumes Food",
		"cost":        7,
		"upkeep": 		{"food": 2},
		"sprite": 		"assets/units/worker_template.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"4",
	},
}
# Workers a building can hold, if it has a "yieldPerWorker" (others hold none).
const MAX_WORKERS := 3
const WORKER_ID := "worker"  # the worker card placed in buildings

# How many workers building card_id can hold: MAX_WORKERS if it has a yieldPerWorker, else 0.
static func worker_slots(card_id: String) -> int:
	return MAX_WORKERS if not BUILDINGS.get(card_id, {}).get("yieldPerWorker", {}).is_empty() else 0

# Extra cards the shop offers each turn for the researched techs: their "additionalCards".
static func additional_cards(techs_researched: Array) -> int:
	var n := 0
	for id in techs_researched:
		n += int(TECHS.get(id, {}).get("additionalCards", 0))
	return n

# Card card_id's description: its "description", or for a tech, what researching it does: the
# cards that require it join the shop ("Add Granary, Writing to shop"), and its additionalCards
# ("+1 card in shop"), a line each.
static func description(card_id: String) -> String:
	var all := get_all()
	var data: Dictionary = all.get(card_id, {})
	if data.has("description") or not TECHS.has(card_id):
		return str(data.get("description", ""))
	var lines: Array[String] = []
	var unlocks: Array[String] = []
	for id: String in all:
		if all[id].get("requires", []).has(card_id):
			unlocks.append(str(all[id].get("name", id)))
	if not unlocks.is_empty():
		lines.append("Add %s to shop" % ", ".join(unlocks))
	var extra := int(data.get("additionalCards", 0))
	if extra > 0:
		lines.append("+%d card%s in shop" % [extra, "" if extra == 1 else "s"])
	return "\n".join(lines)

static func get_all() -> Dictionary:
	var all := {}
	all.merge(UNITS)
	all.merge(BUILDINGS)
	all.merge(TECHS)
	all.merge(WORKERS)
	return all

const DEFAULT_SPRITE_RES := Vector2i(32, 32)

# Frame size of a card's spritesheet: "spriteRes" as "W,H" (or a Vector2i), else DEFAULT_SPRITE_RES.
static func sprite_res(data: Dictionary) -> Vector2i:
	var res = data.get("spriteRes", null)
	if res is Vector2i:
		return res
	if res is String:
		var parts: PackedStringArray = res.split(",")
		if parts.size() == 2 and parts[0].strip_edges().is_valid_int() and parts[1].strip_edges().is_valid_int():
			var v := Vector2i(parts[0].strip_edges().to_int(), parts[1].strip_edges().to_int())
			if v.x > 0 and v.y > 0:
				return v
		push_warning("Invalid spriteRes '%s', using default" % res)
	return DEFAULT_SPRITE_RES

# Row of a multi-row spritesheet holding the card's animation: "spriteRow" as an int or
# numeric string, else 0 (the top row).
static func sprite_row(data: Dictionary) -> int:
	var row = data.get("spriteRow", 0)
	if row is String and row.strip_edges().is_valid_int():
		row = row.strip_edges().to_int()
	if row is int and row >= 0:
		return row
	push_warning("Invalid spriteRow '%s', using 0" % str(row))
	return 0

static func get_type(card_id: String) -> String:
	if UNITS.has(card_id):     return "Unit"
	if BUILDINGS.has(card_id): return "Building"
	if TECHS.has(card_id):     return "Tech"
	if WORKERS.has(card_id):   return "Worker"
	return ""
