extends StatsPanel
class_name CellPanel

# The selected empty town cell's stats panel (see StatsPanel), laid out like BuildingPanel:
# its terrain as the title, the cell drawn as on the map, then the yield bonuses each building
# would get there with where they come from (or why nothing can be built there). Hidden while
# nothing is shown. A forest gets a Chop button instead (see chop_requested). A map feature
# (see FeatureData) shows over the cell, with its name and what it does, and a Harvest button
# if it's an either-or one (see harvest_requested).

signal chop_requested(cell: Vector2i)  # the Chop button: clear this forest for lumber
signal harvest_requested(cell: Vector2i)  # the Harvest button: take this feature's reward

const SPRITE_TOP := BuildingPanel.SPRITE_TOP
const SECTIONS_Y := BuildingPanel.SECTIONS_Y
const HEADING_H := BuildingPanel.HEADING_H
const LINE_H := BuildingPanel.BONUS_LINE_H  # one line of the bonus list
const SECTION_GAP := BuildingPanel.SECTION_GAP
const CHOP_ICON := preload("res://assets/icons/axe.png")
const RESOURCE_ICONS: Dictionary = preload("res://card.gd").RESOURCE_ICONS  # by card data key
const FEATURE_NAME_GAP := 4.0  # px from the feature's name line down to its description
const FEATURE_GAP := 10.0      # px from the feature's block down to the rest
const LUMBER_ICON := preload("res://assets/icons/log-icon.png")
const AMOUNT_OUTLINE_SIZE := 4
const AMOUNT_OUTLINE_COLOR := Color.BLACK
const AMOUNT_COLOR := Color.WHITE  # inside the outline, like the gold row's amounts
const CHOP_BUTTON_PAD := Vector2(3, 2)  # px around the button's axe and text
const CHOP_ICON_GAP := 3.0              # px between the axe and "Chop"
const CHOP_BUTTON_RISE := 12.0          # px from the line's baseline up to the button's top
const CHOP_DESCRIPTION := "Chop Forest for Lumber and room to build"
const CHOP_DESC_GAP := 6.0              # extra px from the description down to the button
const CHOP_BUTTON_H := 20.0
const CHOP_INFO_GAP := 4.0              # px from the button down to the info line's top
const INFO_ICON_GAP := 2.0              # px between an info line's icon and its text
const INFO_ICON_DROP := 4.0             # px the icon hangs below the info line's baseline

# The town map: the cell's terrain, and whether it can be built on.
var grid: Grid = null
var cell := Grid.NO_CELL
var _chop_rect := Rect2()  # the Chop button, where it was last drawn (empty if not)
var _harvest_rect := Rect2()  # the Harvest button, the same

# Shows empty town cell c (its terrain and bonuses depend on its neighbors).
func show_cell(c: Vector2i) -> void:
	cell = c
	visible = true
	queue_redraw()

func clear() -> void:
	cell = Grid.NO_CELL
	visible = false

# Redrawn every frame while shown: bonuses change as buildings go up, shores animate.
func _process(_delta: float) -> void:
	if visible:
		queue_redraw()

# Its terrain: water, forest, hill, or grassland.
func _title() -> String:
	if grid.has_water(cell):
		return "Water"
	if grid.has_tree(cell):
		return "Forest"
	if grid.elevation_at(cell) > 0:
		return "Hill"
	return "Grassland"

# The terrain, and each building that would get a yield bonus there with the bonus ("Farm
# +1", "Mine  +1" for all mines), then where the bonuses come from.
func _draw() -> void:
	_draw_frame()
	if grid == null or cell == Grid.NO_CELL:
		return
	_chop_rect = Rect2()
	_harvest_rect = Rect2()
	_draw_title(_title())
	var tree: Texture2D = Grid.TREE_TEX if grid.has_tree(cell) else null
	var rect := BuildingPanel.tile_rect(size)
	var y := SECTIONS_Y + grid.draw_cell_alone(self, cell, rect, tree)
	var feature := GameState.feature_at(cell)
	if feature != "":
		var tex := FeatureData.sprite(feature)
		draw_texture(tex, (rect.position + (rect.size - tex.get_size()) / 2.0).round())
		y = _draw_feature(y, feature) + FEATURE_GAP
	if grid.has_tree(cell):
		_draw_chop(y)
		return
	if not grid.can_build(cell):
		draw_string(FONT, Vector2(TEXT_X, y), "Can't build here", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM_COLOR)
		return
	var bonuses := GameState.cell_bonuses(cell)
	var totals: Dictionary = bonuses["totals"]
	if totals.is_empty():
		draw_string(FONT, Vector2(TEXT_X, y), "No yield bonuses", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM_COLOR)
		return
	draw_string(FONT, Vector2(TEXT_X, y), "Yield bonus", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM_COLOR)
	y += HEADING_H
	for row: Array in _bonus_rows(totals):
		draw_string(FONT, Vector2(TEXT_X, y), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)
		draw_string(FONT, Vector2(0.0, y), "+%d" % row[1], HORIZONTAL_ALIGNMENT_RIGHT, size.x - TEXT_X, FONT_SIZE, TEXT_COLOR)
		y += LINE_H
	var sources: Array = bonuses["sources"]
	draw_multiline_string(FONT, Vector2(TEXT_X, y + SECTION_GAP), "From " + ", ".join(sources),
		HORIZONTAL_ALIGNMENT_LEFT, size.x - 2.0 * TEXT_X, FONT_SIZE, -1, DIM_COLOR)

