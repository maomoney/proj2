static func get_enemies(turn_number: int) -> Dictionary:
	return {"clubman": turn_number}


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
