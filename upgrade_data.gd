class_name UpgradeData

# Upgrades: what the six resources besides Food and Lumber buy. The resources come in two
# tracks of three, one per era (early, mid, late): Metals for strength, Transport for mobility
# and logistics.
#
# Resource upgrades: each resource has three, all permanent, each for one unit or one building
# (its "card"), one per archetype (Iron Bastion, Arsenal, Horse Lords). When a resource's
# stockpile reaches the price of its next one (PRICES, by how many of its upgrades are owned),
# its offer opens with the ones not owned yet: buy one, or Sell the price for Gold (see
# GameState.pending_offer, Town._show_upgrade_offer). They're shown as cards of their unit or
# building in an upgrade border.
#
# Track bonuses (TRACK_BONUSES): the only upgrades that reach every unit or the whole town.
# Each track has three, bought in order; the next one's offer opens once enough of the track's
# resource upgrades are owned ("needs") and the stockpiles cover its "price" (several of the
# track's resources), on top of what those upgrades cost.
#
# Effects:
#   unitBonus  the player's units of "cards" (or of "types"; all without): {"cards", "types",
#              "atk", "def", "hp", "range", "fleeingAtk", "pierce" (ignores this much of the
#              target's def), "charge", "barricade", "speedMult" (walking speed, multiplied)}
#              (see GameState.policy_unit_bonus: they count like policies')
#   patch      for a building upgrade: numbers added into its card's fields (nested dicts
#              followed), e.g. {"tower": {"damage": 2}} (see GameState.card_data)
#   any policy effect (see PolicyData), for a track bonus: "exploreDiscount", "hpOnWin",
#              "offerSize", ... ; and "rushSpeed" / "rushTime": every unit starts the battle
#              that much faster for that long (see GameState.track_rush)

const TRACKS: Dictionary = {
	"metals": {"name": "Metals", "resources": ["copper", "iron", "steel"],
		"icon": preload("res://assets/icons/metals.png")},
	"transport": {"name": "Transport", "resources": ["horse", "coal", "oil"],
		"icon": preload("res://assets/icons/transport.png")},
}

# Resource -> the price of its 1st, 2nd and 3rd upgrade.
const PRICES: Dictionary = {
	"copper": [5, 8, 12], "horse": [5, 8, 12],
	"iron": [4, 6, 9], "coal": [4, 6, 9],
	"steel": [3, 5, 8], "oil": [3, 5, 8],
}

const UPGRADES: Dictionary = {
	# Metals: Copper
	"bronze_shields": {"name": "Bronze Shields", "description": "Shieldbearer gives +2 def instead of +1",
		"resource": "copper", "card": "shieldbearer", "patch": {"givesNeighborBonus": {"def": 1}}},
	"bronze_arrowheads": {"name": "Bronze Arrowheads", "description": "Bowman +1 atk",
		"resource": "copper", "card": "bowman", "unitBonus": {"cards": ["bowman"], "atk": 1}},
	"scythed_wheels": {"name": "Scythed Wheels", "description": "Chariot Charge +3 atk",
		"resource": "copper", "card": "chariot", "unitBonus": {"cards": ["chariot"], "charge": 3}},
	# Metals: Iron
	"iron_mail": {"name": "Iron Mail", "description": "Swordsman +2 def, +10 hp",
		"resource": "iron", "card": "swordsman", "unitBonus": {"cards": ["swordsman"], "def": 2, "hp": 10}},
	"iron_bolts": {"name": "Iron Bolts", "description": "Crossbowman ignores 2 def",
		"resource": "iron", "card": "crossbowman", "unitBonus": {"cards": ["crossbowman"], "pierce": 2}},
	"stirrups": {"name": "Stirrups", "description": "Horseman +2 atk",
		"resource": "iron", "card": "horseman", "unitBonus": {"cards": ["horseman"], "atk": 2}},
	# Metals: Steel
	"steel_halberds": {"name": "Steel Halberds", "description": "Halberdier +3 atk",
		"resource": "steel", "card": "halberdier", "unitBonus": {"cards": ["halberdier"], "atk": 3}},
	"rifled_barrels": {"name": "Rifled Barrels", "description": "Rifleman +2 range",
		"resource": "steel", "card": "rifleman", "unitBonus": {"cards": ["rifleman"], "range": 2}},
	"sabres": {"name": "Sabres", "description": "Hussar +3 atk",
		"resource": "steel", "card": "hussar", "unitBonus": {"cards": ["hussar"], "atk": 3}},
	# Transport: Horses
	"draft_teams": {"name": "Draft Teams", "description": "Sapper barricades 2 more tiles",
		"resource": "horse", "card": "sapper", "unitBonus": {"cards": ["sapper"], "barricade": 2}},
	"draft_horses": {"name": "Draft Horses", "description": "Ballista moves twice as fast",
		"resource": "horse", "card": "ballista", "unitBonus": {"cards": ["ballista"], "speedMult": 2.0}},
	"remounts": {"name": "Remounts", "description": "War Wagon +50% speed, +10 hp",
		"resource": "horse", "card": "war_wagon", "unitBonus": {"cards": ["war_wagon"], "speedMult": 1.5, "hp": 10}},
	# Transport: Coal
	"braziers": {"name": "Braziers", "description": "Bastion Tower +2 damage",
		"resource": "coal", "card": "bastion_tower", "patch": {"tower": {"damage": 2}}},
	"powder_charges": {"name": "Powder Charges", "description": "Cannon +3 atk",
		"resource": "coal", "card": "cannon", "unitBonus": {"cards": ["cannon"], "atk": 3}},
	"field_forges": {"name": "Field Forges", "description": "Cavalry near War Camp +2 atk",
		"resource": "coal", "card": "war_camp", "patch": {"siteBonus": {"atk": 2}}},
	# Transport: Oil
	"hardened_bunkers": {"name": "Hardened Bunkers", "description": "Drill Yard +2 more def",
		"resource": "oil", "card": "drill_yard", "patch": {"unitBonus": {"def": 2}}},
	"motorised_artillery": {"name": "Motorised Artillery", "description": "Artillery twice as fast, +1 range",
		"resource": "oil", "card": "artillery", "unitBonus": {"cards": ["artillery"], "speedMult": 2.0, "range": 1}},
	"diesel_engines": {"name": "Diesel Engines", "description": "Tank +30% speed, +2 def",
		"resource": "oil", "card": "tank", "unitBonus": {"cards": ["tank"], "speedMult": 1.3, "def": 2}},
}

