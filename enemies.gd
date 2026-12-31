# Each battle's enemies: an army bought at random with the turn's gold budget (see budget),
# of at most types_per_turn unit types. Until INTRO_TURN only clubmen come; after it new unit
# types join one by one, each from the (battle) turn FIRST_APPEARS gives it. A unit type
# debuting this turn is always one of the types; the rest are picked at random among those that
# have appeared, newer ones more likely (weight: 1 for the oldest, +1 for each type introduced
# after it). One of each type is bought first, then random ones of the types the gold left
# covers, at their COST (what they're worth in a fight, not their shop price); what's too
# little for any is unspent. BattleGrid.spawn_enemies deploys them.

const INTRO_TURN := 5
# Unit types an army mixes: TYPES_PER_TURN, one more from MORE_TYPES_TURN on.
const TYPES_PER_TURN := 2
const MORE_TYPES_TURN := 15
# Enemy gold budget on turn t: BUDGET_BASE + BUDGET_PER_TURN * (t - 1) + BUDGET_QUAD * (t - 1)^2,
const BUDGET_BASE := 3.0
const BUDGET_PER_TURN := 1.2
const BUDGET_QUAD := 0.04
# Turn each unit type first appears among the enemies (from then on it may come any turn):
# battle turns, so each debuts in a battle. Each line's units in tech order.
const FIRST_APPEARS := {
	"clubman":      1,
	"slinger":      6,
	"bowman":       9,
	"chariot":      12,
	"axeman":       15,
	"spearman":     15,
	"war_wagon":    18,
	"warden":       18,
	"swordsman":    21,
	"horseman":     21,
	"horse_archer": 24,
	"raider":       24,
	"pikeman":      27,
	"crossbowman":  27,
	"halberdier":   30,
	"knight":       33,
	"lancer":       33,
	"ballista":     36,
}
# What each enemy unit costs out of the budget: its worth in a fight (stats and abilities),
# so strong units with a cheap shop price (Swordsmen, Knights) don't come in floods. Shop
# cost for any type not listed.
const COST := {
	"clubman": 5, "slinger": 5, "bowman": 6, "chariot": 9, "axeman": 9, "spearman": 9,
	"war_wagon": 9, "warden": 9, "swordsman": 15, "horseman": 15, "horse_archer": 12,
	"raider": 10, "pikeman": 13, "crossbowman": 13, "halberdier": 13, "knight": 28,
	"lancer": 18, "ballista": 14,
}

# The gold budget of the battle on turn turn_number: the budgets of every turn since the last
# battle (GameState.COMBAT_INTERVAL of them, this one included), so fewer battles bring the
# same enemies in all.
static func battle_budget(turn_number: int) -> int:
	var total := 0
	for t in range(maxi(1, turn_number - GameState.COMBAT_INTERVAL + 1), turn_number + 1):
		total += budget(t)
	return total

# The enemies' gold budget on turn turn_number (see BUDGET_BASE).
static func budget(turn_number: int) -> int:
	var t := float(maxi(1, turn_number) - 1)
	return floori(BUDGET_BASE + BUDGET_PER_TURN * t + BUDGET_QUAD * t * t)

