extends Node2D

# static var _icon_cache: Dictionary = {}

# static func _get_icon_tex(png: Texture2D, cell: Vector2i, color: Color) -> ImageTexture:
# 	var key := "%d_%d_%d_%x" % [png.get_rid().get_id(), cell.x, cell.y, color.to_rgba32()]
# 	if _icon_cache.has(key):
# 		return _icon_cache[key]
# 	var src: Image = png.get_image()
# 	src.convert(Image.FORMAT_RGBA8)
# 	var region := Rect2i(cell.x * 16, cell.y * 16, 16, 16)
# 	var img: Image = src.get_region(region)
# 	for y in 16:
# 		for x in 16:
# 			var px := img.get_pixel(x, y)
# 			if px.a < 0.5:
# 				img.set_pixel(x, y, Color(0, 0, 0, 0))
# 			else:
# 				img.set_pixel(x, y, Color(color.r, color.g, color.b, 1.0 - px.r))
# 	var tex := ImageTexture.create_from_image(img)
# 	_icon_cache[key] = tex
# 	return tex

signal purchased
signal mouse_entered
signal mouse_exited
signal drag_started
signal drag_ended

var card_size := Vector2(100, 140)
var card_id: String = ""
var dragging := false
var drag_offset := Vector2.ZERO
var _hovered := false
var preview_only := false
var preview_sell := false
# Renders the card at PREVIEW_SCALE natively (instead of the parent scaling the node).
var is_preview := false:
	set(value):
		if is_preview != value:
			is_preview = value
			queue_redraw()
# Draws the sell value (half the cost) above the card. Shop toggles this for hovered/dragged hand cards.
var show_cost := false:
	set(value):
		if show_cost != value:
			show_cost = value
			queue_redraw()

const PREVIEW_SCALE   := 2.0
const CORNER_RADIUS   := 6.0
const DRAG_THRESHOLD  := 5.0
const BG_COLOR        := Color(0.97, 0.95, 0.90)
const BORDER_COLOR    := Color(0.0, 0.0, 0.0)
const BORDER_WIDTH    := 1.0
const TEXT_COLOR      := Color(0,  0,  0)
const TEXT_COLOR_DIM  := Color(0.2, 0.2, 0.2)
const GOLD_COLOR      := Color(0.949, 0.761, 0.051, 1)
const SEPARATOR_COLOR := Color(0.75, 0.73, 0.68)

const COIN_TEXTURE   := preload("res://assets/icons/coin.png")
const BEAKER_TEXTURE := preload("res://assets/icons/beaker.png")
const WORKER_TEXTURE := preload("res://assets/icons/worker.png")
const LABEL_FONT     := preload("res://assets/monogram.ttf")

# const ICON_BUILDING_PNG := preload("res://assets/icons/Icons_Map_Markers.png")
# const ICON_BUILDING     := Vector2i(0, 3)
# const ICON_UNIT_PNG     := preload("res://assets/icons/Icons_RPG.png")
# const ICON_UNIT         := Vector2i(0, 0)
# const ICON_TECH_PNG     := preload("res://assets/icons/beaker.png")
# const ICON_TECH         := Vector2i(0, 0)

const CARD_BG_TEXTURES := {
	"Building": preload("res://assets/cards/card4.png"),
	"Unit":     preload("res://assets/cards/card5.png"),
	"Tech":     preload("res://assets/cards/card3.png"),
	"Worker":     preload("res://assets/cards/card6.png"),
}
const CARD_BG_DEFAULT := preload("res://assets/cards/card3.png")

const STAT_ICONS := {
	"atk":   preload("res://assets/icons/atk.png"),
	"hp":    preload("res://assets/icons/hp.png"),
	"range": preload("res://assets/icons/range.png"),
	"def":   preload("res://assets/icons/def.png"),
	"speed": preload("res://assets/icons/speed.png"),
}
const STAT_COL1 := ["atk", "def", "hp"]
const STAT_COL2 := ["range", "speed"]

const UPKEEP_ICONS := {
	"food":   preload("res://assets/icons/food.png"),
	"horse": preload("res://assets/icons/horse.png"),
	"copper": preload("res://assets/icons/copper.png"),
	"iron":   preload("res://assets/icons/iron.png"),
	"steel":  preload("res://assets/icons/steel.png"),
	"oil":    preload("res://assets/icons/oil.png"),
	"science":    preload("res://assets/icons/beaker.png"),
}

# const TYPE_COLORS := {
# 	"Building":     Color(0.52, 0.18, 0.80),
# 	"Unit": Color(0.80, 0.18, 0.18),
# 	"Tech":     Color(0.18, 0.40, 0.80),
# }