# A forest's chop: what chopping is for, then the "(axe) Chop" button (lit under the mouse)
# with what it gives under it ("+(log) 3").
func _draw_chop(y: float) -> void:
	y += _draw_wrapped(y, CHOP_DESCRIPTION, DIM_COLOR) + CHOP_DESC_GAP
	_chop_rect = _draw_button(y, CHOP_ICON, "Chop")
	y = _chop_rect.end.y + CHOP_INFO_GAP + LUMBER_ICON.get_height() - INFO_ICON_DROP
	_draw_chop_reward(y)

# A map feature's name and description from baseline y, then (either-or, no building on it)
# the Harvest button. Returns the baseline below them.
func _draw_feature(y: float, id: String) -> float:
	var f: Dictionary = FeatureData.FEATURES[id]
	draw_string(TITLE_FONT, Vector2(TEXT_X, y), f["name"], HORIZONTAL_ALIGNMENT_LEFT, size.x - 2.0 * TEXT_X, FONT_SIZE, TEXT_COLOR)
	y += HEADING_H + FEATURE_NAME_GAP
	y += _draw_wrapped(y, f["description"], DIM_COLOR)
	if FeatureData.is_either_or(id):
		y += CHOP_DESC_GAP
		var first: String = f["reward"].keys()[0]  # the button shows what harvesting gives
		_harvest_rect = _draw_button(y, RESOURCE_ICONS["coin" if first == "gold" else first], "Harvest")
		y = _harvest_rect.end.y + LINE_H
	return y

# Text wrapped to the panel's width from baseline y; returns its height.
func _draw_wrapped(y: float, text: String, color: Color) -> float:
	var width := size.x - 2.0 * TEXT_X
	draw_multiline_string(FONT, Vector2(TEXT_X, y), text, HORIZONTAL_ALIGNMENT_LEFT, width, FONT_SIZE, -1, color)
	return FONT.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, FONT_SIZE).y

# An "(icon) text" button on the line at baseline y, lit under the mouse; returns its rect.
func _draw_button(y: float, icon: Texture2D, text: String) -> Rect2:
	var text_w := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var w := CHOP_BUTTON_PAD.x * 2.0 + icon.get_width() + CHOP_ICON_GAP + text_w
	var rect := Rect2(Vector2(TEXT_X, y - CHOP_BUTTON_RISE), Vector2(roundf(w), CHOP_BUTTON_H))
	if rect.has_point(get_local_mouse_position()):
		draw_rect(rect, BuildingPanel.BUTTON_HOVER_COLOR)
	draw_rect(rect.grow(-0.5), TEXT_COLOR, false, 1.0)
	var icon_pos := rect.position + Vector2(CHOP_BUTTON_PAD.x, roundf((CHOP_BUTTON_H - icon.get_height()) / 2.0))
	draw_texture(icon, icon_pos)
	var baseline := rect.position.y + roundf(CHOP_BUTTON_H / 2.0) + 4.0
	draw_string(FONT, Vector2(icon_pos.x + icon.get_width() + CHOP_ICON_GAP, baseline), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)
	return rect

# "+(log) 3": the lumber clearing the forest gives at baseline y, the "+" dimmed, the log
# hanging INFO_ICON_DROP below the baseline, the amount white in a black outline.
func _draw_chop_reward(y: float) -> void:
	var text := "+"
	draw_string(FONT, Vector2(TEXT_X, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM_COLOR)
	var x := TEXT_X + FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x + INFO_ICON_GAP
	draw_texture(LUMBER_ICON, Vector2(x, y + INFO_ICON_DROP - LUMBER_ICON.get_height()))
	var pos := Vector2(x + LUMBER_ICON.get_width() + INFO_ICON_GAP, y)
	var amount := str(GameState.chop_lumber())
	draw_string_outline(FONT, pos, amount, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, AMOUNT_OUTLINE_SIZE, AMOUNT_OUTLINE_COLOR)
	draw_string(FONT, pos, amount, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, AMOUNT_COLOR)

# A click on the Chop button asks the town to start clearing the forest.
func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if _chop_rect.has_area() and _chop_rect.has_point(mb.position):
		chop_requested.emit(cell)
		accept_event()
	elif _harvest_rect.has_area() and _harvest_rect.has_point(mb.position):
		harvest_requested.emit(cell)
		accept_event()

# [label, amount] rows for bonus totals {building id: amount}. Buildings whose names end in the
# same word and get the same bonus share one row under that word (Copper/Iron/Coal Mine +1 → "Mine +1").
static func _bonus_rows(totals: Dictionary) -> Array:
	var groups := {}
	for id: String in totals:
		var key := [CardData.BUILDINGS[id].get("name", id).split(" ")[-1], totals[id]]
		groups[key] = groups.get(key, 0) + 1
	var rows := []
	var seen := {}
	for id: String in totals:
		var building_name: String = CardData.BUILDINGS[id].get("name", id)
		var key := [building_name.split(" ")[-1], totals[id]]
		if groups[key] == 1:
			rows.append([building_name, totals[id]])
		elif not seen.has(key):
			seen[key] = true
			rows.append(key)
	return rows
