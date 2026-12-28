extends Node2D
class_name DamageText

# Floating damage number: rises and fades out, then frees itself. Shows the total dealt,
# then how much terrain added (high ground) or took off (forest) in parens: "3 (+1)",
# "1 (-1)".
# Drawn at a fixed on-screen size whatever the grid's zoom, so the pixel font stays crisp.

const FONT := preload("res://assets/desc_font.tres")
const FONT_SIZE := 16
const OUTLINE_SIZE := 4
const OUTLINE_COLOR := Color.BLACK
const DURATION := 0.8  # seconds on screen
const RISE := 12.0     # grid px risen over DURATION
const FADE_START := 0.5  # fraction of DURATION after which it fades out
const JITTER := 3.0    # max random sideways offset (grid px), so stacked hits don't overlap exactly

# Loot taken or returned in combat (create_loot): "- (coin) 4" / "+ (coin) 4". GOLD_ICON for a key
# without an icon.
const GOLD_ICON := preload("res://assets/icons/coin8.png")
const ICON_GAP := 1.0  # screen px on each side of the coin

var _text := ""
var _color := Color.WHITE
var _sign := ""  # with an icon (create_loot): drawn before it, _text after it
var _icon: Texture2D = null
var _t := 0.0

# pos: grid-local point the text is centered above. modifier: total minus the base damage,
# 0 for none.
static func create(pos: Vector2, total: float, modifier: float, color: Color) -> DamageText:
	var d := DamageText.new()
	d._color = color
	d.position = pos + Vector2(randf_range(-JITTER, JITTER), 0.0)
	d._text = _fmt(total)
	var m := snappedf(modifier, 0.1)
	if m > 0.0:
		d._text += " (+%s)" % _fmt(m)
	elif m < 0.0:
		d._text += " (-%s)" % _fmt(-m)
	return d

# Loot key k (gold, science or a resource, see Unit.LOOT_ICONS) taken (amount < 0) or given back
# (amount > 0) by looting enemies: "- (icon) 4" in the key's color. pos: grid-local point the
# text is centered above.
static func create_loot(pos: Vector2, k: String, amount: int) -> DamageText:
	var d := DamageText.new()
	d._color = Unit.loot_color(k)
	d.position = pos
	d._sign = "-" if amount < 0 else "+"
	d._icon = Unit.LOOT_ICONS.get(k, GOLD_ICON)
	d._text = str(absi(amount))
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
	if _icon == null:
		_draw_text(Vector2(-roundf(w / 2.0), 0.0), _text)
		return
	# Sign, coin, amount: the coin's bottom on the baseline.
	var sign_w := FONT.get_string_size(_sign, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var icon := Vector2(_icon.get_size())
	var x := -roundf((sign_w + ICON_GAP + icon.x + ICON_GAP + w) / 2.0)
	_draw_text(Vector2(x, 0.0), _sign)
	x += sign_w + ICON_GAP
	draw_texture(_icon, Vector2(x, -icon.y))
	_draw_text(Vector2(x + icon.x + ICON_GAP, 0.0), _text)

func _draw_text(pos: Vector2, s: String) -> void:
	draw_string_outline(FONT, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, OUTLINE_SIZE, OUTLINE_COLOR)
	draw_string(FONT, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, _color)
