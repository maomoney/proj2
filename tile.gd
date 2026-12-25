extends Node2D
class_name Tile

const SPRITE_FPS := 8.0
# Worker slots (see CardData.worker_slots): a row of worker icons centered on the building,
# empty ones tinted black at half opacity.
const WORKER_ICON := preload("res://assets/icons/worker.png")
const WORKER_ICON_SCALE := 1.0  # tile px per icon px
const WORKER_ICON_GAP := 2.0    # tile px between icons
const WORKER_EMPTY_COLOR := Color(0.0, 0.0, 0.0, 0.5)  # black at half opacity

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
# Workers placed in the building, drawn as its worker slots while show_workers (the town map).
var workers := 0:
	set(value):
		workers = value
		queue_redraw()
var show_workers := false:
	set(value):
		show_workers = value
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
	if show_workers:
		draw_worker_slots(self, Rect2(Vector2(0.0, -lift), Vector2(tile_size, tile_size)), card_id, workers)

# Where slot i of building card_id's worker slots goes on a building drawn in rect (64 px
# square, as on the map): a row centered on it.
static func worker_slot_rect(rect: Rect2, card_id: String, i: int) -> Rect2:
	var n := CardData.worker_slots(card_id)
	var icon := Vector2(WORKER_ICON.get_size()) * WORKER_ICON_SCALE
	var row_w := n * icon.x + (n - 1) * WORKER_ICON_GAP
	var x := rect.position.x + roundf((rect.size.x - row_w) / 2.0) + i * (icon.x + WORKER_ICON_GAP)
	var y := rect.position.y + roundf((rect.size.y - icon.y) / 2.0)
	return Rect2(Vector2(x, y), icon)

# Building card_id's worker slots on a building drawn in rect: an icon per worker, then the
# empty slots tinted black at half opacity. Nothing for a building that takes no workers.
static func draw_worker_slots(canvas: CanvasItem, rect: Rect2, card_id: String, n: int) -> void:
	for i in CardData.worker_slots(card_id):
		var color := Color.WHITE if i < n else WORKER_EMPTY_COLOR
		canvas.draw_texture_rect(WORKER_ICON, worker_slot_rect(rect, card_id, i), false, color)
