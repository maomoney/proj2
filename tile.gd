extends Node2D
class_name Tile

const SPRITE_FPS := 8.0

var tile_size := 64.0
var cell := Vector2i.ZERO
# Drawn this far above its cell: the height of the ground it stands on.
var lift := 0.0:
	set(value):
		lift = value
		queue_redraw()
var card_id: String = "":
	set(value):
		card_id = value
		_load_sprite()
		queue_redraw()

var _tex: Texture2D = null
var _frame_size := CardData.DEFAULT_SPRITE_RES
var _frames := 1
var _frame := 0
var _fps := SPRITE_FPS
var _accum := 0.0

func _ready() -> void:
	_load_sprite()

func _load_sprite() -> void:
	_tex = null
	_frames = 1
	_frame = 0
	_accum = 0.0
	set_process(false)
	if card_id.is_empty():
		return
	var data: Dictionary = CardData.get_all().get(card_id, {})
	var path: String = data.get("sprite", "")
	if path.is_empty():
		return
	var tex: Texture2D = load(path if path.begins_with("res://") else "res://" + path)
	if tex == null:
		return
	_tex = tex
	_frame_size = CardData.sprite_res(data)
	@warning_ignore("integer_division")  # whole frames only
	_frames = maxi(1, tex.get_width() / _frame_size.x)
	_fps = float(data.get("spriteFPS", SPRITE_FPS))
	set_process(_frames > 1)

func _process(delta: float) -> void:
	_accum += delta
	var advance := int(_accum * _fps)
	if advance > 0:
		_accum -= float(advance) / _fps
		_frame = (_frame + advance) % _frames
		queue_redraw()

func _draw() -> void:
	if _tex == null:
		return
	var src := Rect2(_frame * _frame_size.x, 0, _frame_size.x, _frame_size.y)
	draw_texture_rect_region(_tex, Rect2(Vector2(0.0, -lift), Vector2(tile_size, tile_size)), src)