# Unit type -> how many of it to spawn this turn (see above). Drawn with rng, if given (e.g. one
# seeded for the run and turn, see GameState.roll_rng), else at random.
static func get_enemies(turn_number: int, rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
	var types := _pick_types(turn_number, rng)
	var gold := battle_budget(turn_number)
	var counts := {}
	# One of each type first (the newest first, so a debut always shows), at least one unit.
	for i in range(types.size() - 1, -1, -1):
		var cost := _cost(types[i])
		if cost <= gold or counts.is_empty():
			counts[types[i]] = 1
			gold -= cost
	while true:
		var affordable := types.filter(func(id: String) -> bool: return _cost(id) <= gold)
		if affordable.is_empty():
			break
		var id: String = affordable[rng.randi() % affordable.size()]
		counts[id] = int(counts.get(id, 0)) + 1
		gold -= _cost(id)
	return counts

# How many unit types the army on turn turn_number mixes (see TYPES_PER_TURN).
static func types_per_turn(turn_number: int) -> int:
	return TYPES_PER_TURN + (1 if turn_number >= MORE_TYPES_TURN else 0)

# This turn's unit types (at most types_per_turn, see above), oldest first.
static func _pick_types(turn_number: int, rng: RandomNumberGenerator) -> Array[String]:
	if turn_number <= INTRO_TURN:
		return ["clubman"]
	# The types that have appeared by now, oldest first.
	var pool: Array[String] = []
	for id: String in FIRST_APPEARS:
		if FIRST_APPEARS[id] <= turn_number and CardData.UNITS.has(id):
			pool.append(id)
	pool.sort_custom(func(a: String, b: String) -> bool: return FIRST_APPEARS[a] < FIRST_APPEARS[b])
	var picked: Array[String] = []
	for id in pool:
		if FIRST_APPEARS[id] == turn_number:
			picked.append(id)  # debuting this turn
	var n := types_per_turn(turn_number)
	while picked.size() < mini(n, pool.size()):
		var weights := PackedFloat32Array()
		for i in pool.size():
			weights.append(0.0 if pool[i] in picked else float(i + 1))
		picked.append(pool[rng.rand_weighted(weights)])
	picked.resize(mini(picked.size(), n))
	picked.sort_custom(func(a: String, b: String) -> bool: return FIRST_APPEARS[a] < FIRST_APPEARS[b])
	return picked

# The price of each enemy of type id out of the budget: its COST, else its shop cost (at least 1).
static func _cost(id: String) -> int:
	return maxi(1, int(COST.get(id, CardData.UNITS.get(id, {}).get("storeCost", 1))))

# Palette swap applied to enemy sprites: source color -> enemy color.
const PALETTE_SWAP := {
	"5fcde4": "d95763",
	"5b6ee1": "ac3232",
}
const PALETTE_SWAP_MAX := 16
# Per-channel match tolerance (sprites are unfiltered, so exact pixels; this just absorbs rounding).
const PALETTE_SWAP_TOLERANCE := 0.01

const PALETTE_SWAP_SHADER := """
shader_type canvas_item;

const int MAX_COLORS = %d;
uniform vec4 from_colors[MAX_COLORS];
uniform vec4 to_colors[MAX_COLORS];
uniform int color_count = 0;
uniform float tolerance = %f;

void fragment() {
	vec4 c = COLOR;
	for (int i = 0; i < color_count; i++) {
		if (all(lessThan(abs(c.rgb - from_colors[i].rgb), vec3(tolerance)))) {
			c.rgb = to_colors[i].rgb;
			break;
		}
	}
	COLOR = c;
}
"""

static var _palette_material: ShaderMaterial = null

# Shared material that recolors a sprite with PALETTE_SWAP; built once.
static func palette_material() -> ShaderMaterial:
	if _palette_material != null:
		return _palette_material
	assert(PALETTE_SWAP.size() <= PALETTE_SWAP_MAX, "Too many palette swap colors")
	var shader := Shader.new()
	shader.code = PALETTE_SWAP_SHADER % [PALETTE_SWAP_MAX, PALETTE_SWAP_TOLERANCE]
	var from := PackedColorArray()
	var to := PackedColorArray()
	from.resize(PALETTE_SWAP_MAX)
	to.resize(PALETTE_SWAP_MAX)
	var i := 0
	for src in PALETTE_SWAP:
		from[i] = Color(src)
		to[i] = Color(PALETTE_SWAP[src])
		i += 1
	_palette_material = ShaderMaterial.new()
	_palette_material.shader = shader
	_palette_material.set_shader_parameter("from_colors", from)
	_palette_material.set_shader_parameter("to_colors", to)
	_palette_material.set_shader_parameter("color_count", PALETTE_SWAP.size())
	return _palette_material
