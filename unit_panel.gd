extends Control
class_name UnitPanel

# Selected units, pinned to the left edge of the screen. For one unit: its name, idle
# sprite, combat stats and the elevation of the cell it stands on. For several: how many,
# and their names. Lives on a CanvasLayer, so it doesn't follow the battlefield's zoom or
# pan. Hidden while `units` is empty.

const PANEL_SIZE := Vector2(100, 200)
const MARGIN_LEFT := 10.0
const BG_COLOR := Color("d2b48c")  # tan
const BORDER_COLOR := Color.BLACK
const TEXT_COLOR := Color.BLACK
const FONT := preload("res://assets/desc_font.tres")
const FONT_SIZE := 16
const NAME_Y := 13.0            # baseline of the unit's name
const SPRITE_TOP := 16.0        # top of the sprite frame (drawn 1:1, centered across)
const STATS_Y := 100.0          # top of the first stat line
const LIST_Y := 28.0            # baseline of the first name in the multi-unit list
const LIST_X := 8.0
const LINE_H := 12.0
const ICON_SIZE := Vector2(8, 8)
const ICON_X := 10.0
const VALUE_X := 22.0
const HP_ICON_GAP := 2.0       # between the hp icon and the hp value in the list
const ELEVATION_ICON_COLOR := BattleGrid.CLIFF_COLOR
const STAT_ICONS: Dictionary = preload("res://card.gd").STAT_ICONS
const ENEMIES := preload("res://enemies.gd")

# Provides the elevation under the unit.
var grid: BattleGrid = null
var units: Array[Unit] = []:
	set(value):
		if units == value:
			return
		units = value.duplicate()
		visible = not units.is_empty()
		_load_sprite()
		queue_redraw()
# The unit whose stats are shown: the only one selected, else null.
var unit: Unit:
	get:
		return units[0] if units.size() == 1 else null

var _sprite := Control.new()  # own node so enemies' palette swap applies to the sprite only
var _tex: Texture2D = null
var _frame_size := Vector2i.ZERO
var _frames := 1
var _frame := 0
var _accum := 0.0

func _ready() -> void:
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = MARGIN_LEFT
	offset_right = MARGIN_LEFT + PANEL_SIZE.x
	offset_top = -PANEL_SIZE.y / 2.0
	offset_bottom = PANEL_SIZE.y / 2.0
	visible = not units.is_empty()
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sprite.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sprite.draw.connect(_draw_sprite)
	add_child(_sprite)

# Whether the mouse is over the panel while it's shown.
func has_mouse() -> bool:
	return visible and get_global_rect().has_point(get_viewport().get_mouse_position())

func _load_sprite() -> void:
	_tex = null
	_frames = 1
	_frame = 0
	_accum = 0.0
	_sprite.material = null
	if unit == null:
		return
	_sprite.material = ENEMIES.palette_material() if unit.enemy else null
	var data: Dictionary = CardData.UNITS.get(unit.card_id, {})
	var path: String = data.get("sprite", "")
	if path.is_empty():
		return
	_tex = load(path if path.begins_with("res://") else "res://" + path)
	if _tex == null:
		return
	_frame_size = CardData.sprite_res(data)
	_frames = maxi(1, _tex.get_width() / _frame_size.x)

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
	_accum += delta
	var advance := int(_accum * Unit.SPRITE_FPS)
	if advance > 0:
		_accum -= float(advance) / Unit.SPRITE_FPS
		_frame = (_frame + advance) % _frames
	queue_redraw()
	_sprite.queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG_COLOR)
	draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), BORDER_COLOR, false, 1.0)
	if units.size() > 1:
		_draw_list()
		return
	if unit == null or not is_instance_valid(unit):
		return
	var data: Dictionary = CardData.UNITS.get(unit.card_id, {})
	var name_str := str(data.get("name", unit.card_id)).to_upper()
	draw_string(FONT, Vector2(0.0, NAME_Y), name_str, HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, TEXT_COLOR)
	var lines := [
		[STAT_ICONS["hp"], _hp_str(unit)],
		[STAT_ICONS["atk"], str(unit.atk)],
		[STAT_ICONS["def"], str(unit.def)],
		[STAT_ICONS["range"], str(unit.attack_range)],
		[STAT_ICONS["speed"], str(unit.speed)],
	]
	var y := STATS_Y
	for line in lines:
		draw_texture_rect(line[0], Rect2(Vector2(ICON_X, y), ICON_SIZE), false)
		_value(line[1], y)
		y += LINE_H
	if grid != null:
		_draw_elevation_icon(Vector2(ICON_X, y))
		_value(str(grid.elevation_under(unit.center())), y)

# "N units selected", then each one's name and hp; "+N more" if they don't all fit.
func _draw_list() -> void:
	draw_string(FONT, Vector2(0.0, NAME_Y), "%d units selected" % units.size(), HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, TEXT_COLOR)
	var fit := int((size.y - 6.0 - LIST_Y) / LINE_H) + 1  # lines that fit above the bottom edge
	var shown := units.size() if units.size() <= fit else fit - 1
	var y := LIST_Y
	for i in shown:
		var u := units[i]
		if is_instance_valid(u):
			var data: Dictionary = CardData.UNITS.get(u.card_id, {})
			_line(str(data.get("name", u.card_id)), y)
			_draw_hp_right(u, y)
		y += LINE_H
	if shown < units.size():
		_line("+%d more" % (units.size() - shown), y)

# Hp icon then "hp/max", right-aligned to the list's right margin.
func _draw_hp_right(u: Unit, baseline: float) -> void:
	var s := _hp_str(u)
	var right := size.x - LIST_X
	var w := FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	draw_string(FONT, Vector2(right - w, baseline), s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)
	var icon_pos := Vector2(roundf(right - w - HP_ICON_GAP - ICON_SIZE.x), baseline - ICON_SIZE.y)
	draw_texture_rect(STAT_ICONS["hp"], Rect2(icon_pos, ICON_SIZE), false)

# Current hp (rounded up, so a unit that's still alive never shows 0) / max hp.
static func _hp_str(u: Unit) -> String:
	return "%d/%d" % [ceili(maxf(u.hp, 0.0)), roundi(u.max_hp)]

func _line(s: String, baseline: float) -> void:
	draw_string(FONT, Vector2(LIST_X, baseline), s, HORIZONTAL_ALIGNMENT_LEFT, size.x - LIST_X, FONT_SIZE, TEXT_COLOR)

func _value(s: String, line_top: float) -> void:
	draw_string(FONT, Vector2(VALUE_X, line_top + ICON_SIZE.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)

# A little hill, in the cliff color, as the elevation stat's icon.
func _draw_elevation_icon(pos: Vector2) -> void:
	var s := ICON_SIZE
	draw_colored_polygon(PackedVector2Array([
		pos + Vector2(0.0, s.y), pos + Vector2(s.x / 2.0, 1.0), pos + Vector2(s.x, s.y),
	]), ELEVATION_ICON_COLOR)

# First (idle) row, animated, facing right.
func _draw_sprite() -> void:
	if _tex == null:
		return
	var src := Rect2(_frame * _frame_size.x, 0, _frame_size.x, _frame_size.y)
	var pos := Vector2(roundf((size.x - _frame_size.x) / 2.0), SPRITE_TOP)
	_sprite.draw_texture_rect_region(_tex, Rect2(pos, Vector2(_frame_size)), src)
