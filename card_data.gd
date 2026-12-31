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
# Stats added to units (both sides) of the target types by each of these buildings in town
# (their "unitBonus"): Blacksmith, Armorer (melee, cavalry), Fletcher (ranged), Factory (gunpowder).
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
const BOWMAN_MASSED_MAX := 2
const CLUBMAN_LEVY_DEF_BONUS := 1
# Extra attack a unit deals to fleeing enemies (its "fleeingAtkBonus"): Chariots run them down.
const CHARIOT_FLEEING_ATK_BONUS := 3
# Shieldbearer: allies on the 8 cells around it +def (its "givesNeighborBonus", see
# Battle.neighbor_bonus), twice that for allies holding a post ("holdingDouble").
const SHIELDBEARER_DEF_BONUS := 1
# Horse Lords (see Battle: Rout, Charge). "charge": extra atk on the first hit after walking
# Battle.CHARGE_CELLS cells; "chargeRout": that hit routs a target left below half hp;
# "chargeKillRout": a kill by it routs the enemies within n cells of the target. "routBelow": a
# hit leaving the target under that share of its hp routs it (Din); "routIsolated": a hit on an
# enemy with no ally within n cells routs it; "routedAtkBonus": extra atk vs routed enemies.
const CHARIOT_CHARGE := 4
const LANCER_CHARGE := 8
const DIN_ROUT_BELOW := 0.5
const RAIDER_ROUTED_ATK_BONUS := 2
const HUSSAR_ROUTED_ATK_BONUS := 3
const WAGON_LAAGER_DEF := 1
# Horn Blower ("horn"): every interval seconds routs the enemies within radius below that hp share.
const HORN := {"interval": 5.0, "radius": 3, "below": 0.4}
# Arsenal. Slinger: "loneAtkBonus" with no ally around it, "stagger" seconds its hits stop the
# target for, "skirmish": steps back from a melee enemy within that many cells. Spotter:
# "spotter": the target it marks takes this much more damage from its allies.
const SLINGER_LONE_ATK_BONUS := 2
const SLINGER_STAGGER := 0.5
const SLINGER_SKIRMISH := 2
const SPOTTER_MARK := 0.25
# Iron Bastion. Warden "taunt": enemies within n cells must target it. Standard Bearer "aura":
# allies within radius get its stats once (several bearers don't stack). Sapper "barricade":
# that many cells in front of it are walled off at battle start.
const WARDEN_TAUNT := 2
const BEARER_AURA := {"radius": 2, "def": 1, "guardRadius": 1}
const HALBERDIER_CAV_ATK_BONUS := 2
const SAPPER_BARRICADE := 2
# Ranger: extra attack while it stands in forest (its "forestAtkBonus"), and it walks through
# forest at full speed ("forestStride").
const RANGER_FOREST_ATK_BONUS := 2
# Launch progress added after each combat by each Launch Site in town.
const LAUNCH_SITE_PROGRESS := 1
# Stables: cavalry (both sides) +atk, plus more for each worker in it (its "unitBonus" "perWorker").
const STABLES_CAV_ATK_BONUS := 1
const STABLES_ATK_PER_WORKER := 1
const STABLES_WORKER_SLOTS := 2
# Arrow Cache: ranged units within its radius attack this many times as fast ("fireRate" site bonus).
const ARROW_CACHE_FIRE_RATE := 1.25
# Stake Field ("slowZone"): enemies walk at this share of their speed within radius town cells.
const STAKE_FIELD_SLOW := 0.5
# War Camp: cavalry deployed within its radius start with a Charge ready ("freeCharge") and
# walk this much faster for the first seconds ("rushSpeed", "rushTime").
const WAR_CAMP_RUSH := 1.3
const WAR_CAMP_RUSH_T := 3.0
# Trophy Hall: what each rout pays ("routReward") and each routed enemy killed ("routedKillReward").
const TROPHY_HALL_ROUT_GOLD := 1
const TROPHY_HALL_KILL_FOOD := 1
# Bastion Tower ("tower"): shoots the nearest enemy within range battle cells every interval
# seconds for damage (def doesn't cut it).
const BASTION_TOWER := {"range": 4, "interval": 2.0, "damage": 3}
# Food the player gets for each fleeing enemy killed or enemy routed, from each Bounty Post in
# town (its "fleeingKillReward", see Battle._kill, Battle._rout).
const BOUNTY_POST_FOOD := 2
# Drill Yard: melee units (both sides) holding position (see Unit.hold_left) +def, plus more
# with a worker in it (a "holding" unitBonus).
const DRILL_YARD_HOLD_DEF_BONUS := 2
const DRILL_YARD_DEF_PER_WORKER := 1
const DRILL_YARD_WORKER_SLOTS := 1
# A building's "siteBonus": stats for units standing on its cell, or within "radius" cells of it
# (diagonals counting as 1), when combat starts, kept all combat (see GameState.site_bonus).
# Once per kind of building: two Palisades around a unit add +1 def, not +2. Palisades (+def;
# a "wall" enemies can't walk through), Hunter's Lodges (Bowmen in its forest +atk) and
# Archery Ranges (ranged units +range).
const PALISADE_DEF_BONUS := 1
const HUNTERS_LODGE_BOWMAN_ATK_BONUS := 1
const ARCHERY_RANGE_RANGE_BONUS := 1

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
		"storeCost":        14,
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
		"description": "Medieval melee unit. +%d atk vs cav units" % SPEARMAN_CAV_ATK_BONUS,
		"storeCost":        13,
		"requires":	   ["fortification"],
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
		"description": "Ancient ranged unit. +%d atk per adjacent Bowman (max +%d)" % [BOWMAN_MASSED_ATK_BONUS, BOWMAN_MASSED_MAX],
		"neighborBonus":	{"bowman": {"atk": BOWMAN_MASSED_ATK_BONUS, "max": BOWMAN_MASSED_MAX}},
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
		"storeCost":        12,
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
		"description": "Charge: +%d atk on its first hit after moving 3 tiles; routs the target if left below half hp" % CHARIOT_CHARGE,
		"charge":	CHARIOT_CHARGE,
		"chargeRout":	true,
		"storeCost":        10,
		"requires":	   ["herding"],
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
	"war_wagon": {
		"name":        "War Wagon",
		"description": "Din: routs enemies it hits below half hp. Laager: adjacent allies +%d def" % WAGON_LAAGER_DEF,
		"routBelow":	DIN_ROUT_BELOW,
		"givesNeighborBonus":	{"def": WAGON_LAAGER_DEF},
		"storeCost":        9,
		"requires":	   ["herding"],
		"resourceCost": 	{},
		"atk":			3,
		"hp":			40,
		"def":          2,
		"speed": 		1,
		"sprite": 		"assets/units/templates_ballista.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"type":			"cavalry"
	},
	"shieldbearer": {
		"name":        "Shieldbearer",
		"description": "Adjacent allies +%d def, doubled for allies holding a post" % SHIELDBEARER_DEF_BONUS,
		"givesNeighborBonus":	{"def": SHIELDBEARER_DEF_BONUS},
		"holdingDouble":	true,
		"storeCost":        7,
		"requires":	   ["bronze_working"],
		"resourceCost": 	{},
		"atk":			1,
		"hp":			30,
		"def":          3,
		"speed": 		1,
		"sprite": 		"assets/units/clubman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"type":			"melee"
	},
	"warden": {
		"name":        "Warden",
		"description": "Taunt: enemies within %d tiles must target it" % WARDEN_TAUNT,
		"taunt":	WARDEN_TAUNT,
		"storeCost":        9,
		"requires":	   ["bronze_working"],
		"resourceCost": 	{},
		"atk":			2,
		"hp":			45,
		"def":          3,
		"speed": 		1,
		"sprite": 		"assets/units/clubman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"type":			"melee"
	},
	"standard_bearer": {
		"name":        "Standard Bearer",
		"description": "Allies within %d tiles +%d def and +%d guard radius" % [BEARER_AURA["radius"], BEARER_AURA["def"], BEARER_AURA["guardRadius"]],
		"aura":	BEARER_AURA,
		"storeCost":        10,
		"requires":	   ["iron_working"],
		"resourceCost": 	{},
		"atk":			2,
		"hp":			30,
		"def":          1,
		"speed": 		1,
		"sprite": 		"assets/units/clubman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"type":			"melee"
	},
	"halberdier": {
		"name":        "Halberdier",
		"description": "Reach 2: strikes past an ally. +%d atk vs cav units" % HALBERDIER_CAV_ATK_BONUS,
		"atkBonus":	{"cavalry": HALBERDIER_CAV_ATK_BONUS},
		"storeCost":        12,
		"requires":	   ["fortification"],
		"resourceCost": 	{},
		"atk":			6,
		"hp":			40,
		"def":          1,
		"range":		2,  # cells
		"speed": 		1,
		"sprite": 		"assets/units/clubman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"type":			"melee"
	},
	"sapper": {
		"name":        "Sapper",
		"description": "At battle start, barricades the %d tiles in front of it" % SAPPER_BARRICADE,
		"barricade":	SAPPER_BARRICADE,
		"storeCost":        10,
		"requires":	   ["fortification"],
		"resourceCost": 	{},
		"atk":			4,
		"hp":			30,
		"def":          1,
		"speed": 		1,
		"sprite": 		"assets/units/clubman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"type":			"melee"
	},
	"slinger": {
		"name":        "Slinger",
		"description": "+%d atk with no ally adjacent. Hits stagger %.1fs. Falls back from melee" % [SLINGER_LONE_ATK_BONUS, SLINGER_STAGGER],
		"loneAtkBonus":	SLINGER_LONE_ATK_BONUS,
		"stagger":	SLINGER_STAGGER,
		"skirmish":	SLINGER_SKIRMISH,
		"storeCost":        5,
		"requires":	   ["archery"],
		"resourceCost": 	{},
		"atk":			2,
		"hp":			12,
		"def":          0,
		"range":		3,  # cells
		"speed": 		1,
		"sprite": 		"assets/units/templates_archer.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"projectile": 	"assets/units/arrow.png",
		"projectileFrame": 5,
		"type":			"ranged"
	},
	"spotter": {
		"name":        "Spotter",
		"description": "Doesn't attack. Marks the nearest enemy: allies deal it +%d%% damage" % roundi(SPOTTER_MARK * 100),
		"spotter":	SPOTTER_MARK,
		"storeCost":        8,
		"requires":	   ["machinery"],
		"resourceCost": 	{},
		"atk":			0,
		"hp":			15,
		"def":          0,
		"range":		5,  # cells
		"speed": 		1,
		"sprite": 		"assets/units/templates_archer.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"type":			"ranged"
	},
	"ranger": {
		"name":        "Ranger",
		"description": "+%d atk in forest. Full speed in forest" % RANGER_FOREST_ATK_BONUS,
		"forestAtkBonus":	RANGER_FOREST_ATK_BONUS,
		"forestStride":	true,
		"storeCost":        10,
		"requires":	   ["machinery"],
		"resourceCost": 	{},
		"atk":			3,
		"hp":			15,
		"def":          0,
		"range":		4,  # cells
		"speed": 		1,
		"sprite": 		"assets/units/templates_archer.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"projectile": 	"assets/units/arrow.png",
		"projectileFrame": 5,
		"type": 		"ranged"
	},
	"raider": {
		"name":        "Raider",
		"description": "Hunts the most isolated enemy. Routs a hit enemy with no ally within 2. +%d atk vs routed" % RAIDER_ROUTED_ATK_BONUS,
		"targetsIsolated":	true,
		"routIsolated":	2,
		"routedAtkBonus":	RAIDER_ROUTED_ATK_BONUS,
		"storeCost":        10,
		"requires":	   ["saddle"],
		"resourceCost": 	{},
		"atk":			4,
		"hp":			25,
		"def":          0,
		"speed": 		2.5,
		"sprite": 		"assets/units/horseman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"12",
		"spriteRow": 	"1",
		"type":			"cavalry"
	},
	"horn_blower": {
		"name":        "Horn Blower",
		"description": "Every %ds routs enemies within %d tiles below %d%% hp" % [HORN["interval"], HORN["radius"], roundi(HORN["below"] * 100)],
		"horn":	HORN,
		"storeCost":        9,
		"requires":	   ["saddle"],
		"resourceCost": 	{},
		"atk":			2,
		"hp":			25,
		"def":          1,
		"speed": 		2,
		"sprite": 		"assets/units/horseman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"type":			"cavalry"
	},
	"horse_archer": {
		"name":        "Horse Archer",
		"description": "Cavalry and ranged unit: gets both's bonuses",
		"storeCost":        12,
		"requires":	   ["saddle"],
		"resourceCost": 	{},
		"atk":			3,
		"hp":			22,
		"def":          0,
		"range":		3,  # cells
		"speed": 		2,
		"sprite": 		"assets/units/horseman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"projectile": 	"assets/units/arrow.png",
		"projectileFrame": 4,
		"type":			["cavalry", "ranged"]  # every type it counts as (see CardData.unit_types)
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
	"dragoon": {
		"name":        "Dragoon",
		"description": "Cavalry and ranged unit: gets both's bonuses",
		"storeCost":        18,
		"requires":	   ["cavalry_tactics"],
		"resourceCost": 	{},
		"atk":			6,
		"hp":			40,
		"def":          2,
		"range":		4,  # cells
		"speed": 		2,
		"sprite": 		"assets/units/horseman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"projectile": 	"assets/units/arrow.png",
		"projectileFrame": 4,
		"type":			["cavalry", "ranged"]
	},
	"knight": {
		"name":        "Knight",
		"description": "Medieval cavalry unit",
		"storeCost":        22,
		"requires":	   ["feudalism"],
		"icon":    	 	Vector2i(10, 0),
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
	"lancer": {
		"name":        "Lancer",
		"description": "Charge: +%d atk on its first hit after moving 3 tiles; a charge kill routs enemies next to the target" % LANCER_CHARGE,
		"charge":	LANCER_CHARGE,
		"chargeKillRout":	1,
		"storeCost":        16,
		"requires":	   ["feudalism"],
		"resourceCost": 	{},
		"atk":			8,
		"hp":			60,
		"def":          2,
		"speed": 		2,
		"sprite": 		"assets/units/horseman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"12",
		"spriteRow": 	"1",
		"type":			"cavalry"
	},
	"battle_wagon": {
		"name":        "Battle Wagon",
		"description": "Cavalry and ranged. Din: routs enemies it hits below half hp. Laager: adjacent allies +%d def" % WAGON_LAAGER_DEF,
		"routBelow":	DIN_ROUT_BELOW,
		"givesNeighborBonus":	{"def": WAGON_LAAGER_DEF},
		"storeCost":        16,
		"requires":	   ["feudalism"],
		"resourceCost": 	{},
		"atk":			5,
		"hp":			50,
		"def":          2,
		"range":		3,  # cells
		"speed": 		1,
		"sprite": 		"assets/units/templates_ballista.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"8",
		"spriteRow": 	"1",
		"projectile": 	"assets/units/arrow.png",
		"projectileFrame": 5,
		"type":			["cavalry", "ranged"]
	},
	"hussar": {
		"name":        "Hussar",
		"description": "Routs enemies it hits below half hp. +%d atk vs routed" % HUSSAR_ROUTED_ATK_BONUS,
		"routBelow":	DIN_ROUT_BELOW,
		"routedAtkBonus":	HUSSAR_ROUTED_ATK_BONUS,
		"storeCost":        18,
		"requires":	   ["cavalry_tactics"],
		"resourceCost": 	{},
		"atk":			8,
		"hp":			55,
		"def":          2,
		"speed": 		3,
		"sprite": 		"assets/units/horseman.png",
		"spriteRes": 	"64,80",
		"spriteFPS": 	"12",
		"spriteRow": 	"1",
		"type":			"cavalry"
	},
	"ballista": {
		"name":        "Ballista",
		"description": "Fires piercing projectile",
		"storeCost":        12,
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
		"requires":	   ["rifling"],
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
		"type":			["cavalry", "gunpowder"]  # the modern cavalry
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
		"requires":	   ["pottery"],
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
		"requires":	   ["herding"],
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
		"requires":	   ["currency"],
		"resourceCost": 	{},
		"sellBonus":		MARKET_SELL_BONUS,  # gold added to every resource's sell value
		"sprite": 			"assets/buildings/market.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"copper_mine": {
		"name":        	"Copper Mine",
		"description": 	"Produces Copper",
		"storeCost":        	15,
		"requiresAny":	["bronze_working", "archery"],  # Bastion or Arsenal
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
		"requiresAny":	["iron_working", "machinery"],  # Bastion or Arsenal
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
		"requiresAny":	["steel_working", "chemistry", "cavalry_tactics"],  # any line, tier 4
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
		"requires":	   ["priesthood"],
		"resourceCost": 	{},
		"freeRefreshes":	TEMPLE_FREE_REFRESHES,  # free shop refreshes per turn
		"sprite": 			"assets/buildings/temple.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"blacksmith": {
		"name":        	"Blacksmith",
		"description": 	"Melee, Cav units +%d atk" % BLACKSMITH_ATK_BONUS,
		"storeCost":        	20,
		"requires":	   ["iron_working"],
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
		"requires":	   ["engineering"],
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
		"requires":	   ["feudalism"],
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
		"requires":	   ["fortification"],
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
		"requires":	   ["steel_working"],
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
		"requires":	   ["assembly_line"],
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
		"requires":	   ["combustion"],
		"resourceCost": 	{},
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
		"requires":	   ["steel_working"],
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
		"requires":	   ["theology"],
		"resourceCost": 	{},
		"icon":    	 	Vector2i(10, 3),
		"sprite": 			"assets/buildings/monastery.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
	"scout_camp": {
		"name":        	"Scout Camp",
		"description": 	"Exploring costs -%d Gold" % SCOUT_CAMP_EXPLORE_DISCOUNT,
		"storeCost":        	15,
		"requires":	   ["cavalry_tactics"],
		"exploreDiscount":	SCOUT_CAMP_EXPLORE_DISCOUNT,  # gold off each explore
		"resourceCost": 	{},
		"icon":    	 	Vector2i(10, 3),
		"sprite": 			"assets/buildings/scout_camp.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
	"stables": {
		"name":        	"Stables",
		"description": 	"Cavalry +%d atk, +%d per worker" % [STABLES_CAV_ATK_BONUS, STABLES_ATK_PER_WORKER],
		"storeCost":        	14,
		"requires":	   ["saddle"],
		"resourceCost": 	{},
		"workerSlots":		STABLES_WORKER_SLOTS,
		"unitBonus":		{"types": ["cavalry"], "atk": STABLES_CAV_ATK_BONUS, "perWorker": {"atk": STABLES_ATK_PER_WORKER}},
		"sprite": 			"assets/buildings/stables.png",
		"spriteRes": 		"64,64"
	},
	"bounty_post": {
		"name":        	"Bounty Post",
		"description": 	"+%d Food per enemy routed, or killed fleeing" % BOUNTY_POST_FOOD,
		"storeCost":        	12,
		"requires":	   ["herding"],
		"resourceCost": 	{},
		"fleeingKillReward":	{"food": BOUNTY_POST_FOOD},
		"sprite": 			"assets/buildings/bounty_post.png",
		"spriteRes": 		"64,64"
	},
	"palisade": {
		"name":        	"Palisade",
		"description": 	"Wall: enemies can't pass. Units on or next to it +%d def" % PALISADE_DEF_BONUS,
		"storeCost":        	8,
		"requires":	   ["bronze_working"],
		"resourceCost": 	{},
		"wall":				true,
		"siteBonus":		{"radius": 1, "def": PALISADE_DEF_BONUS},
		"sprite": 			"assets/buildings/palisade.png",
		"spriteRes": 		"64,64"
	},
	"drill_yard": {
		"name":        	"Drill Yard",
		"description": 	"Melee units holding position +%d def, +%d per worker" % [DRILL_YARD_HOLD_DEF_BONUS, DRILL_YARD_DEF_PER_WORKER],
		"storeCost":        	15,
		"requires":	   ["fortification"],
		"resourceCost": 	{},
		"workerSlots":		DRILL_YARD_WORKER_SLOTS,
		"unitBonus":		{"types": ["melee"], "def": DRILL_YARD_HOLD_DEF_BONUS, "perWorker": {"def": DRILL_YARD_DEF_PER_WORKER}, "holding": true},
		"sprite": 			"assets/buildings/drill_yard.png",
		"spriteRes": 		"64,64"
	},
	"hunters_lodge": {
		"name":        	"Hunter's Lodge",
		"description": 	"Produces Food. Bowmen on it +%d atk. Must be built on a Forest" % HUNTERS_LODGE_BOWMAN_ATK_BONUS,
		"storeCost":        	12,
		"requires":	   ["archery"],
		"placement":		"forest",
		"resourceCost": 	{},
		"yield": 			{"food": 1},
		"yieldPerWorker":	{"food": 1},
		"siteBonus":		{"radius": 0, "cards": ["bowman"], "atk": HUNTERS_LODGE_BOWMAN_ATK_BONUS},
		"sprite": 			"assets/buildings/hunters_lodge.png",
		"spriteRes": 		"64,64"
	},
	"archery_range": {
		"name":        	"Archery Range",
		"description": 	"Ranged units on or next to it +%d range" % ARCHERY_RANGE_RANGE_BONUS,
		"storeCost":        	16,
		"requires":	   ["machinery"],
		"resourceCost": 	{},
		"siteBonus":		{"radius": 1, "types": ["ranged"], "range": ARCHERY_RANGE_RANGE_BONUS},
		"sprite": 			"assets/buildings/archery_range.png",
		"spriteRes": 		"64,64"
	},
	"arrow_cache": {
		"name":        	"Arrow Cache",
		"description": 	"Ranged units within 2 tiles attack %d%% faster" % roundi((ARROW_CACHE_FIRE_RATE - 1.0) * 100),
		"storeCost":        	12,
		"requires":	   ["archery"],
		"resourceCost": 	{},
		"siteBonus":		{"radius": 2, "types": ["ranged"], "fireRate": ARROW_CACHE_FIRE_RATE},
		"sprite": 			"assets/buildings/fletcher.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"stake_field": {
		"name":        	"Stake Field",
		"description": 	"Enemies move at half speed on and around it",
		"storeCost":        	12,
		"requires":	   ["machinery"],
		"resourceCost": 	{},
		"slowZone":			{"radius": 1, "mult": STAKE_FIELD_SLOW},
		"sprite": 			"assets/buildings/drill_yard.png",
		"spriteRes": 		"64,64"
	},
	"war_camp": {
		"name":        	"War Camp",
		"description": 	"Cavalry deployed within 2 tiles start with a Charge ready and +%d%% speed for %ds" % [roundi((WAR_CAMP_RUSH - 1.0) * 100), WAR_CAMP_RUSH_T],
		"storeCost":        	12,
		"requires":	   ["herding"],
		"resourceCost": 	{},
		"siteBonus":		{"radius": 2, "types": ["cavalry"], "freeCharge": true, "rushSpeed": WAR_CAMP_RUSH, "rushTime": WAR_CAMP_RUSH_T},
		"sprite": 			"assets/buildings/stables.png",
		"spriteRes": 		"64,64"
	},
	"trophy_hall": {
		"name":        	"Trophy Hall",
		"description": 	"+%d Gold per enemy routed, +%d Food per routed enemy killed" % [TROPHY_HALL_ROUT_GOLD, TROPHY_HALL_KILL_FOOD],
		"storeCost":        	14,
		"requires":	   ["saddle"],
		"resourceCost": 	{},
		"routReward":		{"gold": TROPHY_HALL_ROUT_GOLD},
		"routedKillReward":	{"food": TROPHY_HALL_KILL_FOOD},
		"sprite": 			"assets/buildings/bounty_post.png",
		"spriteRes": 		"64,64"
	},
	"bastion_tower": {
		"name":        	"Bastion Tower",
		"description": 	"Shoots the nearest enemy within 2 tiles every %ds for %d damage" % [BASTION_TOWER["interval"], BASTION_TOWER["damage"]],
		"storeCost":        	16,
		"requires":	   ["fortification"],
		"resourceCost": 	{},
		"tower":			BASTION_TOWER,
		"sprite": 			"assets/buildings/scout_camp.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64"
	},
	"launch_site": {
		"name":        	"Launch Site",
		"description": 	"+%d Launch Progress / turn" % LAUNCH_SITE_PROGRESS,
		"launchProgress": LAUNCH_SITE_PROGRESS,
		"storeCost":        	1,
		"requires":	   ["rocketry"],
		# "resourceCost": 	{},
		"icon":    	 	Vector2i(10, 3),
		"sprite": 			"assets/buildings/launch_site.png",
		"spriteFPS": 		"4",
		"spriteRes": 		"64,64" 
	},
}

# Three lines of five techs, one per archetype, each ending in a tech that opens Rocketry (its
# "requiresAny": one of them is enough, see CardData.requirements_met), so each archetype gets
# to Rocketry on its own: Horse Lords (Herding .. Mechanization), Iron Bastion (Bronze Working
# .. Assembly Line), Arsenal (Archery .. Rifling). Their costs match tier by tier. The economy
# line (Pottery ..) speeds up science and widens the shop but leads to no Rocketry.
const TECHS: Dictionary = {
	# Horse Lords
	"herding": {
		"name":        "Herding",
		"storeCost":        10,
	},
	"saddle": {
		"name":        "Horseback Riding",
		"storeCost":        25,
		"requires":	   ["herding"]
	},
	"feudalism": {
		"name":        "Feudalism",
		"storeCost":        50,
		"requires":	   ["saddle"]
	},
	"cavalry_tactics": {
		"name":        "Cavalry Tactics",
		"storeCost":        90,
		"requires":	   ["feudalism"]
	},
	"combustion": {
		"name":        "Mechanization",
		"storeCost":        200,
		"requires":	   ["cavalry_tactics"]
	},
	# Iron Bastion
	"bronze_working": {
		"name":        "Bronze Working",
		"storeCost":        10,
	},
	"iron_working": {
		"name":        "Iron Working",
		"storeCost":        25,
		"requires":	   ["bronze_working"]
	},
	"fortification": {
		"name":        "Fortification",
		"storeCost":        50,
		"requires":	   ["iron_working"]
	},
	"steel_working": {
		"name":        "Steel Working",
		"storeCost":        90,
		"requires":	   ["fortification"]
	},
	"assembly_line": {
		"name":        "Assembly Line",
		"storeCost":        200,
		"requires":	   ["steel_working"]
	},
	# Arsenal
	"archery": {
		"name":        "Archery",
		"storeCost":        10,
	},
	"machinery": {
		"name":        "Machinery",
		"storeCost":        25,
		"requires":	   ["archery"]
	},
	"engineering": {
		"name":        "Engineering",
		"storeCost":        50,
		"requires":	   ["machinery"]
	},
	"chemistry": {
		"name":        "Chemistry",
		"storeCost":        90,
		"requires":	   ["engineering"]
	},
	"rifling": {
		"name":        "Rifling",
		"storeCost":        200,
		"requires":	   ["chemistry"]
	},
	# Any line's last tech
	"rocketry": {
		"name":        "Rocketry",
		"storeCost":        500,
		"requiresAny":	   ["combustion", "assembly_line", "rifling"]
	},
	# Economy
	"pottery": {
		"name":        "Pottery",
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
	"theology": {
		"name":        "Theology",
		"storeCost":        100,
		"requires":	   ["priesthood"]
	},
	"banking": {
		"name":        "Banking",
		"storeCost":        120,
		"requires":	   ["paper"],
		"additionalCards": 1
	},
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
# Workers a building can hold, if it has a "yieldPerWorker" (others hold none, unless their
# "workerSlots" says otherwise).
const MAX_WORKERS := 3
const WORKER_ID := "worker"  # the worker card placed in buildings

# How many workers building card_id can hold: its "workerSlots", else MAX_WORKERS if it has a
# yieldPerWorker, else 0.
static func worker_slots(card_id: String) -> int:
	var data: Dictionary = BUILDINGS.get(card_id, {})
	return int(data.get("workerSlots", MAX_WORKERS if not data.get("yieldPerWorker", {}).is_empty() else 0))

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
			if prerequisites(id).has(card_id):  # requiresAny too (a mine any of several lines opens)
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

# Whether card_id's techs are all researched: every one in its "requires", and at least one in
# its "requiresAny" if it has one (Rocketry: any line's last tech).
static func requirements_met(card_id: String, researched: Array) -> bool:
	var data: Dictionary = get_all().get(card_id, {})
	if not data.get("requires", []).all(func(t: String) -> bool: return researched.has(t)):
		return false
	var any: Array = data.get("requiresAny", [])
	return any.is_empty() or any.any(func(t: String) -> bool: return researched.has(t))

# A tech's tier: 1 with no prerequisites, else one more than its highest prerequisite's (any
# of a "requiresAny" counted). The tech lines' techs are tiers 1..5; Rocketry is 6.
static func tech_tier(id: String) -> int:
	var tier := 1
	for req in prerequisites(id):
		if TECHS.has(req):
			tier = maxi(tier, tech_tier(req) + 1)
	return tier

# The techs card_id needs, all of "requires" then "requiresAny".
static func prerequisites(card_id: String) -> Array:
	var data: Dictionary = get_all().get(card_id, {})
	return data.get("requires", []) + data.get("requiresAny", [])

# The unit types card_id counts as: its "type", a String or (for a unit of several kinds, e.g.
# the Horse Archer) an Array. [] for none.
static func unit_types(card_id: String) -> Array[String]:
	var out: Array[String] = []
	var t = UNITS.get(card_id, {}).get("type", "")
	if t is Array:
		out.assign(t)
	elif str(t) != "":
		out.append(str(t))
	return out

static func get_type(card_id: String) -> String:
	if UNITS.has(card_id):     return "Unit"
	if BUILDINGS.has(card_id): return "Building"
	if TECHS.has(card_id):     return "Tech"
	if WORKERS.has(card_id):   return "Worker"
	return ""
