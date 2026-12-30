class_name CardData

# Gold added to every resource's sell value by each Market in town.
const MARKET_SELL_BONUS := 1
# Free shop refreshes each turn from each Temple in town.
const TEMPLE_FREE_REFRESHES := 2
# Yield added to each target building around (diagonals included) a Granary (farms),
# Treadwheel Crane (mines) or Train Station (farms, mines): +amount on every resource the
# target yields. Doesn't stack: a target next to two of the same kind gets it once.
const GRANARY_YIELD_BONUS := 1
const CRANE_YIELD_BONUS := 1
const TRAIN_YIELD_BONUS := 3
# Food off the cost of exploring a cell from each Scout Camp in town (costs never go below 0).
const SCOUT_CAMP_EXPLORE_DISCOUNT := 1
# Yield added by the cell a building stands on: +amount on every resource it yields. Mines on
# a hill (raised ground).
const HILL_MINE_YIELD_BONUS := 1
# Stats added to the player's units of the target types by each of these buildings in town
# (enemies get none): Blacksmith, Armorer (melee, cavalry), Fletcher (ranged), Factory (gunpowder).
const BLACKSMITH_ATK_BONUS := 1
const ARMORER_DEF_BONUS := 1
const FLETCHER_ATK_BONUS := 1
const FACTORY_ATK_BONUS := 1
const FACTORY_DEF_BONUS := 1
# Extra attack a unit deals to units of a type (its "atkBonus"): Spearman vs cavalry.
const SPEARMAN_CAV_ATK_BONUS := 5
# A unit's "neighborBonus" (neighbor card id or unit type -> stats): added once per such ally on
# the 8 cells around it when combat starts (see Battle._apply_neighbor_bonuses). Bowmen massed
# together, Clubmen in a line of melee units.
const BOWMAN_MASSED_ATK_BONUS := 1
const CLUBMAN_LEVY_DEF_BONUS := 1
# Extra attack a unit deals to fleeing enemies (its "fleeingAtkBonus"): Chariots run them down.
const CHARIOT_FLEEING_ATK_BONUS := 3
# Launch progress added after each combat by each Launch Site in town.
const LAUNCH_SITE_PROGRESS := 1

