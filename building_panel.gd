extends Control
class_name BuildingPanel

# The selected town cell, pinned to the left edge of the screen like UnitPanel. A building
# (show_building): its name, animated sprite, its yield with each bonus it gets (from neighbors
# and terrain), the bonuses it gives its neighbors, its upkeep, and its description. An empty
# cell (show_cell): its terrain, and the yield bonuses each building would get there. Lives on
# a CanvasLayer, so it doesn't follow the map's zoom or pan. Hidden while nothing is shown.

const PANEL_SIZE := UnitPanel.PANEL_SIZE
const MARGIN_LEFT := UnitPanel.MARGIN_LEFT
const BG_COLOR := UnitPanel.BG_COLOR
const BORDER_COLOR := UnitPanel.BORDER_COLOR
const TEXT_COLOR := UnitPanel.TEXT_COLOR
const DIM_COLOR := Color(0.0, 0.0, 0.0, 0.55)  # section headings, bonus sources
const FONT := UnitPanel.FONT
const FONT_SIZE := UnitPanel.FONT_SIZE
const NAME_Y := UnitPanel.NAME_Y   # baseline of the building's name
const SPRITE_TOP := 18.0           # top of the sprite frame (drawn 1:1, centered across)
const SPRITE_H := 64.0
const SECTIONS_Y := 92.0           # baseline of the first section heading
const HEADING_H := 12.0            # heading baseline to the top of its first line
const LINE_H := 16.0               # one icon line
const BONUS_LINE_H := 10.0         # one text line (bonus sources, buildings in a cell's list)
const SECTION_GAP := 4.0
const ICON_SIZE := Vector2(16, 16)
const ICON_X := 10.0
const VALUE_X := 30.0
const TEXT_X := 8.0                # description's left edge (it wraps at the right margin)
const RESOURCE_ICONS: Dictionary = preload("res://card.gd").UPKEEP_ICONS  # by card data key

var card_id := ""  # the building shown, or "" for an empty cell (or nothing)
var cell := Vector2i.ZERO
# An empty cell shown: its terrain name, ground and tree textures (tree null if none), and
# whether it can be built on.
var _cell_title := ""
var _cell_ground: Texture2D = null
var _cell_tree: Texture2D = null
var _cell_buildable := false

var _tex: Texture2D = null
var _frame_size := Vector2i.ZERO
var _frames := 1
var _frame := 0
var _fps := Tile.SPRITE_FPS
var _accum := 0.0

func _ready() -> void:
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = MARGIN_LEFT
	offset_right = MARGIN_LEFT + PANEL_SIZE.x
	offset_top = -PANEL_SIZE.y / 2.0
	offset_bottom = PANEL_SIZE.y / 2.0
	visible = false

# Shows building card_id standing on town cell `cell` (its yields depend on its neighbors).
func show_building(p_card_id: String, p_cell: Vector2i) -> void:
	if p_card_id == card_id and p_cell == cell and visible:
		return
	card_id = p_card_id
	cell = p_cell
	visible = true
	_load_sprite()
	queue_redraw()

# Shows empty town cell `cell`: titled `title` (e.g. "Hill"), drawn as `ground` with `tree`
# over it (null for none), listing the yield bonuses buildings would get there if `buildable`.
func show_cell(p_cell: Vector2i, title: String, ground: Texture2D, tree: Texture2D, buildable: bool) -> void:
	card_id = ""
	cell = p_cell
	_cell_title = title
	_cell_ground = ground
	_cell_tree = tree
	_cell_buildable = buildable
	_tex = null
	visible = true
	queue_redraw()

func clear() -> void:
	card_id = ""
	_cell_title = ""
	visible = false

# Whether the mouse is over the panel while it's shown.
func has_mouse() -> bool:
	return visible and get_global_rect().has_point(get_viewport().get_mouse_position())

func _load_sprite() -> void:
	_tex = null
	_frames = 1
	_frame = 0
	_accum = 0.0
	var data: Dictionary = CardData.BUILDINGS.get(card_id, {})
	var path: String = data.get("sprite", "")
	if path.is_empty():
		return
	_tex = load(path if path.begins_with("res://") else "res://" + path)
	if _tex == null:
		return
	_frame_size = CardData.sprite_res(data)
	@warning_ignore("integer_division")  # whole frames only
	_frames = maxi(1, _tex.get_width() / _frame_size.x)
	_fps = float(data.get("spriteFPS", Tile.SPRITE_FPS))

