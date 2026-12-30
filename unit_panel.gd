extends StatsPanel
class_name UnitPanel

# The selected units' stats panel (see StatsPanel). For one unit: its name, idle sprite,
# combat stats (with bonuses, "5 (+2)"), the elevation of the cell it stands on and that
# ground's combat effects (see Battle.terrain_effects), then its bonuses and where they come
# from (see _bonuses). For several: how many, and their
# names. Hidden while `units` is empty. While `hold_editable`, a slider along the bottom sets
# the units' hold position time (for all of them at once when several are selected).

signal hold_changed  # the slider changed the units' hold_position_seconds

const SPRITE_TOP := 16.0        # top of the sprite frame (drawn 1:1, centered across)
const STATS_Y := 100.0          # top of the first stat line
const LIST_Y := 28.0            # baseline of the first name in the multi-unit list
const LINE_H := 12.0
const ICON_SIZE := Vector2(8, 8)
const ICON_X := 10.0
const VALUE_X := 22.0
const HP_ICON_GAP := 2.0       # between an icon and its value in the list
const LIST_ITEM_GAP := 4.0     # between the hold time and the hp in the list
const TERRAIN_GAP := 4.0       # extra px above the terrain's effects, and above the bonuses
const ELEVATION_ICON_COLOR := Grid.CLIFF_COLOR
# Hold position slider: hourglass, track, then the value ("3"), along the panel's bottom.
const HOLD_MAX := 15.0
const HOLD_STEP := 1.0
const SLIDER_BOTTOM := 36.0      # px from the slider row's top (an icon-high line) to the panel's bottom
const HOLD_LABEL := "Hold position"
const HOLD_LABEL_RISE := 3.0     # px from the label's baseline (over the slider) up from the row's top
const SLIDER_TRACK_X := 22.0     # track's left end (0 s)
const SLIDER_TRACK_W := 50.0     # track length (0 s to HOLD_MAX)
const SLIDER_TRACK_COLOR := Color(0.0, 0.0, 0.0, 0.35)
const SLIDER_KNOB_SIZE := Vector2(4, 8)
const SLIDER_KNOB_COLOR := Color.WHITE
const SLIDER_GRAB_PAD := 3.0     # px around the track's row that still grab the slider
const HOURGLASS := preload("res://assets/icons/hourglass.png")
const STAT_ICONS: Dictionary = preload("res://card.gd").STAT_ICONS
const ENEMIES := preload("res://enemies.gd")

# Provides the elevation under the unit.
var grid: BattleGrid = null
# Without a grid (the town): returns the allies around a unit, Array[Unit], for its neighbor
# bonuses as they stand.
var allies_fn: Callable
var units: Array[Unit] = []:
	set(value):
		if units == value:
			return
		units = value.duplicate()
		visible = not units.is_empty()
		_slider_held = false
		_load_unit_sprite()
		queue_redraw()
# Shows the hold position slider (set by the battlefield: player units before combat).
var hold_editable := false:
	set(value):
		if hold_editable != value:
			hold_editable = value
			_slider_held = false
			queue_redraw()
# The unit whose stats are shown: the only one selected, else null.
var unit: Unit:
	get:
		return units[0] if units.size() == 1 else null

var _sprite := Control.new()  # own node so enemies' palette swap applies to the sprite only
var _slider_held := false  # dragging the slider's knob

func _ready() -> void:
	super()
	visible = not units.is_empty()
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sprite.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sprite.draw.connect(func() -> void: _draw_sprite(_sprite, SPRITE_TOP))  # first (idle) row, facing right
	add_child(_sprite)

# The only selected unit's idle animation, palette-swapped for enemies; none for several.
func _load_unit_sprite() -> void:
	_clear_sprite()
	_sprite.material = null
	if unit == null:
		return
	_sprite.material = ENEMIES.palette_material() if unit.enemy else null
	_load_sprite(CardData.UNITS.get(unit.card_id, {}), Unit.SPRITE_FPS)

# Redrawn every frame while shown: hp and elevation change during combat.
func _process(delta: float) -> void:
	if units.is_empty():
		return
	if not units.all(is_instance_valid):
		var valid: Array[Unit] = []
		for u in units:
			if is_instance_valid(u):
				valid.append(u)
		units = valid
		return
	_advance_sprite(delta)
	queue_redraw()
	_sprite.queue_redraw()