const UNITS: Dictionary = {
	"clubman": {
		"name":        "Clubman",
		"description": "Ancient melee unit. +%d def per adjacent melee unit" % CLUBMAN_LEVY_DEF_BONUS,
		"neighborBonus":	{"melee": {"def": CLUBMAN_LEVY_DEF_BONUS}},
		"storeCost":        5,
		"resourceCost": 	{},
		"atk":			3,
		"hp":			18,
		"def":          0,
		"speed": 		1,
		"sprite": 		"assets/units/clubman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"type":			"melee"
	},
	"axeman": {
		"name":        "Axeman",
		"description": "Bronze age melee unit",
		"storeCost":        10,
		"requires":	   ["bronze_working"],
		"resourceCost": 	{},
		"atk":			5,
		"hp":			25,
		"def":          1,
		"speed": 		1,
		"sprite": 		"assets/units/clubman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"type":			"melee"
	},
	"spearman": {
		"name":        "Spearman",
		"description": "Bronze age melee unit. +%d atk vs cav units" % SPEARMAN_CAV_ATK_BONUS,
		"storeCost":        10,
		"requires":	   ["bronze_working"],
		"resourceCost": 	{},
		"atk":			3,
		"hp":			30,
		"def":          1,
		"speed": 		1,
		"sprite": 		"assets/units/clubman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"atkBonus":		{"cavalry": SPEARMAN_CAV_ATK_BONUS},  # unit type -> extra atk against it
		"type":			"melee"
	},
	"swordsman": {
		"name":        "Swordsman",
		"description": "Iron age melee unit",
		"storeCost":        5,
		"requires":	   ["iron_working"],
		"resourceCost": 	{},
		"atk":			7,
		"hp":			50,
		"def":          1,
		"speed": 		1,
		"sprite": 		"assets/units/clubman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"type":			"melee"
	},
	"pikeman": {
		"name":        "Pikeman",
		"description": "Medieval melee unit. +%d atk vs cav units",
		"storeCost":        5,
		"requires":	   ["engineering"],
		"resourceCost": 	{},
		"atk":			6,
		"hp":			40,
		"def":          1,
		"speed": 		1,
		"sprite": 		"assets/units/clubman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"atkBonus":		{"cavalry": SPEARMAN_CAV_ATK_BONUS},
		"type":			"melee"
	},
	"bowman": {
		"name":        "Bowman",
		"description": "Ancient ranged unit. +%d atk per adjacent Bowman" % BOWMAN_MASSED_ATK_BONUS,
		"neighborBonus":	{"bowman": {"atk": BOWMAN_MASSED_ATK_BONUS}},
		"storeCost":        6,
		"requires":	   ["archery"],
		"icon":    	 	Vector2i(5, 0),
		"resourceCost": 	{},
		"atk":			3,
		"hp":			12,
		"def":          0,
		"range":		4,  # cells
		"speed": 		1,
		"sprite": 		"assets/units/templates_archer.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"projectile": 	"assets/units/arrow.png",
		"projectileFrame": 5,  # attack frame (1-based) the projectile leaves on
		"type": 		"ranged"
	},
	"crossbowman": {
		"name":        "Crossbowman",
		"description": "Medieval ranged unit",
		"storeCost":        7,
		"requires":	   ["engineering"],
		"icon":    	 	Vector2i(5, 0),
		"resourceCost": 	{},
		"atk":			7,
		"hp":			20,
		"def":          0,
		"range":		6,  # cells
		"speed": 		1,
		"sprite": 		"assets/units/templates_archer.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"projectile": 	"assets/units/arrow.png",
		"projectileFrame": 5,  # attack frame (1-based) the projectile leaves on
		"type": 		"ranged"
	},
	"chariot": {
		"name":        "Chariot",
		"description": "Ancient cavalry unit. +%d atk vs fleeing units" % CHARIOT_FLEEING_ATK_BONUS,
		"fleeingAtkBonus":	CHARIOT_FLEEING_ATK_BONUS,
		"storeCost":        10,
		"requires":	   ["herding"],
		"icon":    	 	Vector2i(10, 0),
		"resourceCost": 	{},
		"atk":			4,
		"hp":			30,
		"def":          1,
		"speed": 		2,
		"sprite": 		"assets/units/horseman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"12",
		"spriteRow": 	"1",
		"type":			"cavalry"
	},
	"horseman": {
		"name":        "Horseman",
		"description": "Cavalry unit",
		"storeCost":        15,
		"requires":	   ["saddle"],
		"icon":    	 	Vector2i(10, 0),
		"resourceCost": 	{},
		"atk":			6,
		"hp":			50,
		"def":          2,
		"speed": 		2,
		"sprite": 		"assets/units/horseman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"type":			"cavalry"
	},
	"knight": {
		"name":        "Knight",
		"description": "Medieval cavalry unit",
		"storeCost":        5,
		"icon":    	 	Vector2i(10, 0),
		"requires":	   ["feudalism"],
		"resourceCost": 	{},
		"atk":			12,
		"hp":			100,
		"def":          4,
		"speed": 		2,
		"sprite": 		"assets/units/horseman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"12",
		"spriteRow": 	"1",
		"type":			"cavalry"
	},
	"ballista": {
		"name":        "Ballista",
		"description": "Fires piercing projectile",
		"storeCost":        7,
		"requires":	   ["machinery"],
		"icon":    	 	Vector2i(5, 0),
		"resourceCost": 	{},
		"atk":			8,
		"hp":			5,
		"def":          0,
		"range":		6,  # cells
		"speed": 		0.5,
		"sprite": 		"assets/units/templates_ballista.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"projectile": 	"assets/units/ballista-bolt.png",
		"projectileFrame": 5,  # attack frame (1-based) the projectile leaves on
		"piercing":		true,  # flies straight through its whole range, hitting every opponent in its path
		"fireRate":		0.5,   # attacks this many times as often as the default (one per 0.75 s)
		"type": 		"ranged"
	},
	"cannon": {
		"name":        "Cannon",
		"description": "Stronger than ballista",
		"storeCost":        7,
		"requires":	   ["ballistics"],
		"icon":    	 	Vector2i(5, 0),
		"resourceCost": 	{},
		"atk":			8,
		"hp":			10,
		"def":          0,
		"range":		4,  # cells
		"speed": 		1,
		"sprite": 		"assets/units/templates_ballista.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"projectile": 	"assets/units/arrow.png",
		"projectileFrame": 5,  # attack frame (1-based) the projectile leaves on
		"type": 		"gunpowder"
	},
	"artillery": {
		"name":        "Artillery",
		"description": "Stronger than cannon",
		"storeCost":        7,
		"requires":	   ["assembly_line"],
		"icon":    	 	Vector2i(5, 0),
		"resourceCost": 	{},
		"atk":			8,
		"hp":			10,
		"def":          0,
		"range":		4,  # cells
		"speed": 		1,
		"sprite": 		"assets/units/templates_ballista.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"projectile": 	"assets/units/arrow.png",
		"projectileFrame": 5,  # attack frame (1-based) the projectile leaves on
		"type": 		"gunpowder"
	},
	"musketman": {
		"name":        "Musketman",
		"description": "Early gunpowder unit",
		"storeCost":        7,
		"requires":	   ["chemistry"],
		"icon":    	 	Vector2i(5, 0),
		"resourceCost": 	{},
		"atk":			12,
		"hp":			20,
		"def":          1,
		"range":		8,  # cells
		"speed": 		1,
		"sprite": 		"assets/units/templates_archer.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"projectile": 	"assets/units/arrow.png",
		"projectileFrame": 5,  # attack frame (1-based) the projectile leaves on
		"type": 		"gunpowder"
	},
	"rifleman": {
		"name":        "Rifleman",
		"description": "Intermediate gunpowder unit",
		"storeCost":        7,
		"requires":	   ["rifling"],
		"icon":    	 	Vector2i(5, 0),
		"resourceCost": 	{},
		"atk":			2,
		"hp":			10,
		"def":          0,
		"range":		4,  # cells
		"speed": 		1,
		"sprite": 		"assets/units/templates_archer.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"projectile": 	"assets/units/arrow.png",
		"projectileFrame": 5,  # attack frame (1-based) the projectile leaves on
		"type": 		"gunpowder"
	},
	"tank": {
		"name":        "Tank",
		"description": "Modern gunpowder unit",
		"storeCost":        7,
		"requires":	   ["combustion"],
		"icon":    	 	Vector2i(5, 0),
		"resourceCost": 	{},
		"atk":			2,
		"hp":			10,
		"def":          0,
		"range":		4,  # cells
		"speed": 		1,
		"sprite": 		"assets/units/templates_archer.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"projectile": 	"assets/units/arrow.png",
		"projectileFrame": 5,  # attack frame (1-based) the projectile leaves on
		"type": 		"gunpowder"
	},
}

