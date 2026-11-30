class_name CardData

const UNITS: Dictionary = {
	"clubman": {
		"name":        "Clubman",
		"description": "Stone age melee unit",
		"cost":        5,
		"icon_png": 	preload("res://assets/icons/Icons_RPG.png"),  # optional png override
		"icon":    	 	Vector2i(10, 0),
		"upkeep": 		{"food": 2, "iron": 1 },
		"atk":			1,
		"hp":			10,
		"def":          0,
		"speed": 		1
	},
	"bowman": {
		"name":        "Bowman",
		"description": "Stone age ranged unit",
		"cost":        7,
		"requires":	   ["archery"],
		"icon_png": 	preload("res://assets/icons/Icons_RPG.png"),  # optional png override
		"icon":    	 	Vector2i(5, 0),
		"upkeep": 		{"food": 1},
		"atk":			1,
		"hp":			10,
		"def":          0,
		"range":		20,
		"speed": 		1
	},
	"chariot": {
		"name":        "Chariot",
		"description": "Bronze age cav.    unit",
		"cost":        5,
		"icon_png": 	preload("res://assets/icons/Icons_RPG.png"),  # optional png override
		"icon":    	 	Vector2i(10, 0),
		"upkeep": 		{"food": 1, "horse": 1, "copper": 1},
		"atk":			2,
		"hp":			20,
		"def":          1,
		"speed": 		2
	},
}

const BUILDINGS: Dictionary = {
	"farm": {
		"name":        	"Farm",
		"description": 	"Produces Food",
		"cost":        	5,
		"upkeep": 		{},
		"yield": 			{"food": 2},
		"yieldPerWorker":	{"food": 3},
		"sprite": 			"assets/buildings/farm4.png",
		"spriteFPS": 		"4"
	},
	"granary": {
		"name":        	"Granary",
		"description": 	"Adjacent Farms, Pastures +1 Yield",
		"cost":        	20.  ,
		"requires":	   	["pottery"],
		"sprite": 			"assets/buildings/granary.png",
		"spriteFPS": 		"4"
	},
	"library": {
		"name":        	"Library",
		"description": 	"Produces Science",
		"cost":        	8,
		"requires":	   ["writing"],
		"upkeep": 		{},
		"yield": 			{"science": 5},
		"yieldPerWorker":	{"science": 3},
		"sprite": 			"assets/buildings/library.png",
		"spriteFPS": 		"4"
	},
	"pasture": {
		"name":        	"Pasture",
		"description": 	"Produces Horses, consumes Food",
		"cost":        	15. ,
		"requires":	   	[],
		"upkeep": 		{"food": 1},
		"icon":    	 	Vector2i(10, 3),
		"yield": 			{"horse": 1},
		"yieldPerWorker":	{"horse": 1},
		"sprite": 			"assets/buildings/pasture.png",
		"spriteFPS": 		"4"
	}
}

const TECHS: Dictionary = {
	"archery": {
		"name":        "Archery",
		"description": "Add Bowman to shop",
		"cost":        10,
	},
	"pottery": {
		"name":        "Pottery",
		"description": "Add Granary to shop",
		"cost":        10,
	},
	"writing": {
		"name":        "Writing",
		"description": "Add Library to shop",
		"cost":        20,
		"requires":	   ["pottery"]
	},
}
const WORKERS: Dictionary = {
	"worker": {
		"name":        "Worker",
		"description": "Increases Building Yield, consumes Food",
		"cost":        5,
		"upkeep": 		{"food": 1},
	},
}
static func get_all() -> Dictionary:
	var all := {}
	all.merge(UNITS)
	all.merge(BUILDINGS)
	all.merge(TECHS)
	all.merge(WORKERS)
	return all

static func get_type(card_id: String) -> String:
	if UNITS.has(card_id):     return "Unit"
	if BUILDINGS.has(card_id): return "Building"
	if TECHS.has(card_id):     return "Tech"
	if WORKERS.has(card_id):   return "Worker"
	return ""
