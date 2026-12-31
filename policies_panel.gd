extends Control
class_name PoliciesPanel

# The policies adopted this run (see PolicyData, GameState.policies), opened from its button by
# the menu (see MenuOverlay): each as a tan box with its name, era and category, and effect, in
# the policy picker's style (PolicyPicker), oldest first, over a dimmed screen. A click outside
# the boxes, or Esc, closes it.

signal closed

const DIM := Color(0, 0, 0, 0.55)
const COLUMNS := 3
const ENTRY_SIZE := Vector2(170, 0)
const GAP := 8
const TITLE_SIZE := 24
const SCREEN_MARGIN := 24      # px the list keeps from the screen's top and bottom (it scrolls past that)
const SUBTITLE_COLOR := Color(1, 1, 1, 0.7)
const ERA_COLOR := Color(0, 0, 0, 0.55)

var _col: VBoxContainer
var _scroll: ScrollContainer
var _grid: GridContainer

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = DIM
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_col = VBoxContainer.new()
	_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_col.add_theme_constant_override("separation", 12)
	center.add_child(_col)
	_col.add_child(PolicyPicker._label("Policies", TITLE_SIZE, Color.WHITE, StatsPanel.TITLE_FONT, true))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_col.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	_scroll.add_child(_grid)

# Shows the policies adopted so far.
func open() -> void:
	for child in _grid.get_children():
		child.queue_free()
	var adopted := GameState.adopted_policies()
	_grid.columns = clampi(adopted.size(), 1, COLUMNS)
	if adopted.is_empty():
		_grid.add_child(PolicyPicker._label("No policies adopted yet. One is chosen after each battle.",
			StatsPanel.FONT_SIZE, SUBTITLE_COLOR, StatsPanel.FONT, true))
	for p in adopted:
		_grid.add_child(_entry(p))
	visible = true
	_fit.call_deferred()

# Sizes the scroll area to the list, up to the screen's height less the title.
func _fit() -> void:
	var title: Control = _col.get_child(0)
	var title_h: float = title.get_combined_minimum_size().y + _col.get_theme_constant("separation")
	var room: float = size.y - 2 * SCREEN_MARGIN - title_h
	var want := _grid.get_combined_minimum_size()
	_scroll.custom_minimum_size = Vector2(want.x, minf(want.y, room))

func close() -> void:
	if visible:
		visible = false
		closed.emit()

# One policy: its name, then its era and category, then its effect.
func _entry(p: Dictionary) -> PanelContainer:
	var box := PanelContainer.new()
	box.custom_minimum_size = ENTRY_SIZE
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", PolicyPicker._style(StatsPanel.BG_COLOR, 1))
	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 4)
	box.add_child(inner)
	inner.add_child(PolicyPicker._label(p["name"], StatsPanel.TITLE_FONT_SIZE, StatsPanel.TEXT_COLOR, StatsPanel.TITLE_FONT, false))
	var pair := PolicyData.pair_of(p["id"])
	if not pair.is_empty():
		inner.add_child(PolicyPicker._label("%s %s" % [PolicyData.ERAS[int(pair["tier"]) - 1], pair["category"]],
			StatsPanel.FONT_SIZE, ERA_COLOR, StatsPanel.FONT, false))
	var desc := PolicyPicker._label(p["description"], StatsPanel.FONT_SIZE, StatsPanel.TEXT_COLOR, StatsPanel.FONT, false)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	inner.add_child(desc)
	return box

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not _scroll.get_global_rect().has_point(get_global_mouse_position()):
			close()
	accept_event()

func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
