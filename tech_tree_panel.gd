extends Control
class_name TechTreePanel

# The tech tree, opened from its button by the menu (see MenuOverlay): every tech as a box in
# a column by its depth (the longest chain of prerequisites before it), lines from each
# prerequisite (any one of a "requiresAny" is enough), colored by state: researched, available (every prerequisite researched, so the
# shop can offer it), or locked. Hovering a box shows the tech's cost, what it unlocks, and
# what it requires along the bottom; otherwise the bottom shows the counts and a legend. In
# the stats panels' style (StatsPanel). Shown over a dimmed screen; a click outside the box, or
# Esc, closes it.

signal closed

const PANEL_SIZE := Vector2(620, 214)
const PAD := 12.0
const TITLE_Y := 16.0          # baseline of the title
const TREE_TOP := 28.0         # top of the tallest column
const NODE_SIZE := Vector2(64, 16)
const ROW_GAP := 10.0          # px between boxes in a column
const TEXT_DROP := 12.0        # box top to its name's baseline
const DETAIL_LINE_H := 13.0
const ELBOW_INSET := 6.0       # px before a box where lines into it turn (mid-gap between columns)
const LEGEND_SWATCH := 8.0
const DIM_SCREEN := Color(0, 0, 0, 0.45)
const SCREEN_MARGIN := 4.0     # px the panel keeps from the screen's edges (it shrinks to fit)
const RESEARCHED_FILL := Color(0.55, 0.78, 0.45)
const AVAILABLE_FILL := Color(0.97, 0.92, 0.78)
const LOCKED_FILL := Color(0, 0, 0, 0.08)
const RESEARCHED_LINE := Color(0.18, 0.42, 0.18)
const LINE_COLOR := Color(0, 0, 0, 0.3)
const HOVER_LINE := Color(0, 0, 0, 0.85)
const SCIENCE_TEX := preload("res://assets/icons/beaker.png")
const SCIENCE_COLOR := Color(0.13, 0.4, 0.65)

var _rects := {}     # tech id -> Rect2 of its box, in panel coordinates
var _researched: Array = []
var _hovered := ""
var _panel := Rect2()  # the panel on screen, in this control's coordinates (see _place)
var _scale := 1.0      # the panel's drawing scale: below 1 when the screen is too small for it

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_layout()

# Shows the tree with researched: the techs researched (ids).
func open(researched: Array) -> void:
	_researched = researched
	_hovered = ""
	visible = true
	queue_redraw()

func close() -> void:
	if visible:
		visible = false
		closed.emit()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hovered := _tech_at((get_local_mouse_position() - _panel.position) / _scale)
		if hovered != _hovered:
			_hovered = hovered
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not _panel.has_point(get_local_mouse_position()):
			close()
	accept_event()

func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()

func _tech_at(p: Vector2) -> String:
	for id: String in _rects:
		if (_rects[id] as Rect2).has_point(p):
			return id
	return ""

# Depth of each tech (0 with no prerequisites), then columns by depth, each ordered by where
# its techs' prerequisites sit (fewer crossing lines) and centered on the tallest column.
func _layout() -> void:
	var depth := {}
	for id: String in CardData.TECHS:
		_depth_of(id, depth)
	var columns: Array = []
	for id: String in CardData.TECHS:
		var d: int = depth[id]
		while columns.size() <= d:
			columns.append([])
		columns[d].append(id)
	var tallest := 0
	for col: Array in columns:
		tallest = maxi(tallest, col.size())
	var col_gap := (PANEL_SIZE.x - 2.0 * PAD - columns.size() * NODE_SIZE.x) / maxf(1.0, columns.size() - 1)
	var y_of := {}
	for i in columns.size():
		var col: Array = columns[i]
		if i > 0:
			col.sort_custom(func(a: String, b: String) -> bool: return _prereq_y(a, y_of) < _prereq_y(b, y_of))
		var top := TREE_TOP + (tallest - col.size()) * (NODE_SIZE.y + ROW_GAP) / 2.0
		for j in col.size():
			var y := top + j * (NODE_SIZE.y + ROW_GAP)
			y_of[col[j]] = y
			_rects[col[j]] = Rect2(Vector2(PAD + i * (NODE_SIZE.x + col_gap), y), NODE_SIZE)

