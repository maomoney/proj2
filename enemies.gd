# Each battle's enemies: an army bought at random with the turn's gold budget (see budget),
# of at most TYPES_PER_TURN unit types. Until INTRO_TURN only clubmen come; after it new unit
# types join one by one, each from the turn FIRST_APPEARS gives it. A unit type debuting this
# turn is always one of the types; the rest are picked at random among those that have
# appeared, newer ones more likely (weight: 1 for the oldest, +1 for each type introduced after
# it). One of each type is bought first, then random ones of the types the gold left covers,
# at their shop cost; what's too little for any is unspent.

const INTRO_TURN := 5
const TYPES_PER_TURN := 2
# Enemy gold budget on turn t: BUDGET_BASE + BUDGET_PER_TURN * (t - 1) + BUDGET_QUAD * (t - 1)^2,
const BUDGET_BASE := 3.0
const BUDGET_PER_TURN := 1.5
const BUDGET_QUAD := 0.05
# Turn each unit type first appears among the enemies (from then on it may come any turn).
const FIRST_APPEARS := {
	"clubman":     1,
	"bowman":      6,
	"axeman":      14,
	"spearman":    14,
	"chariot":     10,
	"swordsman":   22,
	"horseman":    22,
	# "pikeman":     18,
	# "crossbowman": 20,
	# "ballista":    22,
	# "knight":      24,
	# "cannon":      26,
	# "musketman":   28,
	# "rifleman":    30,
	# "artillery":   32,
	# "tank":        34,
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

# This turn's unit types (at most TYPES_PER_TURN, see above), oldest first.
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
	while picked.size() < mini(TYPES_PER_TURN, pool.size()):
		var weights := PackedFloat32Array()
		for i in pool.size():
			weights.append(0.0 if pool[i] in picked else float(i + 1))
		picked.append(pool[rng.rand_weighted(weights)])
	picked.resize(mini(picked.size(), TYPES_PER_TURN))
	picked.sort_custom(func(a: String, b: String) -> bool: return FIRST_APPEARS[a] < FIRST_APPEARS[b])
	return picked

# A unit's shop cost, the price of each enemy of its type (at least 1).
static func _cost(id: String) -> int:
	return maxi(1, int(CardData.UNITS.get(id, {}).get("storeCost", 1)))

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
