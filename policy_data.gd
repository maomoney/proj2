class_name PolicyData

# Policies: after each battle, the player adopts one policy of a pair, and the other is gone
# for the run (see GameState.pending_policy, PolicyPicker). TABLE holds one pair per category
# per tech tier (1..5), each themed on an era (ERAS). A tier's pairs unlock once the player's most advanced tech line reaches
# it (see GameState.tech_tier); a pair isn't offered again once decided. Pairs are drawn at
# random (seeded) from the unlocked, undecided ones, higher tiers more likely (see
# GameState.roll_policy_pair).
#
# Each policy is {"id", "name", "description", effects...}. Effect keys (summed over every
# policy adopted; see GameState.policy_int, policy_amounts, policy_mult):
#   unitBonus          the player's units only (see GameState.policy_unit_bonus):
#                      {"types": [...] (all units without), "atk", "def", "range", "hp",
#                      "fleeingAtk" (vs fleeing enemies, routed ones too), "forestAtk" (striking
#                      from forest), "routedAtk" (vs routed enemies), "openingAtk" (in the
#                      battle's first seconds), "holding": true (only while holding a post)}
#   speedMult          float: the player's units' walking speed, multiplied
#   offerDiscount      {resource: n}: offers of that resource need n less (see GameState.offer_threshold)
#   offerSize          int: more cards in each offer
#   yieldBonus         {"targets": [building ids, or "*" for all], "amount": n}: +n on each
#                      resource they yield, workers' too, like a terrain bonus (see
#                      GameState.terrain_bonuses)
#   shopCards          int: more cards in the shop each turn
#   freeRefreshes      int: more free shop refreshes each turn (see GameState.building_bonus)
#   exploreDiscount    int: Gold off each explore (see GameState.building_bonus)
#   chopBonus          int: more Lumber per chop
#   launchProgress     int: more launch progress each turn (see GameState.building_bonus)
#   lootFraction       float: what enemies loot from a building, multiplied (see Battle._loot_for)
#   baseYield          {"gold"/"science": n}: more each turn (see GameState.base_yield)
#   fleeingKillReward  {resource, "gold" or "science": n}: for each fleeing enemy killed, or
#                      enemy routed (paid as it's routed, not again when killed)
#   killReward         {resource, "gold" or "science": n}: for each enemy killed
#   hpLossReduction    int: HP a lost battle costs less (negative: more; see GameState.hp_loss)
#   hpOnWin            int: HP back after a won battle, up to GameState.STARTING_HP

const TIERS := 5

# Each tier's era, its name in the picker. The tech lines' tiers follow it: herding, bronze
# working, archery, pottery are Stone Age; combustion, assembly line, rifling, banking Industrial.
const ERAS: Array[String] = ["Stone Age", "Classical", "Medieval", "Renaissance", "Industrial"]

