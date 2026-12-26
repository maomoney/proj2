extends StatsPanel
class_name BuildingPanel

# The selected town building's stats panel (see StatsPanel; an empty cell gets a CellPanel):
# its name, animated sprite on its cell's terrain, its yield with each bonus it gets (from
# neighbors and terrain), the bonuses it gives its neighbors, its upkeep, and its description.
# Hidden while nothing is shown. A building that takes workers shows its worker slots on its
# sprite (as the map does), and under it a "Workers: 2/3" heading with - and + buttons, over
# what one more worker would yield.

signal worker_add_requested(cell: Vector2i)     # the + button: put a worker from the hand in
signal worker_remove_requested(cell: Vector2i)  # the - button: take one out to the hand

# Layout shared with CellPanel: the cell drawn as on the map, then sections of text under it.
const SPRITE_TOP := 26.0           # top of the cell and sprite frame (drawn 1:1, centered across)
const SPRITE_H := 64.0
const SECTIONS_Y := 104.0          # baseline of the first section heading (below the tile and its edges)
const HEADING_H := 12.0            # heading baseline to the top of its first line
const LINE_H := 16.0               # one icon line
const BONUS_LINE_H := 10.0         # one text line (bonus sources, buildings in a cell's list)
const SECTION_GAP := 4.0
const ICON_SIZE := Vector2(16, 16)
const ICON_X := 10.0
const VALUE_X := 30.0
const RESOURCE_ICONS: Dictionary = preload("res://card.gd").UPKEEP_ICONS  # by card data key
# The workers section: "Workers: 2/3" with - and + buttons after it, then what one more worker
# would yield as its line.
const BUTTON_SIZE := Vector2(11, 11)  # odd, so the sign has a center pixel
const BUTTON_GAP := 2.0            # px between the buttons
const BUTTONS_X_GAP := 4.0         # px from the heading's text to the first button
const BUTTON_RISE := 8.0           # px from the heading's baseline up to the buttons' top
const WORKERS_LINE_PAD := 2.0      # extra px above the section's line, clear of the buttons
const BUTTON_SIGN_INSET := 3.0     # px from the button's edge to its sign's arms
const BUTTON_HOVER_COLOR := Color(1.0, 1.0, 1.0, 0.35)
const BUTTON_OFF_COLOR := Color(0.0, 0.0, 0.0, 0.3)  # border and sign of a button that can't be used

# The town map, for the cell's terrain (its edges depend on its neighbors).
var grid: Grid = null
var card_id := ""  # the building shown, or "" for none
var cell := Vector2i.ZERO
# Whether the hand holds a worker the + button could place (set by the town).
var can_add_worker := false
# The - and + buttons, in panel coordinates, as last drawn (zero size when not shown).
var _minus_rect := Rect2()
var _plus_rect := Rect2()
# Shows building card_id standing on town cell `cell` (its yields depend on its neighbors).
func show_building(p_card_id: String, p_cell: Vector2i) -> void:
	if p_card_id == card_id and p_cell == cell and visible:
		return
	card_id = p_card_id
	cell = p_cell
	visible = true
	var data: Dictionary = CardData.BUILDINGS.get(card_id, {})
	_load_sprite(data, float(data.get("spriteFPS", Tile.SPRITE_FPS)))
	queue_redraw()

func clear() -> void:
	card_id = ""
	visible = false

# Whether the - button is shown usable: a worker to take out, and the town's resources would
# still cover every upkeep without it. (Clicking it while they wouldn't still asks, so the town
# can flash the resources that would run short.)
func _can_remove_worker() -> bool:
	return GameState.workers_at(cell) > 0 and GameState.workers_lacking({cell: -1}).is_empty()

func _can_add_worker() -> bool:
	return can_add_worker and GameState.workers_at(cell) < CardData.worker_slots(card_id)

# A click on the - or + button, if it can be used, asks the town to move a worker.
func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT or card_id.is_empty():
		return
	if _minus_rect.has_point(mb.position) and GameState.workers_at(cell) > 0:
		worker_remove_requested.emit(cell)
		accept_event()
	elif _plus_rect.has_point(mb.position) and _can_add_worker():
		worker_add_requested.emit(cell)
		accept_event()

# Redrawn every frame while shown: the sprite animates, and yields change as buildings go up.
func _process(delta: float) -> void:
	if not visible:
		return
	_advance_sprite(delta)
	queue_redraw()

