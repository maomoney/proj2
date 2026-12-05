class_name FloatText

const FLOAT_TEXT_RISE     := 40.0
const FLOAT_TEXT_T        := 0.8
const FLOAT_TEXT_SIZE     := 10
const FLOAT_ICON_SIZE     := 20.0
const LABEL_FONT          := preload("res://assets/game_font.tres")
const COIN_TEXTURE        := preload("res://assets/icons/coin.png")
const BEAKER_TEXTURE      := preload("res://assets/icons/beaker.png")
const GOLD_COLOR          := Color(0.949, 0.761, 0.051, 1)
const SCIENCE_COLOR       := Color(0.4, 0.78, 1.0, 1)

# "- (icon) 20" / "+ (icon) 5" that rises from screen-space `pos`, fades out, then frees itself.
# `parent` should be a screen-space node (e.g. a CanvasLayer).
static func spawn(parent: Node, pos: Vector2, amount: int, is_science: bool) -> void:
	if amount == 0:
		return
	var color := SCIENCE_COLOR if is_science else GOLD_COLOR
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_label("-" if amount < 0 else "+", color))
	var icon := TextureRect.new()
	icon.texture = BEAKER_TEXTURE if is_science else COIN_TEXTURE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(FLOAT_ICON_SIZE, FLOAT_ICON_SIZE)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	box.add_child(icon)
	box.add_child(_label(str(absi(amount)), color))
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

static func _label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", LABEL_FONT)
	label.add_theme_font_size_override("font_size", FLOAT_TEXT_SIZE)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	return label