const BUILDINGS: Dictionary = {
	"farm": {
		"name":        	"Farm",
		"description": 	"Produces Food. Must be built next to Water",
		"storeCost":        	12,
		"placement":		"water",  # must stand on this kind of cell (see Grid.can_build)
		"resourceCost": 	{},
		"yield": 			{"food": 2},
		"yieldPerWorker":	{"food": 2},
		"sprite": 			"assets/buildings/farm4.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"granary": {
		"name":        	"Granary",
		"description": 	"Surrounding Farms +%d Yield (no stacking)" % GRANARY_YIELD_BONUS,
		"storeCost":        	18,
		"requires":	   	["pottery"],
		"resourceCost": 	{},
		"adjacentBonus":	{"targets": ["farm"], "amount": GRANARY_YIELD_BONUS},
		"sprite": 			"assets/buildings/granary2.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"library": {
		"name":        	"Library",
		"description": 	"Produces Science",
		"storeCost":        	24,
		"requires":	   ["writing"],
		"resourceCost": 	{},
		"yield": 			{"science": 5},
		"yieldPerWorker":	{"science": 3},
		"sprite": 			"assets/buildings/library2.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"university": {
		"name":        	"University",
		"description": 	"Produces Science",
		"storeCost":        	48,
		"requires":	   ["paper"],
		"resourceCost": 	{},
		"yield": 			{"science": 10},
		"yieldPerWorker":	{"science": 5},
		"sprite": 			"assets/buildings/university.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"lumber_camp": {
		"name":        	"Lumber Camp",
		"description": 	"Produces Lumber. Must be built on a Forest",
		"storeCost":        	12,
		"placement":		"forest",  # on a forest cell, its tree kept (see Grid.can_build)
		"resourceCost": 	{},
		"yield": 			{"lumber": 1},
		"yieldPerWorker":	{"lumber": 1},
		"sprite": 			"assets/buildings/lumber_camp_front.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"pasture": {
		"name":        	"Pasture",
		"description": 	"Produces Horses",
		"storeCost":        	12,
		"requires":	   	["herding"],
		"resourceCost": 	{},
		"icon":    	 	Vector2i(10, 3),
		"yield": 			{"horse": 1},
		"yieldPerWorker":	{"horse": 1},
		"sprite": 			"assets/buildings/pasture.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
	"market": {
		"name":        	"Market",
		"description": 	"Resources sell for +%d Gold" % MARKET_SELL_BONUS,
		"storeCost":        	24,
		"resourceCost": 	{},
		"requires":	   	["currency"],
		"sellBonus":		MARKET_SELL_BONUS,  # gold added to every resource's sell value
		"sprite": 			"assets/buildings/market.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"copper_mine": {
		"name":        	"Copper Mine",
		"description": 	"Produces Copper",
		"storeCost":        	15,
		"requires":	   	["bronze_working"],
		"resourceCost": 	{},
		"terrainBonus":		{"hill": HILL_MINE_YIELD_BONUS},  # see GameState.TERRAIN_NAMES
		"icon":    	 	Vector2i(10, 3),
		"yield": 			{"copper": 1},
		"yieldPerWorker":	{"copper": 1},
		"sprite": 			"assets/buildings/copper_mine.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
	"iron_mine": {
		"name":        	"Iron Mine",
		"description": 	"Produces Iron",
		"storeCost":        	15,
		"requires":	   	["iron_working"],
		"resourceCost": 	{},
		"terrainBonus":		{"hill": HILL_MINE_YIELD_BONUS},  # see GameState.TERRAIN_NAMES
		"icon":    	 	Vector2i(10, 3),
		"yield": 			{"iron": 1},
		"yieldPerWorker":	{"iron": 1},
		"sprite": 			"assets/buildings/iron_mine.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
	"coal_mine": {
		"name":        	"Coal Mine",
		"description": 	"Produces Coal",
		"storeCost":        	15,
		"requires":	   	["chemistry"],
		"resourceCost": 	{},
		"terrainBonus":		{"hill": HILL_MINE_YIELD_BONUS},  # see GameState.TERRAIN_NAMES
		"icon":    	 	Vector2i(10, 3),
		"yield": 			{"coal": 1},
		"yieldPerWorker":	{"coal": 1},
		"sprite": 			"assets/buildings/coal_mine.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
	"temple": {
		"name":        	"Temple",
		"description": 	"+%d free Refresh per turn" % TEMPLE_FREE_REFRESHES,
		"storeCost":        	20,
		"resourceCost": 	{},
		"requires":	   	["priesthood"],
		"freeRefreshes":	TEMPLE_FREE_REFRESHES,  # free shop refreshes per turn
		"sprite": 			"assets/buildings/temple.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"blacksmith": {
		"name":        	"Blacksmith",
		"description": 	"Melee, Cav units +%d atk" % BLACKSMITH_ATK_BONUS,
		"storeCost":        	20,
		"requires":	   	["iron_working"],
		"unitBonus":		{"types": ["melee", "cavalry"], "atk": BLACKSMITH_ATK_BONUS},
		"resourceCost": 	{},
		"sprite": 			"assets/buildings/blacksmith.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"fletcher": {
		"name":        	"Fletcher",
		"description": 	"Ranged units +%d atk" % FLETCHER_ATK_BONUS,
		"storeCost":        	20,
		"requires":	   	["engineering"],
		"unitBonus":		{"types": ["ranged"], "atk": FLETCHER_ATK_BONUS},
		"resourceCost": 	{},
		"sprite": 			"assets/buildings/fletcher.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"armorer": {
		"name":        	"Armorer",
		"description": 	"Melee, Cav units +%d def" % ARMORER_DEF_BONUS,
		"storeCost":        	10,
		"requires":	   	["feudalism"],
		"unitBonus":		{"types": ["melee", "cavalry"], "def": ARMORER_DEF_BONUS},
		"resourceCost": 	{},
		"sprite": 			"assets/buildings/armorer.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"crane": {
		"name":        	"Treadwheel Crane",
		"description": 	"Surrounding Mines +%d Yield (no stacking)" % CRANE_YIELD_BONUS,
		"storeCost":        	15,
		"requires":	   	["engineering"],
		"adjacentBonus":	{"targets": ["copper_mine", "iron_mine", "coal_mine"], "amount": CRANE_YIELD_BONUS},
		"resourceCost": 	{},
		"icon":    	 	Vector2i(10, 3),
		"sprite": 			"assets/buildings/crane.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
	"bank": {
		"name":        	"Bank",
		"description": 	"Produces Gold",
		"storeCost":        	40,
		"requires":	   ["banking"],
		"resourceCost": 	{},
		"yield": 			{"coin": 20},
		"yieldPerWorker":	{"coin": 10},
		"sprite": 			"assets/buildings/bank.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"foundry": {
		"name":        	"Steel Foundry",
		"description": 	"Produces Steel",
		"storeCost":        	15,
		"requires":	   	["steel_working"],
		"resourceCost": 	{},
		"icon":    	 	Vector2i(10, 3),
		"yield": 			{"steel": 3},
		"yieldPerWorker":	{"steel": 1},
		"sprite": 			"assets/buildings/foundry.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
	"factory": {
		"name":        	"Factory",
		"description": 	"Gunpowder units +%d atk, +%d def" % [FACTORY_ATK_BONUS, FACTORY_DEF_BONUS],
		"storeCost":        	15,
		"requires":	   	["assembly_line"],
		"unitBonus":		{"types": ["gunpowder"], "atk": FACTORY_ATK_BONUS, "def": FACTORY_DEF_BONUS},
		"resourceCost": 	{},
		"icon":    	 	Vector2i(10, 3),
		"sprite": 			"assets/buildings/factory.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
	"pumpjack": {
		"name":        	"Pumpjack",
		"description": 	"Produces Oil",
		"storeCost":        	15,
		"resourceCost": 	{},
		"requires":	   	["combustion"],
		"icon":    	 	Vector2i(10, 3),
		"yield": 			{"oil": 1},
		"yieldPerWorker":	{"oil": 1},
		"sprite": 			"assets/buildings/pumpjack.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
	"train": {
		"name":        	"Train Station",
		"description": 	"Surrounding Farms, Mines +%d Yield (no stacking)" % TRAIN_YIELD_BONUS,
		"storeCost":        	15,
		"requires":	   	["steel_working"],
		"adjacentBonus":	{"targets": ["farm", "copper_mine", "iron_mine", "coal_mine"], "amount": TRAIN_YIELD_BONUS},
		"resourceCost": 	{},
		"icon":    	 	Vector2i(10, 3),
		"sprite": 			"assets/buildings/train.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
	"monastery": {
		"name":        	"Monastery",
		"description": 	"Remove 1 non-tech card from Shop",
		"storeCost":        	15,
		"requires":	   	["theology"],
		"resourceCost": 	{},
		"icon":    	 	Vector2i(10, 3),
		"sprite": 			"assets/buildings/monastery.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
	"scout_camp": {
		"name":        	"Scout Camp",
		"description": 	"Exploring costs -%d Food" % SCOUT_CAMP_EXPLORE_DISCOUNT,
		"storeCost":        	15,
		"requires":	   	["saddle"],
		"exploreDiscount":	SCOUT_CAMP_EXPLORE_DISCOUNT,  # food off each explore
		"resourceCost": 	{},
		"icon":    	 	Vector2i(10, 3),
		"sprite": 			"assets/buildings/scout_camp.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
	"launch_site": {
		"name":        	"Launch Site",
		"description": 	"+%d Launch Progress / turn" % LAUNCH_SITE_PROGRESS,
		"launchProgress": LAUNCH_SITE_PROGRESS,
		"storeCost":        	1,
		"requires":	   	["rocketry"],
		# "resourceCost": 	{},
		"icon":    	 	Vector2i(10, 3),
		"sprite": 			"assets/buildings/launch_site.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
}

const TECHS: Dictionary = {
	"archery": {
		"name":        "Archery",
		"storeCost":        7,
	},
	"pottery": {
		"name":        "Pottery",
		"storeCost":        10,
	},
	"herding": {
		"name":        "Herding",
		"storeCost":        10,
	},
	"writing": {
		"name":        "Writing",
		"storeCost":        20,
		"requires":	   ["pottery"],
		"additionalCards": 1
	},
	"currency": {
		"name":        "Currency",
		"storeCost":        40,
		"requires":	   ["writing"],
		"additionalCards": 1
	},
	"priesthood": {
		"name":        "Priesthood",
		"storeCost":        40,
		"requires":	   ["writing"]
	},
	"paper": {
		"name":        "Paper",
		"storeCost":        60,
		"requires":	   ["currency"],
		"additionalCards": 1
	},
	"chemistry": {
		"name":        "Chemistry",
		"storeCost":        80,
		"requires":	   ["paper"]
	},
	"steel_working": {
		"name":        "Steel Working",
		"storeCost":        120,
		"requires":	   ["chemistry","engineering"]
	},
	"combustion": {
		"name":        "Combustion",
		"storeCost":        200,
		"requires":	   ["steel_working","rifling"]
	},
	"rocketry": {
		"name":        "Rocketry",
		"storeCost":        500,
		"requires":	   ["combustion","assembly_line"]
	},
	"bronze_working": {
		"name":        "Bronze Working",
		"storeCost":        20,
		"requires":	   ["pottery"]
	},
	"iron_working": {
		"name":        "Iron Working",
		"storeCost":        40,
		"requires":	   ["bronze_working"]
	},
	"machinery": {
		"name":        "Machinery",
		"storeCost":        40,
		"requires":	   ["bronze_working","archery"]
	},
	"engineering": {
		"name":        "Engineering",
		"storeCost":        80,
		"requires":	   ["machinery","iron_working"]
	},
	"ballistics": {
		"name":        "Ballistics",
		"storeCost":        120,
		"requires":	   ["engineering"]
	},
	"rifling": {
		"name":        "Rifling",
		"storeCost":        180,
		"requires":	   ["ballistics","chemistry"],
	},
	"assembly_line": {
		"name":        "Assembly Line",
		"storeCost":        200,
		"requires":	   ["rifling","steel_working"],
	},
	"saddle": {
		"name":        "Saddle",
		"storeCost":        20,
		"requires":	   ["herding"]
	},
	"feudalism": {
		"name":        "Feudalism",
		"storeCost":        80,
		"requires":	   ["saddle","iron_working"]
	},
	"banking": {
		"name":        "Banking",
		"storeCost":        120,
		"requires":	   ["feudalism","paper"],
		"additionalCards": 1
	},
	"economics": {
		"name":        "Economics",
		"storeCost":        200,
		"requires":	   ["banking"],
		"additionalCards": 1
	},
	"theology": {
		"name":        "Theology",
		"storeCost":        100,
		"requires":	   ["feudalism","priesthood"]
	}
}
const WORKERS: Dictionary = {
	"worker": {
		"name":        "Worker",
		"description": "Increases Yield",
		"storeCost":        8,
		"resourceCost": 	{},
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
# buildings and units that require it join the shop ("Add Spearman, Granary to shop"; techs it
# leads to aren't listed), and its additionalCards ("+1 card in shop"), a line each.
static func description(card_id: String) -> String:
	var all := get_all()
	var data: Dictionary = all.get(card_id, {})
	if data.has("description") or not TECHS.has(card_id):
		return str(data.get("description", ""))
	var lines: Array[String] = []
	var unlocks: Array[String] = []
	for group: Dictionary in [UNITS, BUILDINGS]:
		for id: String in group:
			if group[id].get("requires", []).has(card_id):
				unlocks.append(str(group[id].get("name", id)))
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