# Redrawn every frame while shown: the sprite animates, and yields change as buildings go up.
func _process(delta: float) -> void:
	if not visible:
		return
	_accum += delta
	var advance := int(_accum * _fps)
	if advance > 0:
		_accum -= float(advance) / _fps
		_frame = (_frame + advance) % _frames
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG_COLOR)
	draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), BORDER_COLOR, false, 1.0)
	if card_id.is_empty():
		if not _cell_title.is_empty():
			_draw_cell()
		return
	var data: Dictionary = CardData.BUILDINGS.get(card_id, {})
	var name_str := str(data.get("name", card_id)).to_upper()
	draw_string(FONT, Vector2(0.0, NAME_Y), name_str, HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, TEXT_COLOR)
	if _tex != null:
		var src := Rect2(_frame * _frame_size.x, 0, _frame_size.x, _frame_size.y)
		var pos := Vector2(roundf((size.x - _frame_size.x) / 2.0), SPRITE_TOP)
		draw_texture_rect_region(_tex, Rect2(pos, Vector2(_frame_size)), src)
	var yields := GameState.building_yields(cell)
	var y := SECTIONS_Y
	# Own yield with all bonuses, then a line per bonus source: "+1 Hill".
	var own: Dictionary = yields["own"]
	var received: Dictionary = yields["received"]
	if not own.is_empty():
		var lines := []
		for k: String in own:
			lines.append([k, "+%d" % (own[k] + received.get(k, 0))])
		y = _draw_section("Yield", lines, y)
		var bonuses: Dictionary = yields["bonuses"]
		if not bonuses.is_empty():
			y -= SECTION_GAP + 4.0  # tuck the sources under their yield
			for source: String in bonuses:
				var amounts: Dictionary = bonuses[source]
				draw_string(FONT, Vector2(VALUE_X, y), "+%d %s" % [amounts.values()[0], source],
					HORIZONTAL_ALIGNMENT_LEFT, size.x - VALUE_X - 2.0, FONT_SIZE, DIM_COLOR)
				y += BONUS_LINE_H
			y += SECTION_GAP + 4.0
	var given: Dictionary = yields["given"]
	if not given.is_empty():
		var lines := []
		for k: String in given:
			lines.append([k, "+%d" % given[k]])
		y = _draw_section("Adjacent bonus", lines, y)
	var upkeep: Dictionary = data.get("upkeep", {})
	if not upkeep.is_empty():
		var lines := []
		for k: String in upkeep:
			lines.append([k, "-%d" % int(upkeep[k])])
		y = _draw_section("Upkeep", lines, y)
	var desc := str(data.get("description", ""))
	if not desc.is_empty():
		draw_multiline_string(FONT, Vector2(TEXT_X, y), desc, HORIZONTAL_ALIGNMENT_LEFT,
			size.x - 2.0 * TEXT_X, FONT_SIZE, -1, TEXT_COLOR)

# An empty cell: its terrain, and each building that would get a yield bonus there with the
# bonus ("Farm  +1"), then where the bonuses come from.
func _draw_cell() -> void:
	draw_string(FONT, Vector2(0.0, NAME_Y), _cell_title.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, TEXT_COLOR)
	var pos := Vector2(roundf((size.x - SPRITE_H) / 2.0), SPRITE_TOP)
	if _cell_ground != null:
		draw_texture_rect(_cell_ground, Rect2(pos, Vector2(SPRITE_H, SPRITE_H)), false)
	if _cell_tree != null:
		draw_texture_rect(_cell_tree, Rect2(pos, Vector2(SPRITE_H, SPRITE_H)), false)
	var y := SECTIONS_Y
	if not _cell_buildable:
		draw_string(FONT, Vector2(TEXT_X, y), "Can't build here", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM_COLOR)
		return
	var bonuses := GameState.cell_bonuses(cell)
	var totals: Dictionary = bonuses["totals"]
	if totals.is_empty():
		draw_string(FONT, Vector2(TEXT_X, y), "No yield bonuses", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM_COLOR)
		return
	draw_string(FONT, Vector2(TEXT_X, y), "Yield bonus", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM_COLOR)
	y += HEADING_H
	for id: String in totals:
		var building_name: String = CardData.BUILDINGS[id].get("name", id)
		draw_string(FONT, Vector2(TEXT_X, y), building_name, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)
		draw_string(FONT, Vector2(0.0, y), "+%d" % totals[id], HORIZONTAL_ALIGNMENT_RIGHT, size.x - TEXT_X, FONT_SIZE, TEXT_COLOR)
		y += BONUS_LINE_H
	var sources: Array = bonuses["sources"]
	draw_multiline_string(FONT, Vector2(TEXT_X, y + SECTION_GAP), "From " + ", ".join(sources),
		HORIZONTAL_ALIGNMENT_LEFT, size.x - 2.0 * TEXT_X, FONT_SIZE, -1, DIM_COLOR)

# A heading at baseline y, then a line per [card data key, text]: the resource's icon and the
# text. Returns the baseline for whatever comes next.
func _draw_section(heading: String, lines: Array, y: float) -> float:
	draw_string(FONT, Vector2(TEXT_X, y), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM_COLOR)
	var top := y + HEADING_H - FONT_SIZE / 2.0
	for line: Array in lines:
		var icon: Texture2D = RESOURCE_ICONS.get(line[0])
		if icon != null:
			draw_texture_rect(icon, Rect2(Vector2(ICON_X, top), ICON_SIZE), false)
		draw_string(FONT, Vector2(VALUE_X, top + ICON_SIZE.y * 0.75), line[1], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)
		top += LINE_H
	return top + SECTION_GAP + HEADING_H - FONT_SIZE / 2.0 + 4.0
