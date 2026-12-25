class_name FloatText

const FLOAT_TEXT_RISE     := 40.0
const FLOAT_TEXT_T        := 0.8
const FLOAT_TEXT_SIZE     := 16
const FLOAT_ICON_SIZE     := 16.0
const LABEL_FONT          := preload("res://assets/game_font.tres")
const COIN_TEXTURE        := preload("res://assets/icons/coin.png")
const BEAKER_TEXTURE      := preload("res://assets/icons/beaker.png")
const GOLD_COLOR          := Color(0.949, 0.761, 0.051, 1)
const SCIENCE_COLOR       := Color(0.4, 0.78, 1.0, 1)

const SALE_QUANTITY_COLOR := Color.WHITE
const SALE_GAP            := 8.0  # px between the sold resource and the gold it fetched

# "- (icon) 20" / "+ (icon) 5" that rises from screen-space `pos`, fades out, then frees itself.
# `parent` should be a screen-space node (e.g. a CanvasLayer).
static func spawn(parent: Node, pos: Vector2, amount: int, is_science: bool) -> void:
	if amount == 0:
		return
	var color := SCIENCE_COLOR if is_science else GOLD_COLOR
	spawn_parts(parent, pos, [
		["-" if amount < 0 else "+", color],
		BEAKER_TEXTURE if is_science else COIN_TEXTURE,
		[str(absi(amount)), color],
	])

# "(resource icon) 3  + (coin) 6": a surplus resource sold for gold, like spawn().
static func spawn_sale(parent: Node, pos: Vector2, resource_tex: Texture2D, quantity: int, gold: int) -> void:
	spawn_parts(parent, pos, [
		resource_tex, [str(quantity), SALE_QUANTITY_COLOR], SALE_GAP,
		["+", GOLD_COLOR], COIN_TEXTURE, [str(gold), GOLD_COLOR],
	])

# Rising, fading row of parts, in order: a Texture2D is an icon, [text, color] a label, and a
# float a gap of that many px.
static func spawn_parts(parent: Node, pos: Vector2, parts: Array) -> void:
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	for part in parts:
		if part is Texture2D:
			box.add_child(_icon(part))
		elif part is Array:
			box.add_child(_label(part[0], part[1]))
		else:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(part, 0)
			box.add_child(gap)
	parent.add_child(box)
	box.size = box.get_combined_minimum_size()
	box.position = (pos - box.size / 2.0).round()
	var tw := box.create_tween().set_parallel(true)
	tw.tween_method(func(y: float) -> void: box.position.y = roundf(y),
		box.position.y, box.position.y - FLOAT_TEXT_RISE, FLOAT_TEXT_T) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(box, "modulate:a", 0.0, FLOAT_TEXT_T) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(box.queue_free)

static func _icon(tex: Texture2D) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = tex
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(FLOAT_ICON_SIZE, FLOAT_ICON_SIZE)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return icon

static func _label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", LABEL_FONT)
	label.add_theme_font_size_override("font_size", FLOAT_TEXT_SIZE)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	return label
