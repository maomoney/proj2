extends StatsPanel
class_name BattleCellPanel

# The selected battlefield cell's stats panel (see StatsPanel), shown when no unit is selected.
# Its map cell drawn as the town draws it (see Grid.draw_cell_alone), with the tree or the
# building and its worker slots over it, like BuildingPanel; then, for a building, its name and
# the loot an enemy can take from it (see Battle._loot_for; "Looted" once taken this battle) and
# the ground under it, or for bare ground its terrain as the title; then the ground's combat
# effects (see Battle.terrain_effects). Hidden while nothing is shown.

const LINE_H := 12.0
const SECTION_GAP := 6.0  # extra px above a section's heading
const ICON_GAP := 2.0     # px between a loot icon and its amount
const AMOUNT_OUTLINE_SIZE := 4
const AMOUNT_OUTLINE_COLOR := Color.BLACK

var grid: BattleGrid = null
var town_grid: Grid = null  # the town's terrain, for drawing the map cell (see Battlefield)
var cell := BattleGrid.NO_CELL  # the battle cell shown
var _building := ""  # the building on its map cell, or ""
var _loot := {}      # the building's loot (loot key -> amount), worked out once per cell shown

# Shows battle cell c: part of a building, or bare ground.
func show_cell(c: Vector2i) -> void:
	if visible and c == cell:
		return
	cell = c
	var m := BattleGrid.map_cell_of(c)
	var id := grid.building_at(c)
	if id != _building or not visible:
		_clear_sprite()
		if not id.is_empty():
			var data: Dictionary = CardData.BUILDINGS.get(id, {})
			_load_sprite(data, float(data.get("spriteFPS", Tile.SPRITE_FPS)))
	_building = id
	_loot = Battle._loot_for(m, id) if not id.is_empty() else {}
	visible = true
	queue_redraw()

func clear() -> void:
	cell = BattleGrid.NO_CELL
	_building = ""
	visible = false

# Redrawn every frame while shown: the sprite and shores animate, and a building may be looted.
func _process(delta: float) -> void:
	if visible:
		_advance_sprite(delta)
		queue_redraw()

func _draw() -> void:
	_draw_frame()
	if grid == null or cell == BattleGrid.NO_CELL:
		return
	var m := BattleGrid.map_cell_of(cell)
	var terrain := Battle.terrain_name(grid, cell)
	_draw_title(terrain if _building.is_empty() else str(CardData.get_all().get(_building, {}).get("name", _building)))
	var tile := BuildingPanel.tile_rect(size)
	var below := 0.0
	if town_grid != null:
		var tree: Texture2D = Grid.TREE_TEX if grid.has_tree(cell) else null  # under a Lumber Camp too
		below = town_grid.draw_cell_alone(self, m, tile, tree)
	if not _building.is_empty():
		_draw_sprite(self, BuildingPanel.SPRITE_TOP)
		Tile.draw_worker_slots(self, tile, _building, GameState.workers_at(m))
	var y := BuildingPanel.SECTIONS_Y + below
	if _building.is_empty():
		_dim("Combat", y)
	else:
		_dim("Loot", y)
		y += LINE_H
		if grid.is_looted(cell):
			_line("Looted", y)
			y += LINE_H
		elif _loot.is_empty():
			_line("Nothing to loot", y)
			y += LINE_H
		else:
			for k: String in ["gold", "science"] + Array(GameState.RESOURCES):
				if _loot.has(k):
					_loot_row(k, int(_loot[k]), y)
					y += LINE_H
		y += SECTION_GAP
		_dim(terrain, y)
	y += LINE_H
	var rows := Battle.terrain_effects(grid, cell)
	if rows.is_empty():
		_line("No combat effects", y)
	for row: Array in rows:
		draw_string(FONT, Vector2(TEXT_X, y), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)
		draw_string(FONT, Vector2(0.0, y), row[1], HORIZONTAL_ALIGNMENT_RIGHT, size.x - TEXT_X, FONT_SIZE, TEXT_COLOR)
		y += LINE_H

func _dim(s: String, y: float) -> void:
	draw_string(FONT, Vector2(TEXT_X, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM_COLOR)

func _line(s: String, y: float) -> void:
	draw_string(FONT, Vector2(TEXT_X, y), s, HORIZONTAL_ALIGNMENT_LEFT, size.x - 2.0 * TEXT_X, FONT_SIZE, TEXT_COLOR)

# Loot key k's 8px icon (its bottom on baseline y) and amount, in the key's color (see Unit.loot_color).
func _loot_row(k: String, amount: int, y: float) -> void:
	var icon: Texture2D = Unit.LOOT_ICONS.get(k, Unit.LOOT_ICONS["gold"])
	draw_texture(icon, Vector2(TEXT_X, y - icon.get_height()))
	var pos := Vector2(TEXT_X + icon.get_width() + ICON_GAP, y)
	var s := str(amount)
	draw_string_outline(FONT, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, AMOUNT_OUTLINE_SIZE, AMOUNT_OUTLINE_COLOR)
	draw_string(FONT, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Unit.loot_color(k))