const TYPE_COLORS := {
	"Building":     Color(0, 0, 0),
	"Unit":			Color(0, 0, 0),
	"Tech":     	Color(0, 0, 0),
	"Worker":     	Color(0, 0, 0),
}

# --- Scale wrappers ---
# All layout math in _draw is written in base (unscaled) card units; these
# wrappers apply PREVIEW_SCALE when drawing so previews render natively at 2x.

func _k() -> float:
	return PREVIEW_SCALE if is_preview else 1.0

# Card size in screen pixels (after preview scaling).
func scaled_size() -> Vector2:
	return card_size * _k()

func _fs(size: int) -> int:
	return int(round(size * _k()))
   
func _text(pos: Vector2, s: String, size: int, color: Color, width := -1.0) -> void:
	var w := width * _k() if width > 0.0 else -1.0
	draw_string(LABEL_FONT, (pos * _k()).round(), s, HORIZONTAL_ALIGNMENT_LEFT, w, _fs(size), color)

# Text width in base units, measured at the scaled font size.
func _text_w(s: String, size: int) -> float:
	return LABEL_FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(size)).x / _k()

func _tex(t: Texture2D, pos: Vector2, size: Vector2) -> void:
	draw_texture_rect(t, Rect2((pos * _k()).round(), (size * _k()).round()), false)

func _rect(pos: Vector2, size: Vector2, color: Color) -> void:
	draw_rect(Rect2((pos * _k()).round(), (size * _k()).round()), color)