# Category -> its pairs, tier (era) 1 first.
const TABLE: Dictionary = {
	"Army": [
		# Stone Age
		[{"id": "warbands", "name": "Warbands", "description": "Food offers cost 3 less Food",
			"offerDiscount": {"food": 3}},
		{"id": "hide_armor", "name": "Hide Armor", "description": "All your units +1 def",
			"unitBonus": {"def": 1}}],
		# Classical
		[{"id": "citizen_levy", "name": "Citizen Levy", "description": "Horse, Copper offers cost 1 less",
			"offerDiscount": {"horse": 1, "copper": 1}},
		{"id": "marian_reforms", "name": "Marian Reforms", "description": "All your units +5 hp",
			"unitBonus": {"hp": 5}}],
		# Medieval
		[{"id": "feudal_levy", "name": "Feudal Levy", "description": "Offers show 1 more card",
			"offerSize": 1},
		{"id": "chivalric_orders", "name": "Chivalric Orders", "description": "All your units +1 atk",
			"unitBonus": {"atk": 1}}],
		# Renaissance
		[{"id": "mercenary_companies", "name": "Mercenary Companies", "description": "Food offers cost 3 less Food, Horse, Copper 1 less",
			"offerDiscount": {"food": 3, "horse": 1, "copper": 1}},
		{"id": "standing_army", "name": "Standing Army", "description": "All your units +1 def, +5 hp",
			"unitBonus": {"def": 1, "hp": 5}}],
		# Industrial
		[{"id": "total_war", "name": "Total War", "description": "All your units +2 atk. Lost battles cost 1 more HP",
			"unitBonus": {"atk": 2}, "hpLossReduction": -1},
		{"id": "general_staff", "name": "General Staff", "description": "All your units +2 def, +10 hp",
			"unitBonus": {"def": 2, "hp": 10}}],
	],
	"Land": [
		# Stone Age
		[{"id": "slash_and_burn", "name": "Slash and Burn", "description": "Farms +1 Food",
			"yieldBonus": {"targets": ["farm"], "amount": 1}},
		{"id": "flint_axes", "name": "Flint Axes", "description": "Lumber Camps +1 Lumber",
			"yieldBonus": {"targets": ["lumber_camp"], "amount": 1}}],
		# Classical
		[{"id": "aqueducts", "name": "Aqueducts", "description": "Farms +1 Food",
			"yieldBonus": {"targets": ["farm"], "amount": 1}},
		{"id": "state_mines", "name": "State Mines", "description": "Copper, Iron Mines +1 yield",
			"yieldBonus": {"targets": ["copper_mine", "iron_mine"], "amount": 1}}],
		# Medieval
		[{"id": "three_field_rotation", "name": "Three-Field Rotation", "description": "Farms +2 Food",
			"yieldBonus": {"targets": ["farm"], "amount": 2}},
		{"id": "royal_forests", "name": "Royal Forests", "description": "Hunter's Lodges, Pastures, Lumber Camps +1 yield",
			"yieldBonus": {"targets": ["hunters_lodge", "pasture", "lumber_camp"], "amount": 1}}],
		# Renaissance
		[{"id": "enclosure_acts", "name": "Enclosure Acts", "description": "Farms, Pastures +1 yield",
			"yieldBonus": {"targets": ["farm", "pasture"], "amount": 1}},
		{"id": "joint_stock_mines", "name": "Joint-Stock Mines", "description": "Mines, Foundries +1 yield",
			"yieldBonus": {"targets": ["copper_mine", "iron_mine", "coal_mine", "foundry"], "amount": 1}}],
		# Industrial
		[{"id": "mechanized_farming", "name": "Mechanized Farming", "description": "Farms, Pastures +2 yield",
			"yieldBonus": {"targets": ["farm", "pasture"], "amount": 2}},
		{"id": "coal_and_steel", "name": "Coal and Steel", "description": "Mines, Foundries +2 yield",
			"yieldBonus": {"targets": ["copper_mine", "iron_mine", "coal_mine", "foundry"], "amount": 2}}],
	],
	"Trade": [
		# Stone Age
		[{"id": "barter", "name": "Barter", "description": "+1 card in the shop",
			"shopCards": 1},
		{"id": "gift_exchange", "name": "Gift Exchange", "description": "+1 free shop refresh per turn",
			"freeRefreshes": 1}],
		# Classical
		[{"id": "caravans", "name": "Caravans", "description": "Offers show 1 more card",
			"offerSize": 1},
		{"id": "agora", "name": "Agora", "description": "+1 free shop refresh per turn",
			"freeRefreshes": 1}],
		# Medieval
		[{"id": "trade_fairs", "name": "Trade Fairs", "description": "+1 card in the shop",
			"shopCards": 1},
		{"id": "guild_charters", "name": "Guild Charters", "description": "+2 free shop refreshes per turn",
			"freeRefreshes": 2}],
		# Renaissance
		[{"id": "merchant_republics", "name": "Merchant Republics", "description": "+1 card in the shop, +1 free refresh",
			"shopCards": 1, "freeRefreshes": 1},
		{"id": "spice_trade", "name": "Spice Trade", "description": "Offers show 1 more card, +1 free refresh",
			"offerSize": 1, "freeRefreshes": 1}],
		# Industrial
		[{"id": "free_trade", "name": "Free Trade", "description": "+2 cards in the shop",
			"shopCards": 2},
		{"id": "stock_exchange", "name": "Stock Exchange", "description": "+3 free shop refreshes per turn",
			"freeRefreshes": 3}],
	],
	"Defense": [
		# Stone Age
		[{"id": "buried_stores", "name": "Buried Stores", "description": "Enemies loot half as much",
			"lootFraction": 0.5},
		{"id": "ambushers", "name": "Ambushers", "description": "Your units +2 atk in the first 5s of battle",
			"unitBonus": {"openingAtk": 2}}],
		# Classical
		[{"id": "vigiles", "name": "Vigiles", "description": "Your units +1 def while holding",
			"unitBonus": {"def": 1, "holding": true}},
		{"id": "walled_granaries", "name": "Walled Granaries", "description": "Enemies loot a quarter less",
			"lootFraction": 0.75}],
		# Medieval
		[{"id": "castles", "name": "Castles", "description": "Lost battles cost 2 less HP",
			"hpLossReduction": 2},
		{"id": "pursuit", "name": "Pursuit", "description": "Your units +2 atk vs routed enemies",
			"unitBonus": {"routedAtk": 2}}],
		# Renaissance
		[{"id": "star_forts", "name": "Star Forts", "description": "Enemies loot half as much",
			"lootFraction": 0.5},
		{"id": "dragoon_patrols", "name": "Dragoon Patrols", "description": "Your units +2 atk vs fleeing and routed enemies",
			"unitBonus": {"fleeingAtk": 2}}],
		# Industrial
		[{"id": "trench_lines", "name": "Trench Lines", "description": "Lost battles cost 4 less HP",
			"hpLossReduction": 4},
		{"id": "steel_vaults", "name": "Steel Vaults", "description": "Enemies loot three quarters less",
			"lootFraction": 0.25}],
	],
	"Doctrine": [
		# Stone Age
		[{"id": "horse_tamers", "name": "Horse Tamers", "description": "Your cavalry +1 atk, +1 def",
			"unitBonus": {"types": ["cavalry"], "atk": 1, "def": 1}},
		{"id": "spear_brothers", "name": "Bigger Stick", "description": "Your melee units +1 atk, +1 def",
			"unitBonus": {"types": ["melee"], "atk": 1, "def": 1}}],
		# Classical
		[{"id": "companion_cavalry", "name": "Companion Cavalry", "description": "Your cavalry +2 atk",
			"unitBonus": {"types": ["cavalry"], "atk": 2}},
		{"id": "phalanx", "name": "Phalanx", "description": "Your melee units +3 def while holding",
			"unitBonus": {"types": ["melee"], "def": 3, "holding": true}}],
		# Medieval
		[{"id": "knights", "name": "Knights", "description": "Your cavalry +1 def, +10 hp",
			"unitBonus": {"types": ["cavalry"], "def": 1, "hp": 10}},
		{"id": "men_at_arms", "name": "Men-at-Arms", "description": "Your melee units +2 def",
			"unitBonus": {"types": ["melee"], "def": 2}}],
		# Renaissance
		[{"id": "cuirassiers", "name": "Cuirassiers", "description": "Your cavalry +2 atk, +1 def",
			"unitBonus": {"types": ["cavalry"], "atk": 2, "def": 1}},
		{"id": "pike_and_shot", "name": "Pike and Shot", "description": "Your melee units +2 atk, +1 def",
			"unitBonus": {"types": ["melee"], "atk": 2, "def": 1}}],
		# Industrial
		[{"id": "mechanized_cavalry", "name": "Mechanized Cavalry", "description": "Your cavalry +3 atk, +2 def",
			"unitBonus": {"types": ["cavalry"], "atk": 3, "def": 2}},
		{"id": "bayonet_charges", "name": "Bayonet Charges", "description": "Your melee units +3 atk, +2 def",
			"unitBonus": {"types": ["melee"], "atk": 3, "def": 2}}],
	],
	"Archery": [
		# Stone Age
		[{"id": "flint_points", "name": "Flint Points", "description": "Your ranged units +1 atk",
			"unitBonus": {"types": ["ranged"], "atk": 1}},
		{"id": "stalkers", "name": "Stalkers", "description": "Your ranged units +2 atk from forest",
			"unitBonus": {"types": ["ranged"], "forestAtk": 2}}],
		# Classical
		[{"id": "composite_bows", "name": "Composite Bows", "description": "Your ranged units +1 range",
			"unitBonus": {"types": ["ranged"], "range": 1}},
		{"id": "auxiliaries", "name": "Auxiliaries", "description": "Your ranged units +1 def, +5 hp",
			"unitBonus": {"types": ["ranged"], "def": 1, "hp": 5}}],
		# Medieval
		[{"id": "longbowmen", "name": "Longbowmen", "description": "Your ranged units +1 atk, +1 range",
			"unitBonus": {"types": ["ranged"], "atk": 1, "range": 1}},
		{"id": "crossbowmen", "name": "Crossbowmen", "description": "Your ranged units +2 atk",
			"unitBonus": {"types": ["ranged"], "atk": 2}}],
		# Renaissance
		[{"id": "arquebusiers", "name": "Arquebusiers", "description": "Your gunpowder units +2 atk",
			"unitBonus": {"types": ["gunpowder"], "atk": 2}},
		{"id": "skirmish_lines", "name": "Skirmish Lines", "description": "Your ranged units +1 range, +5 hp",
			"unitBonus": {"types": ["ranged"], "range": 1, "hp": 5}}],
		# Industrial
		[{"id": "rolling_barrage", "name": "Rolling Barrage", "description": "Your gunpowder units +2 range",
			"unitBonus": {"types": ["gunpowder"], "range": 2}},
		{"id": "rapid_fire", "name": "Rapid Fire", "description": "Your ranged units +3 atk",
			"unitBonus": {"types": ["ranged"], "atk": 3}}],
	],
	"Revenue": [
		# Stone Age
		[{"id": "shamans", "name": "Shamans", "description": "+3 Science per turn",
			"baseYield": {"science": 3}},
		{"id": "chieftains_hoard", "name": "Chieftain's Hoard", "description": "+3 Gold per turn",
			"baseYield": {"gold": 3}}],
		# Classical
		[{"id": "academies", "name": "Academies", "description": "+5 Science per turn",
			"baseYield": {"science": 5}},
		{"id": "census", "name": "Census", "description": "+5 Gold per turn",
			"baseYield": {"gold": 5}}],
		# Medieval
		[{"id": "monastic_schools", "name": "Monastic Schools", "description": "Libraries, Universities +3 Science",
			"yieldBonus": {"targets": ["library", "university"], "amount": 3}},
		{"id": "minting_rights", "name": "Minting Rights", "description": "+7 Gold per turn",
			"baseYield": {"gold": 7}}],
		# Renaissance
		[{"id": "scientific_method", "name": "Scientific Method", "description": "+10 Science per turn",
			"baseYield": {"science": 10}},
		{"id": "merchant_banking", "name": "Merchant Banking", "description": "Banks +5 Gold",
			"yieldBonus": {"targets": ["bank"], "amount": 5}}],
		# Industrial
		[{"id": "rocket_society", "name": "Rocket Society", "description": "+1 Launch progress per turn",
			"launchProgress": 1},
		{"id": "industrial_capital", "name": "Industrial Capital", "description": "+15 Gold per turn",
			"baseYield": {"gold": 15}}],
	],
	"Expansion": [
		# Stone Age
		[{"id": "nomad_scouts", "name": "Nomad Scouts", "description": "Exploring costs 1 less Gold",
			"exploreDiscount": 1},
		{"id": "clearing_fires", "name": "Clearing Fires", "description": "Chopping gives 2 more Lumber",
			"chopBonus": 2}],
		# Classical
		[{"id": "paved_roads", "name": "Paved Roads", "description": "Your units move 10% faster",
			"speedMult": 1.1},
		{"id": "colonies", "name": "Colonies", "description": "Lumber offers cost 3 less Lumber",
			"offerDiscount": {"lumber": 3}}],
		# Medieval
		[{"id": "assarting", "name": "Assarting", "description": "Chopping gives 2 more Lumber, Lumber offers 2 less",
			"chopBonus": 2, "offerDiscount": {"lumber": 2}},
		{"id": "mining_charters", "name": "Mining Charters", "description": "Iron, Coal Mines +1 yield",
			"yieldBonus": {"targets": ["iron_mine", "coal_mine"], "amount": 1}}],
		# Renaissance
		[{"id": "cartography", "name": "Cartography", "description": "Exploring costs 2 less Gold",
			"exploreDiscount": 2},
		{"id": "new_world_timber", "name": "New World Timber", "description": "Lumber Camps +2 Lumber",
			"yieldBonus": {"targets": ["lumber_camp"], "amount": 2}}],
		# Industrial
		[{"id": "railways", "name": "Railways", "description": "Your units move 25% faster",
			"speedMult": 1.25},
		{"id": "factory_system", "name": "Factory System", "description": "Every building +1 yield",
			"yieldBonus": {"targets": ["*"], "amount": 1}}],
	],
	"Spoils": [
		# Stone Age
		[{"id": "run_them_down", "name": "Run Them Down", "description": "+2 Food per enemy routed, or killed fleeing",
			"fleeingKillReward": {"food": 2}},
		{"id": "raiding_parties", "name": "Raiding Parties", "description": "+1 Gold per enemy killed",
			"killReward": {"gold": 1}}],
		# Classical
		[{"id": "ransom", "name": "Ransom", "description": "+3 Gold per enemy routed, or killed fleeing",
			"fleeingKillReward": {"gold": 3}},
		{"id": "requisition", "name": "Requisition", "description": "+1 Food per enemy killed",
			"killReward": {"food": 1}}],
		# Medieval
		[{"id": "plunder", "name": "Plunder", "description": "+2 Gold per enemy killed",
			"killReward": {"gold": 2}},
		{"id": "relics", "name": "Relics", "description": "+1 Science per enemy killed",
			"killReward": {"science": 1}}],
		# Renaissance
		[{"id": "privateers", "name": "Privateers", "description": "+3 Gold per enemy killed",
			"killReward": {"gold": 3}},
		{"id": "captured_supplies", "name": "Captured Supplies", "description": "+1 Food, +1 Lumber per enemy killed",
			"killReward": {"food": 1, "lumber": 1}}],
		# Industrial
		[{"id": "reparations", "name": "Reparations", "description": "+5 Gold per enemy killed",
			"killReward": {"gold": 5}},
		{"id": "captured_patents", "name": "Captured Patents", "description": "+3 Science per enemy killed",
			"killReward": {"science": 3}}],
	],
	"Campaign": [
		# Stone Age
		[{"id": "long_hunts", "name": "Long Hunts", "description": "Your units move 25% faster",
			"speedMult": 1.25},
		{"id": "cave_refuges", "name": "Cave Refuges", "description": "Lost battles cost 2 less HP",
			"hpLossReduction": 2}],
		# Classical
		[{"id": "triumphs", "name": "Triumphs", "description": "+1 HP after each won battle",
			"hpOnWin": 1},
		{"id": "eagle_standards", "name": "Eagle Standards", "description": "Your units +1 atk while holding",
			"unitBonus": {"atk": 1, "holding": true}}],
		# Medieval
		[{"id": "hospitallers", "name": "Hospitallers", "description": "All your units +5 hp",
			"unitBonus": {"hp": 5}},
		{"id": "chevauchee", "name": "Chevauchée", "description": "Your units move 25% faster",
			"speedMult": 1.25}],
		# Renaissance
		[{"id": "field_surgeons", "name": "Field Surgeons", "description": "All your units +10 hp",
			"unitBonus": {"hp": 10}},
		{"id": "supply_trains", "name": "Supply Trains", "description": "Your units move 10% faster, +1 def while holding",
			"speedMult": 1.1, "unitBonus": {"def": 1, "holding": true}}],
		# Industrial
		[{"id": "mobilization", "name": "Mobilization", "description": "Your units move 50% faster, +1 atk",
			"speedMult": 1.5, "unitBonus": {"atk": 1}},
		{"id": "field_ambulances", "name": "Field Ambulances", "description": "+2 HP after each won battle",
			"hpOnWin": 2}],
	],
}

# Every pair, as {"category", "tier", "options": [policy, policy]}, in TABLE order (category,
# then tier): an index into it names a pair (GameState.pending_policy).
static var _pairs: Array = []

static func pairs() -> Array:
	if _pairs.is_empty():
		for category: String in TABLE:
			var tiers: Array = TABLE[category]
			for i in tiers.size():
				_pairs.append({"category": category, "tier": i + 1, "options": tiers[i]})
	return _pairs

# The pair (see pairs) holding policy id, or {} if there's none.
static func pair_of(id: String) -> Dictionary:
	for pair: Dictionary in pairs():
		for p: Dictionary in pair["options"]:
			if p["id"] == id:
				return pair
	return {}

# The policy with id, or {} if there's none.
static func get_policy(id: String) -> Dictionary:
	for pair: Dictionary in pairs():
		for p: Dictionary in pair["options"]:
			if p["id"] == id:
				return p
	return {}
