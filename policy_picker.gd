extends CanvasLayer
class_name PolicyPicker

# The choice of a policy after a battle (see PolicyData, GameState.pending_policy): the pending
# pair's two policies side by side (with its era and category) over a dimmed screen, in the stats panels' style; clicking
# one adopts it (the other is gone for the run). Lists the policies already adopted below.
# Input to the scene under it is blocked while it's open.

signal chosen(id: String)

const LAYER := 12
const DIM := Color(0, 0, 0, 0.55)
const OPTION_SIZE := Vector2(220, 110)
const OPTION_GAP := 24
const PAD := 10
const TITLE_SIZE := 24
const HOVER_BG := Color("e6cfa8")  # StatsPanel.BG_COLOR, lit
const SUBTITLE_COLOR := Color(1, 1, 1, 0.7)

# Opens the picker for PolicyData.pairs()[pair] over parent; returns it.
static func open(parent: Node, pair: int) -> PolicyPicker:
	var picker := PolicyPicker.new()
	picker.layer = LAYER
	parent.add_child(picker)
	picker._build(PolicyData.pairs()[pair])
	GameState.input_blocked = true
	return picker

func _build(pair: Dictionary) -> void:
	var dim := ColorRect.new()
	dim.color = DIM
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	center.add_child(col)
	col.add_child(_label("Choose a policy", TITLE_SIZE, Color.WHITE, StatsPanel.TITLE_FONT, true))
	# col.add_child(_label("%s %s. The other is gone for the run" % [PolicyData.ERAS[pair["tier"] - 1], pair["category"]],
		# StatsPanel.FONT_SIZE, SUBTITLE_COLOR, StatsPanel.FONT, true))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", OPTION_GAP)
	col.add_child(row)
	for p: Dictionary in pair["options"]:
		row.add_child(_option(p))
	var adopted := GameState.adopted_policies().map(func(p: Dictionary) -> String: return p["name"])
	if not adopted.is_empty():
		var list := _label("Adopted: " + ", ".join(adopted), StatsPanel.FONT_SIZE, SUBTITLE_COLOR, StatsPanel.FONT, true)
		list.autowrap_mode = TextServer.AUTOWRAP_WORD
		list.custom_minimum_size.x = OPTION_SIZE.x * 2 + OPTION_GAP
		col.add_child(list)

# One policy: its name over its description, in a tan box that lights up under the mouse.
func _option(p: Dictionary) -> PanelContainer:
	var box := PanelContainer.new()
	box.custom_minimum_size = OPTION_SIZE
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var normal := _style(StatsPanel.BG_COLOR, 1)
	var hover := _style(HOVER_BG, 2)
	box.add_theme_stylebox_override("panel", normal)
	box.mouse_entered.connect(func() -> void: box.add_theme_stylebox_override("panel", hover))
	box.mouse_exited.connect(func() -> void: box.add_theme_stylebox_override("panel", normal))
	box.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			choose(p["id"]))
	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 8)
	box.add_child(inner)
	inner.add_child(_label(p["name"], StatsPanel.TITLE_FONT_SIZE, StatsPanel.TEXT_COLOR, StatsPanel.TITLE_FONT, true))
	var desc := _label(p["description"], StatsPanel.FONT_SIZE, StatsPanel.TEXT_COLOR, StatsPanel.FONT, true)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	inner.add_child(desc)
	return box

# Adopts policy id and closes.
func choose(id: String) -> void:
	GameState.adopt_policy(id)
	GameState.input_blocked = false
	chosen.emit(id)
	queue_free()

static func _style(bg: Color, border: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = StatsPanel.BORDER_COLOR
	sb.set_border_width_all(border)
	sb.set_content_margin_all(PAD)
	return sb

static func _label(text: String, size: int, color: Color, font: Font, centered: bool) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l
