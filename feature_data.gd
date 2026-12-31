class_name FeatureData

# Map features: special town cells scattered on a new map (see GameState.generate_features),
# drawn over the ground (see Grid.set_features). Three kinds, by which effects they have:
#   one-time   "reward" only: claimed the moment the cell is explored, then gone
#   combo      "yieldBonus" only: a building of its "targets" standing on the cell yields
#              "amount" more on each resource (and each worker's), like a terrain bonus (see
#              GameState.terrain_bonuses); it stays for good
#   either-or  both: Harvest it (cell panel) for the reward, and it's gone; or put one of its
#              targets on it for the lasting bonus (and no more harvesting while it stands)
#
# Each is {"name", "description", "sprite", "spawn", "count", effects}. "spawn" is the kind of
# cell it's placed on: "any" (dry ground, no tree), "hill", or "water" (beside water, see
# GameState.cell_is). "count" is how many each map gets, between SPAWN_MIN_DIST and
# SPAWN_MAX_DIST cells (Chebyshev) from the center, so they turn up as the town explores.
# "reward" is {resource, "gold" or "science": n}.

const SPAWN_MIN_DIST := 2
const SPAWN_MAX_DIST := 10
const SPRITE_DIR := "res://assets/map/features/"

const FEATURES: Dictionary = {
	# One-time
	"ruins": {"name": "Ruins", "description": "Explore to loot: +10 Gold",
		"spawn": "any", "count": 3, "reward": {"gold": 10}},
	"standing_stones": {"name": "Standing Stones", "description": "Explore to study: +10 Science",
		"spawn": "any", "count": 3, "reward": {"science": 10}},
	"supply_cache": {"name": "Supply Cache", "description": "Explore to claim: +5 Food, +5 Lumber",
		"spawn": "any", "count": 3, "reward": {"food": 5, "lumber": 5}},
	# Combo
	"fertile_soil": {"name": "Fertile Soil", "description": "A Farm here +2 Food",
		"spawn": "water", "count": 3, "yieldBonus": {"targets": ["farm"], "amount": 2}},
	"rich_seam": {"name": "Rich Seam", "description": "A Mine here +2 yield",
		"spawn": "hill", "count": 3, "yieldBonus": {"targets": ["copper_mine", "iron_mine", "coal_mine"], "amount": 2}},
	"oil_seep": {"name": "Oil Seep", "description": "A Pumpjack here +3 Oil",
		"spawn": "any", "count": 2, "yieldBonus": {"targets": ["pumpjack"], "amount": 3}},
	# Either-or
	"wild_horses": {"name": "Wild Horses", "description": "Harvest for +5 Horses, or a Pasture here +2 Horses",
		"spawn": "any", "count": 3, "reward": {"horse": 5}, "yieldBonus": {"targets": ["pasture"], "amount": 2}},
	"copper_outcrop": {"name": "Copper Outcrop", "description": "Harvest for +5 Copper, or a Copper Mine here +2 Copper",
		"spawn": "hill", "count": 3, "reward": {"copper": 5}, "yieldBonus": {"targets": ["copper_mine"], "amount": 2}},
	"old_archive": {"name": "Old Archive", "description": "Harvest for +15 Science, or a Library or University here +4 Science",
		"spawn": "any", "count": 2, "reward": {"science": 15}, "yieldBonus": {"targets": ["library", "university"], "amount": 4}},
}

static func sprite(id: String) -> Texture2D:
	return load(SPRITE_DIR + id + ".png")

# Claimed on exploring (a reward, no lasting bonus).
static func is_one_time(id: String) -> bool:
	var f: Dictionary = FEATURES.get(id, {})
	return f.has("reward") and not f.has("yieldBonus")

# Harvestable from the cell panel (a reward, and a lasting bonus it gives up).
static func is_either_or(id: String) -> bool:
	var f: Dictionary = FEATURES.get(id, {})
	return f.has("reward") and f.has("yieldBonus")