static func _depth_of(id: String, depth: Dictionary) -> int:
	if depth.has(id):
		return depth[id]
	var d := 0
	for req: String in CardData.prerequisites(id):
		if CardData.TECHS.has(req):
			d = maxi(d, _depth_of(req, depth) + 1)
	depth[id] = d
	return d

static func _prereq_y(id: String, y_of: Dictionary) -> float:
	var reqs: Array = CardData.prerequisites(id)
	if reqs.is_empty():
		return 0.0
	var sum := 0.0
	for req: String in reqs:
		sum += float(y_of.get(req, 0.0))
	return sum / reqs.size()

func _is_researched(id: String) -> bool:
	return _researched.has(id)

func _is_available(id: String) -> bool:
	return not _is_researched(id) and CardData.requirements_met(id, _researched)

# Centers the panel on the screen (the viewport, whatever this control's size), shrunk to fit
# within SCREEN_MARGIN of its edges if it's too big.
func _place() -> void:
	var screen := get_viewport_rect().size
	var room := screen - Vector2.ONE * 2.0 * SCREEN_MARGIN
	_scale = minf(1.0, minf(room.x / PANEL_SIZE.x, room.y / PANEL_SIZE.y))
	var shown := PANEL_SIZE * _scale
	_panel = Rect2(((screen - shown) / 2.0).floor() - global_position, shown)

func _draw() -> void:
	_place()
	draw_rect(Rect2(-global_position, get_viewport_rect().size), DIM_SCREEN)
	draw_set_transform(_panel.position, 0.0, Vector2.ONE * _scale)
	var local := Rect2(Vector2.ZERO, PANEL_SIZE)
	draw_rect(local, StatsPanel.BG_COLOR)
	draw_rect(local.grow(-0.5), StatsPanel.BORDER_COLOR, false, 1.0)
	draw_string(StatsPanel.TITLE_FONT, Vector2(0, TITLE_Y), "Tech Tree", HORIZONTAL_ALIGNMENT_CENTER,
		PANEL_SIZE.x, StatsPanel.TITLE_FONT_SIZE, StatsPanel.TEXT_COLOR)
	var chain := _chain(_hovered)
	for id: String in _rects:
		for req: String in CardData.prerequisites(id):
			if _rects.has(req):
				var color := LINE_COLOR
				if chain.has(id) and chain.has(req):
					color = HOVER_LINE
				elif _is_researched(id) and _is_researched(req):
					color = RESEARCHED_LINE
				_draw_link(_rects[req], _rects[id], color)
	for id: String in _rects:
		_draw_node(id, _rects[id])
	if _hovered != "":
		_draw_detail(_hovered)
	else:
		_draw_legend()
	draw_set_transform(Vector2.ZERO)

# id and every tech it needs first, all the way back (empty for "").
func _chain(id: String) -> Dictionary:
	var out := {}
	var todo: Array = [id] if id != "" else []
	while not todo.is_empty():
		var t: String = todo.pop_back()
		if out.has(t) or not CardData.TECHS.has(t):
			continue
		out[t] = true
		todo.append_array(CardData.prerequisites(t))
	return out

# A line from prerequisite box a's right side to box b's left side: across, then down or up
# just before b's column (ELBOW_INSET), then into b. Boxes in columns between cover it.
func _draw_link(a: Rect2, b: Rect2, color: Color) -> void:
	var from := Vector2(a.end.x, a.get_center().y)
	var to := Vector2(b.position.x, b.get_center().y)
	var elbow := to.x - ELBOW_INSET
	draw_polyline(PackedVector2Array([from, Vector2(elbow, from.y), Vector2(elbow, to.y), to]), color, 1.0)

func _draw_node(id: String, r: Rect2) -> void:
	var fill := LOCKED_FILL
	var text := StatsPanel.DIM_COLOR
	if _is_researched(id):
		fill = RESEARCHED_FILL
		text = StatsPanel.TEXT_COLOR
	elif _is_available(id):
		fill = AVAILABLE_FILL
		text = StatsPanel.TEXT_COLOR
	draw_rect(r, StatsPanel.BG_COLOR)  # covers lines passing behind
	draw_rect(r, fill)
	var border := StatsPanel.BORDER_COLOR if id == _hovered or _is_available(id) else StatsPanel.DIM_COLOR
	draw_rect(r.grow(-0.5), border, false, 2.0 if id == _hovered else 1.0)
	draw_string(StatsPanel.FONT, Vector2(r.position.x, r.position.y + TEXT_DROP), str(CardData.TECHS[id]["name"]),
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x, StatsPanel.FONT_SIZE, text)

