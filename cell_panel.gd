extends StatsPanel
class_name CellPanel

# The selected empty town cell's stats panel (see StatsPanel), laid out like BuildingPanel:
# its terrain as the title, the cell drawn as on the map, then the yield bonuses each building
# would get there with where they come from (or why nothing can be built there). Hidden while
# nothing is shown.

const SPRITE_TOP := BuildingPanel.SPRITE_TOP
const SECTIONS_Y := BuildingPanel.SECTIONS_Y
const HEADING_H := BuildingPanel.HEADING_H
const LINE_H := BuildingPanel.BONUS_LINE_H  # one line of the bonus list
const SECTION_GAP := BuildingPanel.SECTION_GAP

# The town map: the cell's terrain, and whether it can be built on.
var grid: Grid = null
var cell := Grid.NO_CELL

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
	_draw_title(_title())
	var tree: Texture2D = Grid.TREE_TEX if grid.has_tree(cell) else null
	var y := SECTIONS_Y + grid.draw_cell_alone(self, cell, BuildingPanel.tile_rect(size), tree)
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