func _draw() -> void:
	var type_str_bg: String = CardData.get_type(card_id) if not card_id.is_empty() else ""
	var tex: Texture2D = CARD_BG_TEXTURES.get(type_str_bg, CARD_BG_DEFAULT)
	var tex_size := tex.get_size()
	draw_set_transform(Vector2.ZERO, 0.0, scaled_size() / tex_size)
	draw_texture(tex, Vector2.ZERO)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if card_id.is_empty():
		return
	var data: Dictionary = CardData.get_all().get(card_id, {})
	if data.is_empty():
		return

	var margin     := 7.0
	var text_width := card_size.x - margin * 2.0 - 5.0

	var type_str: String = CardData.get_type(card_id)
	var type_col: Color  = TYPE_COLORS.get(type_str, Color.GRAY)
	var name_str: String = data.get("name", "")
	_text(Vector2(margin + 5.0, 17.0), name_str.to_upper(), 14, type_col, text_width - 14.0)

	# Unit stat icons
	if type_str == "Unit":
		var stat_icon_size := Vector2(10, 10)
		var stat_y := 28.0
		var stat_gap := 2.0
		var col_x := [margin + 5, margin + 58.0 ]
		for col in 2:
			var sy := stat_y
			var keys: Array = STAT_COL1 if col == 0 else STAT_COL2
			for key in keys:
				if not data.has(key):
					continue
				var sx: float = col_x[col]
				_tex(STAT_ICONS[key], Vector2(sx, sy), stat_icon_size)
				_text(Vector2(sx + stat_icon_size.x + 3.0, sy + 8.0), str(data[key]), 12, TEXT_COLOR)
				sy += stat_icon_size.y + stat_gap
	elif type_str == "Building":
		var icon_size := Vector2(16.0, 16.0)
		var gap := 2.0
		var by := 28.0
		var bx := 12.0
		var yld: Dictionary = data.get("yield", {})
		var yld_per: Dictionary = data.get("yieldPerWorker", {})
		if not yld.is_empty():
			for res_name in yld:
				var tex_icon: Texture2D = UPKEEP_ICONS.get(res_name)
				if tex_icon == null:
					continue
				_tex(tex_icon, Vector2(bx, by), icon_size)
				_text(Vector2(bx + icon_size.x + 2.0, by + 12.0), str(yld[res_name]), 12, TEXT_COLOR)
		if not yld_per.is_empty():
			by += icon_size.y + gap
			for res_name in yld_per:
				var tex_icon: Texture2D = UPKEEP_ICONS.get(res_name)
				if tex_icon == null:
					continue
				_tex(tex_icon, Vector2(bx, by), icon_size)
				_text(Vector2(bx + icon_size.x + 2.0, by + 12.0), str(yld_per[res_name]) + "/", 14, TEXT_COLOR)
				_tex(WORKER_TEXTURE, Vector2(bx + icon_size.x + 10.0, by + 3.0), Vector2(10.0, 10.0))

	# Upkeep icons
	var ux := 10.0
	var uy := 72.0

	if type_str != "Tech":
		var upkeep: Dictionary = data.get("upkeep", {})
		if not upkeep.is_empty():
			var icon_size := Vector2(16.0, 16.0)
			var gap := 2.0
			for res_name in upkeep:
				var count: int = int(upkeep[res_name])
				var tex_icon: Texture2D = UPKEEP_ICONS.get(res_name)
				if tex_icon == null:
					continue
				for i in count:
					_tex(tex_icon, Vector2(ux, uy), icon_size)
					ux += icon_size.x + gap
		else:
			_text(Vector2(ux + 2.0, uy + 15.0), "NO UPKEEP", 14, TEXT_COLOR, text_width - 14.0)

	else:
		_tex(BEAKER_TEXTURE, Vector2(ux, uy), Vector2(16.0, 16.0))
		_text(Vector2(ux + 17.0, uy + 15.0), "TECHNOLOGY ", 14, TEXT_COLOR, text_width - 14.0)

	# Description
	var desc_str: String = data.get("description", "")
	var line_height := 10.0
	var desc_font_size := 12
	var desc_lines := desc_str.split("\n")
	var flat_lines: Array[String] = []
	for raw_line in desc_lines:
		var words := raw_line.split(" ")
		var current := ""
		for word in words:
			var test := (current + " " + word).strip_edges()
			if _text_w(test, desc_font_size) <= text_width - 8:
				current = test
			else:
				if current != "":
					flat_lines.append(current)
				current = word
		if current != "":
			flat_lines.append(current)
	var dy := 105.0
	for line in flat_lines:
		_text(Vector2(margin + 7.0, dy), line, desc_font_size, TEXT_COLOR_DIM)
		dy += line_height

	# Sell value, centered above the card (below would be off-screen for hand cards)
	if show_cost:
		var sell_value: int = int(int(data.get("cost", 0)) / 2.0)
		var num_str := "%d" % sell_value
		var coin_size := Vector2(26.0, 26.0)
		var total_w := coin_size.x + 3.0 + _text_w(num_str, 14)
		var start_x := (card_size.x - total_w) / 2.0
		var coin_y := -(coin_size.y + 3.0)
		var coin_center_y := coin_y + coin_size.y * 0.5
		_tex(COIN_TEXTURE, Vector2(start_x, coin_y), coin_size)
		_text(Vector2(start_x + coin_size.x + 3.0, coin_center_y + 5.0), num_str, 14, GOLD_COLOR)

	if preview_only:
		var cost: int = int(data.get("cost", 0))
		if preview_sell:
			cost = int(cost / 2.0)
		var is_tech := CardData.get_type(card_id) == "Tech" and not preview_sell
		var icon := BEAKER_TEXTURE if is_tech else COIN_TEXTURE
		var cost_color := Color(0.4, 0.78, 1.0, 1) if is_tech else GOLD_COLOR
		var num_str := "%d" % cost
		var coin_size := Vector2(16.0, 16.0)
		var font_size := 11
		var total_w := coin_size.x + 2.0 + _text_w(num_str, font_size)
		var pad := Vector2(4.5, 3.0)
		var bg_w := total_w + pad.x * 2.0
		var bg_h := coin_size.y + pad.y * 2.0
		var bg_x := (card_size.x - bg_w) / 2.0
		var below_y := card_size.y + 4.5
		_rect(Vector2(bg_x, below_y), Vector2(bg_w, bg_h), Color(0.12, 0.12, 0.12, 0.85))
		var start_x := bg_x + pad.x
		var icon_y := below_y + pad.y
		var icon_center_y := icon_y + coin_size.y * 0.5
		_tex(icon, Vector2(start_x, icon_y), coin_size)
		_text(Vector2(start_x + coin_size.x + 2.0, icon_center_y + 4.0), num_str, font_size, cost_color)

func _input(event: InputEvent) -> void:
	# A card freed this frame (e.g. just sold) can still get events before deletion
	if preview_only or is_queued_for_deletion():
		return
	if event is InputEventMouseMotion:
		if dragging:
			return  # don't update hover state while dragging
		var local   := to_local(event.position)
		var in_card := Rect2(Vector2.ZERO, scaled_size()).has_point(local)
		if in_card and not _hovered:
			_hovered = true
			mouse_entered.emit()
		elif not in_card and _hovered:
			_hovered = false
			mouse_exited.emit()

func _unhandled_input(event: InputEvent) -> void:
	if preview_only or is_queued_for_deletion():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var local := to_local(event.position)
		var in_card := Rect2(Vector2.ZERO, scaled_size()).has_point(local)
		if event.pressed and in_card:
			if event.double_click:
				purchased.emit()
				get_viewport().set_input_as_handled()
				return
			dragging = true
			drag_offset = local
			if _hovered:
				_hovered = false
				mouse_exited.emit()
			drag_started.emit()
			get_viewport().set_input_as_handled()
		elif not event.pressed and dragging:
			dragging = false
			drag_ended.emit()
	elif event is InputEventMouseMotion and dragging:
		position = event.position - drag_offset
		get_viewport().set_input_as_handled()
