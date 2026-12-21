extends Node2D
class_name DamageText

# Floating damage number: rises and fades out, then frees itself. Bonus damage (e.g. high
# ground) shows after the base amount in parens: "2 (+0.6)".
# Drawn at a fixed on-screen size whatever the grid's zoom, so the pixel font stays crisp.

const FONT := preload("res://assets/desc_font.tres")
const FONT_SIZE := 16
const OUTLINE_SIZE := 4
const OUTLINE_COLOR := Color.BLACK
const DURATION := 0.8  # seconds on screen
const RISE := 12.0     # grid px risen over DURATION
const FADE_START := 0.5  # fraction of DURATION after which it fades out
const JITTER := 3.0    # max random sideways offset (grid px), so stacked hits don't overlap exactly

var _text := ""
var _color := Color.WHITE
var _t := 0.0

# pos: grid-local point the text is centered above. bonus: 0 for none.
static func create(pos: Vector2, base: float, bonus: float, color: Color) -> DamageText:
	var d := DamageText.new()
	d._color = color
	d.position = pos + Vector2(randf_range(-JITTER, JITTER), 0.0)
	d._text = _fmt(base) + (" (+%s)" % _fmt(bonus) if bonus > 0.0 else "")
	return d

# Whole numbers without a decimal point, others to one decimal.
static func _fmt(v: float) -> String:
	var r := snappedf(v, 0.1)
	return str(int(r)) if is_equal_approx(r, roundf(r)) else "%.1f" % r

func _ready() -> void:
	z_index = 2  # above health bars
	_update_scale()

func _process(delta: float) -> void:
	_t += delta
	if _t >= DURATION:
		queue_free()
		return
	position.y -= RISE / DURATION * delta
	var k := _t / DURATION
	modulate.a = 1.0 - clampf((k - FADE_START) / (1.0 - FADE_START), 0.0, 1.0)
	_update_scale()
	queue_redraw()

# Undo the parents' zoom so text is FONT_SIZE px on screen.
func _update_scale() -> void:
	var parent := get_parent() as Node2D
	if parent != null:
		scale = Vector2.ONE / parent.get_global_transform().get_scale()

func _draw() -> void:
	var w := FONT.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var pos := Vector2(-roundf(w / 2.0), 0.0)
	draw_string_outline(FONT, pos, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, OUTLINE_SIZE, OUTLINE_COLOR)
	draw_string(FONT, pos, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, _color)