func _draw() -> void:
	_draw_frame()
	if hold_editable:
		_draw_slider()
	if units.size() > 1:
		_draw_list()
		return
	if unit == null or not is_instance_valid(unit):
		return
	var data: Dictionary = CardData.UNITS.get(unit.card_id, {})
	_draw_title(str(data.get("name", unit.card_id)))
	var bonuses := _bonuses(unit)
	var lines := [
		[STAT_ICONS["hp"], _hp_str(unit)],
		[STAT_ICONS["atk"], _stat_str(int(data.get("atk", 0)), bonuses["atk"])],
		[STAT_ICONS["def"], _stat_str(int(data.get("def", 0)), bonuses["def"])],
		[STAT_ICONS["range"], _stat_str(unit.attack_range, bonuses["range"])],
		[STAT_ICONS["speed"], String.num(unit.speed)],
	]
	var y := STATS_Y
	for line in lines:
		draw_texture_rect(line[0], Rect2(Vector2(ICON_X, y), ICON_SIZE), false)
		_value(line[1], y)
		y += LINE_H
	if grid != null:
		var c := grid.cell_under(unit.center())
		_draw_elevation_icon(Vector2(ICON_X, y))
		_value(str(grid.elevation_at(c)), y)
		var rows := Battle.terrain_effects(grid, c)
		if not rows.is_empty():
			y += LINE_H + TERRAIN_GAP
			draw_string(FONT, Vector2(TEXT_X, y + ICON_SIZE.y), Battle.terrain_name(grid, c),
				HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM_COLOR)
			for row: Array in rows:
				y += LINE_H
				_effect_row(row, y + ICON_SIZE.y)
	_draw_bonuses(bonuses["rows"], y + LINE_H + TERRAIN_GAP)

# "Bonuses" over one row per bonus, from line top y, as many as fit above the slider (or the
# panel's bottom); "+N more" in the last line that fits if they don't all.
func _draw_bonuses(rows: Array, y: float) -> void:
	if rows.is_empty():
		return
	var bottom := (_slider_y() - HOLD_LABEL_RISE - LINE_H) if hold_editable else (size.y - 6.0)
	if y + ICON_SIZE.y > bottom:
		return
	draw_string(FONT, Vector2(TEXT_X, y + ICON_SIZE.y), "Bonuses", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM_COLOR)
	for i in rows.size():
		y += LINE_H
		var baseline := y + ICON_SIZE.y
		if baseline + LINE_H > bottom and i < rows.size() - 1:
			_effect_row(["+%d more" % (rows.size() - i), ""], baseline)
			return
		_effect_row(rows[i], baseline)

# A stat with its bonus: "5 (+2)" (the total, then the bonus), or just "3".
static func _stat_str(base: int, bonus: int) -> String:
	return str(base + bonus) if bonus == 0 else "%d (%+d)" % [base + bonus, bonus]