# Along the bottom: the hovered tech's name, state and cost, what it unlocks, what it needs.
func _draw_detail(id: String) -> void:
	var data: Dictionary = CardData.TECHS[id]
	var y := PANEL_SIZE.y - PAD - 2.0 * DETAIL_LINE_H
	var state := "Researched" if _is_researched(id) else ("Available" if _is_available(id) else "Locked")
	var head := "%s  (%s)" % [data["name"], state]
	draw_string(StatsPanel.FONT, Vector2(PAD, y), head, HORIZONTAL_ALIGNMENT_LEFT, -1, StatsPanel.FONT_SIZE, StatsPanel.TEXT_COLOR)
	var x := PAD + StatsPanel.FONT.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, StatsPanel.FONT_SIZE).x + 8.0
	draw_texture(SCIENCE_TEX, Vector2(x, y - 12.0))
	draw_string(StatsPanel.FONT, Vector2(x + 18.0, y), str(data.get("storeCost", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1,
		StatsPanel.FONT_SIZE, SCIENCE_COLOR)
	var desc := CardData.description(id).replace("\n", ". ")
	var tech_name := func(r: String) -> String: return str(CardData.TECHS.get(r, {}).get("name", r))
	var needs := ""
	var reqs: Array = data.get("requires", [])
	if not reqs.is_empty():
		needs = "Requires " + ", ".join(reqs.map(tech_name))
	var any: Array = data.get("requiresAny", [])
	if not any.is_empty():
		needs = "Requires any of " + ", ".join(any.map(tech_name))
	var lines := [desc if desc != "" else "Unlocks nothing new", needs]
	for i in lines.size():
		draw_string(StatsPanel.FONT, Vector2(PAD, y + (i + 1) * DETAIL_LINE_H), _fit(lines[i], PANEL_SIZE.x - 2.0 * PAD),
			HORIZONTAL_ALIGNMENT_LEFT, -1, StatsPanel.FONT_SIZE, StatsPanel.DIM_COLOR)

# text, cut short with "..." if it's wider than width.
static func _fit(text: String, width: float) -> String:
	var w := func(t: String) -> float:
		return StatsPanel.FONT.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, StatsPanel.FONT_SIZE).x
	if w.call(text) <= width:
		return text
	while text.length() > 0 and w.call(text + "...") > width:
		text = text.left(-1)
	return text + "..."

# Along the bottom: how many are researched, then a swatch and name for each state.
func _draw_legend() -> void:
	var y := PANEL_SIZE.y - PAD
	var available := 0
	for id: String in CardData.TECHS:
		if _is_available(id):
			available += 1
	var researched := CardData.TECHS.keys().filter(_is_researched).size()
	var count := "Researched %d/%d    Available %d" % [researched, CardData.TECHS.size(), available]
	draw_string(StatsPanel.FONT, Vector2(PAD, y), count, HORIZONTAL_ALIGNMENT_LEFT, -1, StatsPanel.FONT_SIZE, StatsPanel.TEXT_COLOR)
	var x := PANEL_SIZE.x - PAD
	for entry: Array in [["Locked", LOCKED_FILL], ["Available", AVAILABLE_FILL], ["Researched", RESEARCHED_FILL]]:
		var w := StatsPanel.FONT.get_string_size(entry[0], HORIZONTAL_ALIGNMENT_LEFT, -1, StatsPanel.FONT_SIZE).x
		x -= w
		draw_string(StatsPanel.FONT, Vector2(x, y), entry[0], HORIZONTAL_ALIGNMENT_LEFT, -1, StatsPanel.FONT_SIZE, StatsPanel.DIM_COLOR)
		x -= LEGEND_SWATCH + 4.0
		var swatch := Rect2(Vector2(x, y - LEGEND_SWATCH), Vector2.ONE * LEGEND_SWATCH)
		draw_rect(swatch, StatsPanel.BG_COLOR)
		draw_rect(swatch, entry[1])
		draw_rect(swatch.grow(-0.5), StatsPanel.DIM_COLOR, false, 1.0)
		x -= 12.0
