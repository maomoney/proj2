extends Control
class_name StatsPanel

# Base of the stats panels (UnitPanel, BuildingPanel, CellPanel): a tan box pinned to the
# left edge of the screen, as tall as the screen allows (MARGIN from its bottom, and from the
# bottom of `below` or else the top), with a title along its top and, usually, an
# animated sprite under it. Lives on a CanvasLayer, so it doesn't follow the map's zoom or pan.
# Hidden until a subclass shows something.

const WIDTH := 100.0
const MARGIN := 10.0  # px between the panel and the screen's edges, or `below`
const BG_COLOR := Color("d2b48c")  # tan
const BORDER_COLOR := Color.BLACK
const TEXT_COLOR := Color.BLACK
const DIM_COLOR := Color(0.0, 0.0, 0.0, 0.55)  # headings and secondary text
const FONT := preload("res://assets/desc_font.tres")
const FONT_SIZE := 16
# The title (a unit's or building's name, a cell's terrain): the game's default font.
const TITLE_FONT := preload("res://assets/game_font.tres")
const TITLE_FONT_SIZE := 16
const NAME_Y := 13.0  # baseline of the title
const TEXT_X := 8.0   # left edge of text lines (they end as far from the right edge)

# What the panel sits under (e.g. the gold row), its top MARGIN below that one's bottom; null
# for MARGIN from the top of the screen. Must share the panel's canvas layer.
var below: Control = null:
	set(value):
		if below != null and below.item_rect_changed.is_connected(_update_top):
			below.item_rect_changed.disconnect(_update_top)
		below = value
		if below != null:
			below.item_rect_changed.connect(_update_top)
		_update_top()

# The sprite: a spritesheet's top row, one frame drawn 1:1 (see _load_sprite).
var _tex: Texture2D = null
var _frame_size := Vector2i.ZERO
var _frames := 1
var _frame := 0
var _fps := 0.0
var _accum := 0.0

func _ready() -> void:
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_left = MARGIN
	offset_right = MARGIN + WIDTH
	offset_bottom = -MARGIN
	_update_top()
	visible = false

func _update_top() -> void:
	offset_top = (below.get_rect().end.y if below != null else 0.0) + MARGIN

# Whether the mouse is over the panel while it's shown.
func has_mouse() -> bool:
	return visible and get_global_rect().has_point(get_viewport().get_mouse_position())

# The background and border.
func _draw_frame() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG_COLOR)
	draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), BORDER_COLOR, false, 1.0)

# The title, centered across the top.
func _draw_title(text: String) -> void:
	draw_string(TITLE_FONT, Vector2(0.0, NAME_Y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, TITLE_FONT_SIZE, TEXT_COLOR)

# Loads card data's spritesheet ("sprite", framed by "spriteRes") to animate at fps; none if
# it has no sprite (or it doesn't load).
func _load_sprite(data: Dictionary, fps: float) -> void:
	_clear_sprite()
	var path: String = data.get("sprite", "")
	if path.is_empty():
		return
	_tex = load(path if path.begins_with("res://") else "res://" + path)
	if _tex == null:
		return
	_frame_size = CardData.sprite_res(data)
	@warning_ignore("integer_division")  # whole frames only
	_frames = maxi(1, _tex.get_width() / _frame_size.x)
	_fps = fps

func _clear_sprite() -> void:
	_tex = null
	_frames = 1
	_frame = 0
	_accum = 0.0

# Moves the sprite's animation on by delta seconds.
func _advance_sprite(delta: float) -> void:
	if _tex == null or _fps <= 0.0:
		return
	_accum += delta
	var advance := int(_accum * _fps)
	if advance > 0:
		_accum -= float(advance) / _fps
		_frame = (_frame + advance) % _frames

# The sprite's current frame onto ci (self, or a child covering the panel), centered across
# with its top at y.
func _draw_sprite(ci: CanvasItem, y: float) -> void:
	if _tex == null:
		return
	var src := Rect2(_frame * _frame_size.x, 0, _frame_size.x, _frame_size.y)
	var pos := Vector2(roundf((size.x - _frame_size.x) / 2.0), y)
	ci.draw_texture_rect_region(_tex, Rect2(pos, Vector2(_frame_size)), src)