func _draw() -> void:
	_draw_frame()
	_minus_rect = Rect2()
	_plus_rect = Rect2()
	if card_id.is_empty():
		return
	var data: Dictionary = CardData.BUILDINGS.get(card_id, {})
	_draw_title(str(data.get("name", card_id)))
	# The cell's terrain as the map draws it (see Grid.draw_cell_alone), the sprite over it.
	var tile := tile_rect(size)
	var below := grid.draw_cell_alone(self, cell, tile) if grid != null else 0.0
	_draw_sprite(self, SPRITE_TOP)
	var workers := GameState.workers_at(cell)
	var slots := CardData.worker_slots(card_id)
	Tile.draw_worker_slots(self, tile, card_id, workers)
	var yields := GameState.building_yields(cell)
	var y := SECTIONS_Y + below
	if slots > 0:
		# "Workers: 2/3 [-][+]", then what one more worker yields: "+4 each".
		var heading := "Workers: %d/%d" % [workers, slots]
		_draw_worker_buttons(y, TEXT_X + FONT.get_string_size(heading, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x + BUTTONS_X_GAP)
		var lines := []
		var per_worker: Dictionary = yields["per_worker"]
		for k: String in per_worker:
			lines.append([k, "+%d each" % per_worker[k]])
		y = _draw_section(heading, lines, y, WORKERS_LINE_PAD)
		# The bonuses in one worker's yield: "+1 Granary".
		var per_bonuses: Dictionary = yields["per_worker_bonuses"]
		var source_lines := []
		for source: String in per_bonuses:
			source_lines.append([per_bonuses[source], source])
		y = _draw_source_lines(source_lines, y)
	# Own and workers' yield with all bonuses, then a line per source: "+8 Worker x2" (bonuses
	# on workers included), "+1 Hill" (on the base yield).
	var own: Dictionary = yields["own"]
	var from_workers: Dictionary = yields["workers"]
	var received: Dictionary = yields["received"]
	var keys := own.keys()
	for k: String in from_workers:
		if not keys.has(k):
			keys.append(k)
	if not keys.is_empty():
		var lines := []
		for k: String in keys:
			lines.append([k, "+%d" % (own.get(k, 0) + from_workers.get(k, 0) + received.get(k, 0))])
		y = _draw_section("Yield", lines, y)
		var source_lines := []
		if not from_workers.is_empty():
			source_lines.append([from_workers.values()[0], "Worker" + (" x%d" % workers if workers > 1 else "")])
		var bonuses: Dictionary = yields["bonuses"]
		for source: String in bonuses:
			source_lines.append([bonuses[source].values()[0], source])
		y = _draw_source_lines(source_lines, y)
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

# Where the cell is drawn in a panel of size panel_size: SPRITE_H square, centered across
# with its top at SPRITE_TOP.
static func tile_rect(panel_size: Vector2) -> Rect2:
	return Rect2(Vector2(roundf((panel_size.x - SPRITE_H) / 2.0), SPRITE_TOP), Vector2(SPRITE_H, SPRITE_H))

# The - and + buttons side by side from x, on the heading at baseline y (each dimmed while it
# can't be used, lit under the mouse).
func _draw_worker_buttons(y: float, x: float) -> void:
	_minus_rect = Rect2(Vector2(roundf(x), y - BUTTON_RISE), BUTTON_SIZE)
	_plus_rect = Rect2(_minus_rect.position + Vector2(BUTTON_SIZE.x + BUTTON_GAP, 0.0), BUTTON_SIZE)
	_draw_button(_minus_rect, false, _can_remove_worker())
	_draw_button(_plus_rect, true, _can_add_worker())

# A small square button with a minus or plus sign (drawn in pixels, centered): lit under the
# mouse when it can be used, dimmed when not.
func _draw_button(rect: Rect2, plus: bool, enabled: bool) -> void:
	var color := TEXT_COLOR if enabled else BUTTON_OFF_COLOR
	if enabled and rect.has_point(get_local_mouse_position()):
		draw_rect(rect, BUTTON_HOVER_COLOR)
	draw_rect(rect.grow(-0.5), color, false, 1.0)
	var arm := rect.size.x - 2.0 * BUTTON_SIGN_INSET
	var mid := rect.position + Vector2(floorf(rect.size.x / 2.0), floorf(rect.size.y / 2.0))
	draw_rect(Rect2(Vector2(rect.position.x + BUTTON_SIGN_INSET, mid.y), Vector2(arm, 1.0)), color)
	if plus:
		draw_rect(Rect2(Vector2(mid.x, rect.position.y + BUTTON_SIGN_INSET), Vector2(1.0, arm)), color)

# A heading at baseline y, then (pad px lower) a line per [card data key, text]: the
# resource's icon at ICON_X and the text at VALUE_X. Returns the baseline for whatever comes next.
func _draw_section(heading: String, lines: Array, y: float, pad := 0.0) -> float:
	draw_string(FONT, Vector2(TEXT_X, y), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM_COLOR)
	var top := y + HEADING_H - FONT_SIZE / 2.0 + pad
	for line: Array in lines:
		var icon: Texture2D = RESOURCE_ICONS.get(line[0])
		if icon != null:
			draw_texture_rect(icon, Rect2(Vector2(ICON_X, top), ICON_SIZE), false)
		draw_string(FONT, Vector2(VALUE_X, top + ICON_SIZE.y * 0.75), line[1], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)
		top += LINE_H
	return _next_section_y(top)

# Where a section's amounts come from, tucked under its last line (whose next heading would be
# at baseline y): a dim "+1 Granary" per [amount, source name]. Returns the baseline for
# whatever comes next.
func _draw_source_lines(lines: Array, y: float) -> float:
	if lines.is_empty():
		return y
	y -= SECTION_GAP + 4.0
	for line: Array in lines:
		draw_string(FONT, Vector2(VALUE_X, y), "+%d %s" % [line[0], line[1]],
			HORIZONTAL_ALIGNMENT_LEFT, size.x - VALUE_X - 2.0, FONT_SIZE, DIM_COLOR)
		y += BONUS_LINE_H
	return y + SECTION_GAP + 4.0

# Baseline of the heading after a section whose last line ends at y.
static func _next_section_y(y: float) -> float:
	return y + SECTION_GAP + HEADING_H - FONT_SIZE / 2.0 + 4.0