# u's bonuses over its card's atk, def and range: {"atk", "def", "range", "rows": [label,
# value] each}. From the town's buildings (Blacksmith, ...: both sides alike; those only while
# holding position, e.g. a Drill Yard's, count while it holds), where it stands (its card's
# "neighborBonus" from the allies around it and the buildings' "siteBonus": as when combat
# started, else as it stands now), and its situational effects, which only show as rows: extra
# attack vs some foes ("atkBonus" vs types, "fleeingAtkBonus", "lootAtkBonus") or from forest,
# ignoring def, guarding buildings.
func _bonuses(u: Unit) -> Dictionary:
	var out := {"atk": 0, "def": 0, "range": 0, "rows": []}
	for holding: bool in [false, true]:
		for src: Array in GameState.unit_bonus_sources(u.card_id, holding):
			var label: String = src[0] + (" x%d" % src[1] if src[1] > 1 else "")
			if holding:
				label += " (holding)"
			for stat in ["atk", "def"]:
				var amount: int = src[2][stat]
				if amount != 0:
					if not holding or u.hold_left > 0.0:
						out[stat] += amount
					out["rows"].append([label, "%+d %s" % [amount, stat]])
	var near := {"atk": u.neighbor_atk, "def": u.neighbor_def, "range": u.range_bonus, "rows": u.neighbor_rows}
	if not u.sim_clock and grid != null:  # before combat: as the allies stand now
		near = Battle.position_bonus(u, _allies_around(u))
	elif grid == null and allies_fn.is_valid():
		var allies: Array[Unit] = []
		allies.assign(allies_fn.call(u))
		near = Battle.position_bonus(u, allies)
	for stat in ["atk", "def", "range"]:
		out[stat] += int(near[stat])
	out["rows"].append_array(near["rows"])
	for type: String in u.atk_bonus:
		out["rows"].append(["Vs %s" % type, "%+d atk" % int(u.atk_bonus[type])])
	if u.fleeing_atk_bonus != 0:
		out["rows"].append(["Vs fleeing", "%+d atk" % u.fleeing_atk_bonus])
	if u.loot_atk_bonus != 0:
		out["rows"].append(["Vs looters", "%+d atk" % u.loot_atk_bonus])
	if u.forest_atk_bonus != 0:
		out["rows"].append(["In forest", "%+d atk" % u.forest_atk_bonus])
	if u.ignores_def:
		out["rows"].append(["Ignores def", ""])
	if u.guard_radius > 0:
		out["rows"].append(["Guards", "%d tiles" % u.guard_radius])
	return out

# u's side's units on the 8 battle cells around it.
func _allies_around(u: Unit) -> Array[Unit]:
	var side: Dictionary = grid.enemies if u.enemy else grid.units
	var out: Array[Unit] = []
	for d: Vector2i in GameState.NEIGHBOR_DIRS:
		var o: Unit = side.get(u.cell + d)
		if o != null and o != u:
			out.append(o)
	return out

# A terrain effect row ([label, value]) at baseline y: the label left, the value right-aligned.
func _effect_row(row: Array, y: float) -> void:
	draw_string(FONT, Vector2(TEXT_X, y), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)
	draw_string(FONT, Vector2(0.0, y), row[1], HORIZONTAL_ALIGNMENT_RIGHT, size.x - TEXT_X, FONT_SIZE, TEXT_COLOR)

# "N units selected", then each one's name and hp; "+N more" if they don't all fit.
func _draw_list() -> void:
	_draw_title("%d units selected" % units.size())
	var bottom := (_slider_y() - HOLD_LABEL_RISE - LINE_H) if hold_editable else (size.y - 6.0)
	var fit := int((bottom - LIST_Y) / LINE_H) + 1  # lines whose baseline is above `bottom`
	var shown := units.size() if units.size() <= fit else fit - 1
	var y := LIST_Y
	for i in shown:
		var u := units[i]
		if is_instance_valid(u):
			var data: Dictionary = CardData.UNITS.get(u.card_id, {})
			_line(str(data.get("name", u.card_id)), y)
			var left := _draw_icon_value(STAT_ICONS["hp"], _hp_str(u), size.x - TEXT_X, y)
			if u.hold_left > 0.0:
				_draw_icon_value(HOURGLASS, _hold_str(u), left - LIST_ITEM_GAP, y)
		y += LINE_H
	if shown < units.size():
		_line("+%d more" % (units.size() - shown), y)

# An icon then a value, ending at x = right (the icon's bottom on the baseline). Returns
# the icon's left edge.
func _draw_icon_value(icon: Texture2D, s: String, right: float, baseline: float) -> float:
	var w := FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	draw_string(FONT, Vector2(right - w, baseline), s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)
	var icon_pos := Vector2(roundf(right - w - HP_ICON_GAP - ICON_SIZE.x), baseline - ICON_SIZE.y)
	draw_texture_rect(icon, Rect2(icon_pos, ICON_SIZE), false)
	return icon_pos.x

# Whole seconds of holding left (rounded up), e.g. "4".
static func _hold_str(u: Unit) -> String:
	return str(ceili(u.hold_left))

# Current hp (rounded up, so a unit that's still alive never shows 0) / max hp.
static func _hp_str(u: Unit) -> String:
	return "%d/%d" % [ceili(maxf(u.hp, 0.0)), roundi(u.max_hp)]

