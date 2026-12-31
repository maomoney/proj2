extends StatsPanel
class_name UnitPanel

# The selected units' stats panel (see StatsPanel). For one unit: its name, idle sprite,
# combat stats (with bonuses, "5 (+2)"), the elevation of the cell it stands on and that
# ground's combat effects (see Battle.terrain_effects), then its bonuses and where they come
# from (see _bonuses). For several: how many, and their
# names. Hidden while `units` is empty. While `hold_editable`, a checkbox along the bottom sets
# whether the units hold a post (for all of them at once when several are selected).

signal hold_changed  # the checkbox changed the units' hold_post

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
# Guard post checkbox: a box, then "Hold post", along the panel's bottom; the guard radius
# shown right-aligned.
const SLIDER_BOTTOM := 36.0      # px from the checkbox row's top (an icon-high line) to the panel's bottom
const HOLD_LABEL := "Hold post"
const HOLD_LABEL_RISE := 3.0     # px kept free over the row
const CHECK_COLOR := Color.WHITE
const CHECK_BG := Color(0.0, 0.0, 0.0, 0.35)
const SLIDER_GRAB_PAD := 3.0     # px around the row that still take the click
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
		_load_unit_sprite()
		queue_redraw()
# Shows the hold position slider (set by the battlefield: player units before combat).
var hold_editable := false:
	set(value):
		if hold_editable != value:
			hold_editable = value
			queue_redraw()
# The unit whose stats are shown: the only one selected, else null.
var unit: Unit:
	get:
		return units[0] if units.size() == 1 else null

var _sprite := Control.new()  # own node so enemies' palette swap applies to the sprite only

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
		[STAT_ICONS["range"], _stat_str(int(data.get("range", Unit.MELEE_RANGE)), bonuses["range"])],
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
# value] each}. From the player's policies (its own units only), the town's buildings (Blacksmith, ...: both sides alike; those only while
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
					if not holding or u.is_holding():
						out[stat] += amount
					out["rows"].append([label, "%+d %s" % [amount, stat]])
	if not u.enemy:  # the player's policies (the holding ones count while it holds)
		var pb := GameState.policy_unit_bonus(u.card_id)
		for stat in ["atk", "def", "range"]:
			out[stat] += int(pb[stat])
		out["rows"].append_array(pb["rows"])
		var ph := GameState.policy_unit_bonus(u.card_id, true)
		if u.is_holding():
			for stat in ["atk", "def"]:
				out[stat] += int(ph[stat])
		out["rows"].append_array(ph["rows"])
	var near := {"atk": u.neighbor_atk, "def": u.neighbor_def, "range": u.range_bonus, "rows": u.neighbor_rows}
	if not u.sim_clock and grid != null:  # before combat: as the allies stand now
		near = Battle.position_bonus(u, _allies_around(u), _allies_within(u, 2))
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
	if u.routed_atk_bonus != 0:
		out["rows"].append(["Vs routed", "%+d atk" % u.routed_atk_bonus])
	if u.opening_atk_bonus != 0:
		out["rows"].append(["First 5s", "%+d atk" % u.opening_atk_bonus])
	if u.charge != 0:
		out["rows"].append(["Charge", "%+d atk" % u.charge])
	if u.lone_atk_bonus != 0:
		out["rows"].append(["No ally adjacent", "%+d atk" % u.lone_atk_bonus])
	if u.forest_atk_bonus != 0:
		out["rows"].append(["In forest", "%+d atk" % u.forest_atk_bonus])
	if u.ignores_def:
		out["rows"].append(["Ignores def", ""])
	if u.hold_post:
		out["rows"].append(["Guard radius", "%d tiles" % u.guard_radius])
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

# u's side's units within n battle cells of it (auras, see Battle.aura_bonus).
func _allies_within(u: Unit, n: int) -> Array[Unit]:
	var side: Dictionary = grid.enemies if u.enemy else grid.units
	var out: Array[Unit] = []
	for c: Vector2i in side:
		var o: Unit = side[c]
		if o != u and maxi(absi(c.x - u.cell.x), absi(c.y - u.cell.y)) <= n:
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
			if u.hold_post:
				var w := FONT.get_string_size("post", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
				draw_string(FONT, Vector2(left - LIST_ITEM_GAP - w, y), "post", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM_COLOR)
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

# Current hp (rounded up, so a unit that's still alive never shows 0) / max hp.
static func _hp_str(u: Unit) -> String:
	return "%d/%d" % [ceili(maxf(u.hp, 0.0)), roundi(u.max_hp)]

func _line(s: String, baseline: float) -> void:
	draw_string(FONT, Vector2(TEXT_X, baseline), s, HORIZONTAL_ALIGNMENT_LEFT, size.x - TEXT_X, FONT_SIZE, TEXT_COLOR)

func _value(s: String, line_top: float) -> void:
	draw_string(FONT, Vector2(VALUE_X, line_top + ICON_SIZE.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)

# The checkbox (ticked if the units hold a post; half-filled if only some do), "Hold post", and
# the first unit's guard radius right-aligned.
func _draw_slider() -> void:
	var y := _slider_y()
	var box := Rect2(Vector2(ICON_X, y), ICON_SIZE)
	draw_rect(box, CHECK_BG)
	draw_rect(box.grow(-0.5), BORDER_COLOR, false, 1.0)
	var holding := units.filter(func(u: Unit) -> bool: return is_instance_valid(u) and u.hold_post).size()
	if holding == units.size() and holding > 0:
		draw_rect(box.grow(-2.0), CHECK_COLOR)
	elif holding > 0:
		draw_rect(Rect2(box.position + Vector2(2.0, 3.0), Vector2(ICON_SIZE.x - 4.0, 2.0)), CHECK_COLOR)
	draw_string(FONT, Vector2(VALUE_X, y + ICON_SIZE.y), HOLD_LABEL, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)
	if holding > 0 and is_instance_valid(units[0]):
		draw_string(FONT, Vector2(0.0, y + ICON_SIZE.y), "r%d" % units[0].guard_radius, HORIZONTAL_ALIGNMENT_RIGHT, size.x - TEXT_X, FONT_SIZE, DIM_COLOR)

# Top of the checkbox row: SLIDER_BOTTOM up from the panel's bottom.
func _slider_y() -> float:
	return size.y - SLIDER_BOTTOM

# The checkbox's row, padded, in panel coordinates: a click in it toggles.
func _slider_rect() -> Rect2:
	var r := Rect2(ICON_X, _slider_y(), size.x - 2.0 * ICON_X, ICON_SIZE.y)
	return r.grow(SLIDER_GRAB_PAD)

func _gui_input(event: InputEvent) -> void:
	if not hold_editable:
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and _slider_rect().has_point(mb.position):
		_toggle_hold()
		accept_event()

# Every unit holds a post unless all of them already do (then none does).
func _toggle_hold() -> void:
	var all_hold := units.all(func(u: Unit) -> bool: return not is_instance_valid(u) or u.hold_post)
	for u in units:
		if is_instance_valid(u):
			u.hold_post = not all_hold
	queue_redraw()
	hold_changed.emit()

# A little hill, in the cliff color, as the elevation stat's icon.
func _draw_elevation_icon(pos: Vector2) -> void:
	var s := ICON_SIZE
	draw_colored_polygon(PackedVector2Array([
		pos + Vector2(0.0, s.y), pos + Vector2(s.x / 2.0, 1.0), pos + Vector2(s.x, s.y),
	]), ELEVATION_ICON_COLOR)
