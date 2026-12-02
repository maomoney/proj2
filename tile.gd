extends Node2D
class_name Tile

const SPRITE_FRAME_SIZE := 32
const SPRITE_FPS := 8.0

var tile_size := 64.0
var cell := Vector2i.ZERO
var card_id: String = "":
	set(value):
		card_id = value
		_load_sprite()
		queue_redraw()

var _tex: Texture2D = null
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
	_frames = maxi(1, int(float(tex.get_width()) / float(SPRITE_FRAME_SIZE)))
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
	var src := Rect2(_frame * SPRITE_FRAME_SIZE, 0, SPRITE_FRAME_SIZE, _tex.get_height())
	draw_texture_rect_region(_tex, Rect2(Vector2.ZERO, Vector2(tile_size, tile_size)), src)