# Track -> its three bonuses, in the order they're bought: "needs" resource upgrades of the
# track owned, and "price" (resources of the track) paid on top.
const TRACK_BONUSES: Dictionary = {
	"metals": [
		{"id": "tempered_tools", "name": "Tempered Tools", "description": "All your units +1 def",
			"needs": 3, "price": {"copper": 20}, "unitBonus": {"def": 1}},
		{"id": "forged_weapons", "name": "Forged Weapons", "description": "All your units +1 atk",
			"needs": 6, "price": {"copper": 20, "iron": 15}, "unitBonus": {"atk": 1}},
		{"id": "masterwork", "name": "Masterwork", "description": "All your units +10 hp and ignore 1 def",
			"needs": 9, "price": {"iron": 20, "steel": 12}, "unitBonus": {"hp": 10, "pierce": 1}},
	],
	"transport": [
		{"id": "roads", "name": "Roads", "description": "All your units move 10% faster. Exploring costs 1 Gold less",
			"needs": 3, "price": {"horse": 20}, "unitBonus": {"speedMult": 1.1}, "exploreDiscount": 1},
		{"id": "supply_lines", "name": "Supply Lines", "description": "+1 HP after each battle won. Offers show 1 more card",
			"needs": 6, "price": {"horse": 20, "coal": 15}, "hpOnWin": 1, "offerSize": 1},
		{"id": "railways", "name": "Railways", "description": "All your units move 20% faster, 30% more for the first 3s",
			"needs": 9, "price": {"coal": 20, "oil": 12}, "unitBonus": {"speedMult": 1.2}, "rushSpeed": 1.3, "rushTime": 3.0},
	],
}

# Every resource with upgrades, track by track.
static func resources() -> Array[String]:
	var out: Array[String] = []
	for t: String in TRACKS:
		out.append_array(TRACKS[t]["resources"])
	return out

# The track resource r is in ("" if none).
static func track_of(r: String) -> String:
	for t: String in TRACKS:
		if TRACKS[t]["resources"].has(r):
			return t
	return ""

# Resource r's upgrades, in table order.
static func of_resource(r: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in UPGRADES:
		if UPGRADES[id]["resource"] == r:
			out.append(id)
	return out

# Track bonus id's entry (see TRACK_BONUSES), or {} if there's none.
static func track_bonus(id: String) -> Dictionary:
	for t: String in TRACK_BONUSES:
		for b: Dictionary in TRACK_BONUSES[t]:
			if b["id"] == id:
				return b
	return {}

# Upgrade or track bonus id's entry, or {} if it's neither.
static func get_upgrade(id: String) -> Dictionary:
	return UPGRADES.get(id, track_bonus(id))

# Whether upgrade id is for a building (patches its card) rather than a unit.
static func is_building_upgrade(id: String) -> bool:
	return CardData.BUILDINGS.has(str(UPGRADES.get(id, {}).get("card", "")))
