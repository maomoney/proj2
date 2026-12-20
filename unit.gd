extends Node2D
class_name Unit

# Battlefield animation speed; the card's "spriteFPS" only applies to its card preview.
const SPRITE_FPS := 4.0

var cell_size := 32.0
var cell := Vector2i.ZERO
# Mirror the sprite horizontally (around the cell center) so it faces left.
var flip_h := false:
	set(value):
		flip_h = value
		queue_redraw()
var card_id: String = "":
	set(value):
		card_id = value
		_load_data()
		queue_redraw()

# Combat stats, read from the unit's card data.
var atk := 0
var hp := 0
var def := 0
var speed := 0

var _tex: Texture2D = null
var _frame_size := CardData.DEFAULT_SPRITE_RES
var _frames := 1
var _frame := 0
var _accum := 0.0

func _ready() -> void:
	_load_data()

func _load_data() -> void:
	_tex = null
	_frames = 1
	_frame = 0
	_accum = 0.0
	set_process(false)
	if card_id.is_empty():
		return
	var data: Dictionary = CardData.UNITS.get(card_id, {})
	atk   = int(data.get("atk", 0))
	hp    = int(data.get("hp", 0))
	def   = int(data.get("def", 0))
	speed = int(data.get("speed", 0))
	var path: String = data.get("sprite", "")
	if path.is_empty():
		return
	var tex: Texture2D = load(path if path.begins_with("res://") else "res://" + path)
	if tex == null:
		return
	_tex = tex
	_frame_size = CardData.sprite_res(data)
	_frames = maxi(1, tex.get_width() / _frame_size.x)
	# Random start (frame and time into it) so units of the same type don't idle in lockstep.
	_frame = randi() % _frames
	_accum = randf() / SPRITE_FPS
	set_process(_frames > 1)

func _process(delta: float) -> void:
	_accum += delta
	var advance := int(_accum * SPRITE_FPS)
	if advance > 0:
		_accum -= float(advance) / SPRITE_FPS
		_frame = (_frame + advance) % _frames
		queue_redraw()

# Drawn 1:1 (no resizing). The center of the frame's top square, e.g. (32, 32) in a
# 64x80 frame, sits on the cell's center: a 64x80 frame overhangs 16 px left, right and
# top, and 32 px below.
func _draw() -> void:
	if _tex == null:
		return
	var src := Rect2(_frame * _frame_size.x, 0, _frame_size.x, _frame_size.y)
	var size := Vector2(_frame_size)
	var anchor := Vector2(size.x / 2.0, size.x / 2.0)
	var pos := Vector2(cell_size, cell_size) / 2.0 - anchor
	if flip_h:
		draw_set_transform(Vector2(cell_size, 0.0), 0.0, Vector2(-1.0, 1.0))
	draw_texture_rect_region(_tex, Rect2(pos, size), src)
	draw_set_transform(Vector2.ZERO)