func _line(s: String, baseline: float) -> void:
	draw_string(FONT, Vector2(TEXT_X, baseline), s, HORIZONTAL_ALIGNMENT_LEFT, size.x - TEXT_X, FONT_SIZE, TEXT_COLOR)

func _value(s: String, line_top: float) -> void:
	draw_string(FONT, Vector2(VALUE_X, line_top + ICON_SIZE.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)

# "Hold position" over the hourglass, track filled up to the value, knob, and the value. Several units with different
# times: the knob sits at the first one's and the value reads "-".
func _draw_slider() -> void:
	var y := _slider_y()
	draw_string(FONT, Vector2(ICON_X, y - HOLD_LABEL_RISE), HOLD_LABEL, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)
	draw_texture_rect(HOURGLASS, Rect2(Vector2(ICON_X, y), ICON_SIZE), false)
	var v := _hold_value()
	var mid := y + ICON_SIZE.y / 2.0
	draw_rect(Rect2(SLIDER_TRACK_X, mid - 1.0, SLIDER_TRACK_W, 2.0), SLIDER_TRACK_COLOR)
	var knob_x := roundf(SLIDER_TRACK_X + SLIDER_TRACK_W * v / HOLD_MAX)
	draw_rect(Rect2(SLIDER_TRACK_X, mid - 1.0, knob_x - SLIDER_TRACK_X, 2.0), BORDER_COLOR)
	var knob := Rect2(Vector2(knob_x - SLIDER_KNOB_SIZE.x / 2.0, y), SLIDER_KNOB_SIZE)
	draw_rect(knob, SLIDER_KNOB_COLOR)
	draw_rect(knob.grow(-0.5), BORDER_COLOR, false, 1.0)
	var same := units.all(func(u: Unit) -> bool: return is_instance_valid(u) and u.hold_position_seconds == v)
	var label := str(roundi(v)) if same else "-"
	draw_string(FONT, Vector2(0.0, y + ICON_SIZE.y), label, HORIZONTAL_ALIGNMENT_RIGHT, size.x - TEXT_X, FONT_SIZE, TEXT_COLOR)

# Top of the slider row: SLIDER_BOTTOM up from the panel's bottom.
func _slider_y() -> float:
	return size.y - SLIDER_BOTTOM

# The slider's value: the first unit's hold time.
func _hold_value() -> float:
	if units.is_empty() or not is_instance_valid(units[0]):
		return 0.0
	return clampf(units[0].hold_position_seconds, 0.0, HOLD_MAX)

# The slider's row, padded, in panel coordinates: pressing in it grabs the knob.
func _slider_rect() -> Rect2:
	var r := Rect2(SLIDER_TRACK_X, _slider_y(), SLIDER_TRACK_W, ICON_SIZE.y)
	return r.grow(SLIDER_GRAB_PAD)

func _gui_input(event: InputEvent) -> void:
	if not hold_editable:
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed and _slider_rect().has_point(mb.position):
			_slider_held = true
			_set_hold_from(mb.position.x)
			accept_event()
		elif not mb.pressed and _slider_held:
			_slider_held = false
			accept_event()
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _slider_held:
		_set_hold_from(mm.position.x)
		accept_event()

# Sets every unit's hold time from a panel x along the track (snapped to HOLD_STEP).
func _set_hold_from(x: float) -> void:
	var t := clampf((x - SLIDER_TRACK_X) / SLIDER_TRACK_W, 0.0, 1.0)
	var v := snappedf(t * HOLD_MAX, HOLD_STEP)
	var changed := false
	for u in units:
		if is_instance_valid(u) and u.hold_position_seconds != v:
			u.hold_position_seconds = v
			changed = true
	if changed:
		queue_redraw()
		hold_changed.emit()

# A little hill, in the cliff color, as the elevation stat's icon.
func _draw_elevation_icon(pos: Vector2) -> void:
	var s := ICON_SIZE
	draw_colored_polygon(PackedVector2Array([
		pos + Vector2(0.0, s.y), pos + Vector2(s.x / 2.0, 1.0), pos + Vector2(s.x, s.y),
	]), ELEVATION_ICON_COLOR)
