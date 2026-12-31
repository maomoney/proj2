extends Node2D

signal purchased
signal mouse_entered
signal mouse_exited
signal drag_started
signal drag_ended

var card_size := Vector2(78, 117)
var card_id: String = "":
	set(value):
		if card_id != value:
			card_id = value
			_load_sprite()
			queue_redraw()
# An upgrade offered for card_id (see UpgradeData): drawn in an upgrade border (UPGRADE_BORDERS)
# with the upgrade's name and effect instead of the card's.
var upgrade_id := "":
	set(value):
		if upgrade_id != value:
			upgrade_id = value
			queue_redraw()
var dragging := false
var drag_offset := Vector2.ZERO
# Shop cards: a left click emits `purchased` instead of starting a drag.
var click_to_purchase := false
var _hovered := false

# Sprite animation state
const SPRITE_FPS        := 8.0
var _sprite_tex: Texture2D = null
var _sprite_frame_size: Vector2i = CardData.DEFAULT_SPRITE_RES
var _sprite_frames: int    = 0
var _sprite_row: int       = 0
var _sprite_frame: int     = 0
var _sprite_accum: float   = 0.0
var _sprite_fps: float     = SPRITE_FPS
var preview_only := false
var preview_sell := false
# Renders the card at PREVIEW_SCALE natively (instead of the parent scaling the node).
var is_preview := false:
	set(value):
		if is_preview != value:
			is_preview = value
			if not is_preview:
				_sprite_frame = 0
				_sprite_accum = 0.0
			queue_redraw()
# Hand stacks (see HandManager): a card under another of its kind isn't drawn and takes no
# input; the top one (or a card standing for several, e.g. a group of units dragged off the
# field) shows how many in an "xN" badge on its top-right corner.
# Hovered in the hand or shop: drawn with CARD_OUTLINE around it.
var highlighted := false:
	set(value):
		if highlighted != value:
			highlighted = value
			queue_redraw()
var stacked := false:
	set(value):
		if stacked != value:
			stacked = value
			queue_redraw()
var stack_count := 1:
	set(value):
		if stack_count != value:
			stack_count = value
			queue_redraw()
const COUNT_FONT_SIZE := 16
const COUNT_BG := Color(0.1, 0.1, 0.1)
const COUNT_TEXT := Color.WHITE
const COUNT_H := 14.0
# Badge placement: its left edge in line with the card name (card px from the left edge), its
# bottom edge this far below the card's top edge, so it sits just above the name.
const COUNT_LEFT := 5.0
const COUNT_BOTTOM := 2.0
# Draws the sell value (half the cost) above the card. Shop toggles this for hovered/dragged hand cards.
var show_cost := false:
	set(value):
		if show_cost != value:
			show_cost = value
			queue_redraw()

# Opacity of everything except the main sprite (frame, text, icons). Tweened by set_chrome_visible.
var chrome_alpha := 1.0:
	set(value):
		if chrome_alpha != value:
			chrome_alpha = value
			queue_redraw()
var _chrome_visible := true
# On-screen sprite size (px) to grow/shrink to while the chrome is hidden; <= 0 keeps the normal size.
var strip_sprite_screen_size := 0.0:
	set(value):
		if strip_sprite_screen_size != value:
			strip_sprite_screen_size = value
			queue_redraw()
# Alternative to strip_sprite_screen_size: on-screen px per sprite px while the chrome is hidden
# (> 0 enables). The frame keeps its own size and proportions, and the center of its top
# square sits Unit.RISE sprite px above the cursor, matching how a placed Unit sits in its cell.
var strip_sprite_screen_scale := 0.0:
	set(value):
		if strip_sprite_screen_scale != value:
			strip_sprite_screen_scale = value
			queue_redraw()
var _chrome_tween: Tween = null
const CHROME_FADE_T := 0.15

const PREVIEW_SCALE   := 2.0
const CORNER_RADIUS   := 6.0
const DRAG_THRESHOLD  := 5.0
const BG_COLOR        := Color(0.97, 0.95, 0.90)
const BORDER_COLOR    := Color(0.0, 0.0, 0.0)
const BORDER_WIDTH    := 1.0
const TEXT_COLOR      := Color(0,  0,  0)
const TEXT_COLOR_DIM  := Color(0.0, 0.0, 0.0)
const GOLD_COLOR      := Color(0.949, 0.761, 0.051, 1)
const SEPARATOR_COLOR := Color(0.75, 0.73, 0.68)

const COIN_TEXTURE   := preload("res://assets/icons/coin.png")
const BEAKER_TEXTURE := preload("res://assets/icons/beaker.png")
const WORKER_TEXTURE := preload("res://assets/icons/worker.png")
const LABEL_FONT     := preload("res://assets/game_font.tres")
const DESC_FONT      := preload("res://assets/desc_font.tres")

const FONT_SIZE       := 16
const DESC_FONT_SIZE := 16

const CARD_BG_TEXTURES := {
	"Building": preload("res://assets/cards/building.png"),
	"Unit":     preload("res://assets/cards/unit.png"),
	"Tech":     preload("res://assets/cards/tech.png"),
	"Worker":     preload("res://assets/cards/worker.png"),
}
const UPGRADE_BORDERS := {
	"Building": preload("res://assets/cards/building_upgrade.png"),
	"Unit":     preload("res://assets/cards/unit_upgrade.png"),
}
const CARD_BG_DEFAULT  := preload("res://assets/cards/card3.png")
const CARD_BG_SPRITE   := preload("res://assets/cards/cardbg.png")
# Drawn around a hovered card (hand and shop): 1px bigger than the card on each side.
const CARD_OUTLINE     := preload("res://assets/cards/card_outline.png")
# Unit cards' type badge (card data "type"), drawn over the frame at UNIT_TYPE_ICON_POS.
const UNIT_TYPE_ICONS := {
	"melee":     preload("res://assets/cards/melee.png"),
	"ranged":    preload("res://assets/cards/ranged.png"),
	"siege":     preload("res://assets/cards/siege.png"),
	"gunpowder": preload("res://assets/cards/gunpowder.png"),
	"cavalry":   preload("res://assets/cards/cavalry.png"),
}
const UNIT_TYPE_ICON_POS  := Vector2(5.0, 70.0)
const UNIT_TYPE_ICON_SIZE := Vector2(12.0, 13.0)

const STAT_ICONS := {
	"atk":   preload("res://assets/icons/atk.png"),
	"hp":    preload("res://assets/icons/hp.png"),
	"range": preload("res://assets/icons/range.png"),
	"def":   preload("res://assets/icons/def.png"),
	"speed": preload("res://assets/icons/speed.png"),
}
const STAT_COL1 := ["atk", "def", "hp"]
const STAT_COL2 := ["range", "speed"]

const RESOURCE_ICONS := {
	"food":   preload("res://assets/icons/food.png"),
	"lumber": preload("res://assets/icons/log-icon.png"),
	"horse": preload("res://assets/icons/horse.png"),
	"copper": preload("res://assets/icons/copper.png"),
	"iron":   preload("res://assets/icons/iron.png"),
	"steel":  preload("res://assets/icons/steel.png"),
	"oil":    preload("res://assets/icons/oil.png"),
	"science":    preload("res://assets/icons/beaker.png"),
	"coin":    preload("res://assets/icons/coin.png"),
	"coal":    preload("res://assets/icons/coal.png"),
}

# const RESOURCE_ICONS_8 := {
# 	"food":   preload("res://assets/icons/food8.png"),
# 	"horse": preload("res://assets/icons/horse8.png"),
# 	"copper": preload("res://assets/icons/copper8.png"),
# 	"iron":   preload("res://assets/icons/iron8.png"),
# 	"steel":  preload("res://assets/icons/steel8.png"),
# 	"oil":    preload("res://assets/icons/oil8.png"),
# 	"science":    preload("res://assets/icons/flask8.png")
# 	"coal":    preload("res://assets/icons/coal8.png"),
# }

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
   
func _text(pos: Vector2, s: String, size: int, color: Color, width := -1.0, outline := false, font: Font = null) -> void:
	var f := font if font != null else LABEL_FONT
	var w := width * _k() if width > 0.0 else -1.0
	var p := (pos * _k()).round()
	var fs := _fs(size)
	if outline:
		draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, w, fs, roundi(_k()*4), _chrome(Color.BLACK))
	draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, w, fs, _chrome(color))

# Text width in base units, measured at the scaled font size.
func _text_w(s: String, size: int, font: Font = null) -> float:
	var f := font if font != null else LABEL_FONT
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(size)).x / _k()

func _tex(t: Texture2D, pos: Vector2, size: Vector2) -> void:
	draw_texture_rect(t, Rect2((pos * _k()).round(), (size * _k()).round()), false, _chrome(Color.WHITE))

func _rect(pos: Vector2, size: Vector2, color: Color) -> void:
	draw_rect(Rect2((pos * _k()).round(), (size * _k()).round()), _chrome(color))

# Per-texture cache of outline masks built by _outline_mask_for, shared by every card.
static var _outline_mask_cache: Dictionary = {}

# A white mask, 1px bigger on each side than `tex`, lit wherever a transparent texel
# touches an opaque one. Drawn one texel larger and offset by one, it forms a 1px ring
# hugging the icon's actual (non-transparent) silhouette instead of its bounding rect.
static func _outline_mask_for(tex: Texture2D) -> Texture2D:
	if _outline_mask_cache.has(tex):
		return _outline_mask_cache[tex]
	var src := tex.get_image()
	src.convert(Image.FORMAT_RGBA8)
	var w := src.get_width()
	var h := src.get_height()
	const NEIGHBORS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var mask := Image.create_empty(w + 2, h + 2, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a > 0.0:
				continue
			for d in NEIGHBORS:
				var nx := x + d.x
				var ny := y + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and src.get_pixel(nx, ny).a > 0.0:
					mask.set_pixel(x + 1, y + 1, Color.WHITE)
					break
	var out := ImageTexture.create_from_image(mask)
	_outline_mask_cache[tex] = out
	return out

# 1px outline hugging the opaque pixels of `tex`, drawn around the same pos/size it's shown at with _tex.
# func _icon_outline(tex: Texture2D, pos: Vector2, size: Vector2) -> void:
# 	var mask := _outline_mask_for(tex)
# 	var texel := size / Vector2(tex.get_width(), tex.get_height())
# 	var out_pos := pos - texel
# 	var out_size := size + texel * 2.0
# 	draw_texture_rect(mask, Rect2((out_pos * _k()).round(), (out_size * _k()).round()), false, _chrome(Color.WHITE))

func _chrome(c: Color) -> Color:
	return Color(c, c.a * chrome_alpha)

func is_chrome_visible() -> bool:
	return _chrome_visible

# Fades the frame, text and icons out (false) or back in (true); the main sprite stays
# and moves to center on the grab point while hidden (driven by the same chrome_alpha tween).
func set_chrome_visible(v: bool) -> void:
	if v == _chrome_visible:
		return
	_chrome_visible = v
	if _chrome_tween != null:
		_chrome_tween.kill()
	_chrome_tween = create_tween()
	_chrome_tween.tween_property(self, "chrome_alpha", 1.0 if v else 0.0, CHROME_FADE_T)

# Not faded by chrome_alpha: only the main sprite uses this.
func _tex_region(t: Texture2D, pos: Vector2, size: Vector2, region: Rect2) -> void:
	draw_texture_rect_region(t, Rect2((pos * _k()).round(), (size * _k()).round()), region)

func _draw() -> void:
	if stacked:
		return

	_tex(CARD_BG_SPRITE, Vector2(4,17), Vector2(70.0, 65.0))

	if card_id.is_empty():
		return
	var data: Dictionary = CardData.get_all().get(card_id, {})
	if data.is_empty():
		return

	var type_str: String = CardData.get_type(card_id)

	# Sprite animation
	if _sprite_tex != null:
		var sprite_draw_size := Vector2(64.0, 64.0)
		var _yield_empty: bool = (data.get("yield", {}) as Dictionary).is_empty()
		var sprite_x := 7 # 30.0 if _yield_empty else 50.0
		var sprite_y := 7.0
		var src_x := float(_sprite_frame * _sprite_frame_size.x)
		if type_str == "Unit" or type_str == "Worker":  # 64x80 character sprites
			sprite_draw_size = Vector2(64.0, 80.0)
			sprite_x = 12
			sprite_y = 10
			if type_str == "Worker":
				sprite_x = 4  # the figure (x 24-46 of the frame) centered in the 78-wide card
		# Only the preview plays the spriteRow animation; other cards show frame (0, 0).
		var src_y := float(_sprite_row * _sprite_frame_size.y) if is_preview else 0.0
		var src_rect := Rect2(src_x, src_y, float(_sprite_frame_size.x), float(_sprite_frame_size.y))
		var sprite_pos := Vector2(sprite_x, sprite_y)
		# While the chrome fades out during a drag, glide the sprite to center on the grab point (cursor)
		# and resize it to strip_sprite_screen_size, if set.
		if chrome_alpha < 1.0:
			var t := 1.0 - chrome_alpha
			var strip_size := sprite_draw_size
			var strip_anchor := strip_size / 2.0
			if strip_sprite_screen_scale > 0.0:
				var px := strip_sprite_screen_scale / (global_scale.x * _k())
				strip_size = Vector2(_sprite_frame_size) * px
				strip_anchor = Vector2(strip_size.x, strip_size.x) / 2.0 + Vector2(0.0, Unit.RISE * px)
			elif strip_sprite_screen_size > 0.0:
				var s := strip_sprite_screen_size / (global_scale.x * _k())
				strip_size = Vector2(s, s)
				strip_anchor = strip_size / 2.0
			var cursor_pos := drag_offset / _k() - strip_anchor
			sprite_pos = sprite_pos.lerp(cursor_pos, t)
			sprite_draw_size = sprite_draw_size.lerp(strip_size, t)
		_tex_region(_sprite_tex, sprite_pos, sprite_draw_size, src_rect)

	var type_str_bg: String = CardData.get_type(card_id) if not card_id.is_empty() else ""
	var upgrade := UpgradeData.get_upgrade(upgrade_id) if not upgrade_id.is_empty() else {}
	var tex: Texture2D = (UPGRADE_BORDERS if not upgrade.is_empty() else CARD_BG_TEXTURES).get(type_str_bg, CARD_BG_DEFAULT)
	var tex_size := tex.get_size()
	draw_set_transform(Vector2.ZERO, 0.0, scaled_size() / tex_size)
	draw_texture(tex, Vector2.ZERO, _chrome(Color.WHITE))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var margin     := 5.0
	var text_width := card_size.x - margin 

	# var type_col: Color  = TYPE_COLORS.get(type_str, Color.GRAY)
	var name_str: String = upgrade.get("name", data.get("name", ""))
	_text(Vector2(margin + 1.0, 12.0), name_str.to_upper(), FONT_SIZE, Color.WHITE, text_width, true, DESC_FONT)
	# _text(Vector2(margin, 10.0), name_str.to_upper(), FONT_SIZE, type_col, text_width)
  
	# Unit stat icons
	if type_str == "Unit":
		var stat_icon_size := Vector2(8, 8)
		var stat_y := 19.0
		var sx: float = margin + 5.0
		var sy := stat_y
		for key in STAT_COL1 + STAT_COL2:
			if not data.has(key):
				continue
			_tex(STAT_ICONS[key], Vector2(sx, sy), stat_icon_size)
			# _icon_outline(STAT_ICONS[key], Vector2(sx, sy), stat_icon_size)
			_text(Vector2(sx + stat_icon_size.x + 3.0, sy + 8.0), str(data[key]), FONT_SIZE, TEXT_COLOR, -1, false, DESC_FONT)
			sy += stat_icon_size.y 
		var types := CardData.unit_types(card_id)
		var type_icon: Texture2D = UNIT_TYPE_ICONS.get(types[0] if not types.is_empty() else "")
		if type_icon != null:
			_tex(type_icon, UNIT_TYPE_ICON_POS, UNIT_TYPE_ICON_SIZE)
	elif type_str == "Building":
		var icon_size := Vector2(16.0, 16.0)
		var by := 100.0
		var bx := 47.0
		var yld: Dictionary = data.get("yield", {})
		var yld_per: Dictionary = data.get("yieldPerWorker", {})
		if not yld.is_empty():
			for res_name in yld:
				var tex_icon: Texture2D = RESOURCE_ICONS.get(res_name)
				if tex_icon == null:
					continue
				_tex(tex_icon, Vector2(bx - 19, by - 8), icon_size)
				# _icon_outline(tex_icon, Vector2(bx, by), icon_size)
				_text(Vector2(bx, by), "+" + str(yld[res_name]), FONT_SIZE, Color.BLACK, -1.0, false, DESC_FONT)
		if not yld_per.is_empty():
			# by += icon_size.y + gap
			for res_name in yld_per:
				var tex_icon: Texture2D = RESOURCE_ICONS.get(res_name)
				if tex_icon == null:
					continue
				# _tex(tex_icon, Vector2(bx, by), icon_size)
				_text(Vector2(bx, by + 10.0), "+" + str(yld_per[res_name]) + "/", FONT_SIZE, Color.BLACK, -1.0, false, DESC_FONT)
				_tex(WORKER_TEXTURE, Vector2(bx + 8.0 + 4*str(yld_per[res_name]).length(), by + 3.0), Vector2(8.0, 8.0))
				# _icon_outline(WORKER_TEXTURE, Vector2(bx + icon_size.x + 4.0, by + 10.0), Vector2(8.0, 8.0))

	# Resource cost icons (spent placing the card), one per unit of each resource
	var ux := 22.0
	var uy := 68.0

	if not upgrade.is_empty():
		_text(Vector2(ux + 2.0, uy + 15.0), "UPGRADE", FONT_SIZE, TEXT_COLOR, text_width, false, DESC_FONT)
	elif type_str != "Tech":
		var res_cost: Dictionary = data.get("resourceCost", {})
		if not res_cost.is_empty():
			var icon_size := Vector2(16.0, 16.0)
			var gap := 1.0
			for res_name in res_cost:
				var count: int = int(res_cost[res_name])
				var tex_icon: Texture2D = RESOURCE_ICONS.get(res_name) #if preview_only else RESOURCE_ICONS_8.get(res_name)
				if tex_icon == null:
					continue
				for i in count:
					_tex(tex_icon, Vector2(ux, uy), icon_size)
					ux += icon_size.x + gap
		else:
			_text(Vector2(ux + 2.0, uy + 15.0), "NO COST", FONT_SIZE, TEXT_COLOR, text_width, false, DESC_FONT)

	else:
		# _tex(BEAKER_TEXTURE, Vector2(ux, uy), Vector2(16.0, 16.0))
		_text(Vector2(ux + 2.0, uy + 15.0), "TECHNOLOGY ", FONT_SIZE, TEXT_COLOR, text_width, false, DESC_FONT)

	# Description
	# var desc_str: String = data.get("description", "").to_upper()


	var desc_str: String = CardData.description(card_id)
	if type_str == "Building" and (not data.get("yield", {}).is_empty()):
		desc_str = "Yield:"
	if not upgrade.is_empty():
		desc_str = upgrade["description"]
	var line_height := 8.0
	var desc_font_size := DESC_FONT_SIZE
	var desc_lines := desc_str.split("\n")
	var flat_lines: Array[String] = []
	for raw_line in desc_lines:
		var words := raw_line.split(" ")
		var current := ""
		for word in words:
			var test := (current + " " + word).strip_edges()
			if _text_w(test, desc_font_size, DESC_FONT) <= text_width - 8:
				current = test
			else:
				if current != "":
					flat_lines.append(current)
				current = word
		if current != "":
			flat_lines.append(current)
	var dy := 96.0
	for line in flat_lines:
		_text(Vector2(margin + 1.0, dy), line, desc_font_size, TEXT_COLOR_DIM, -1.0, false, DESC_FONT)
		dy += line_height

	# Sell value, centered above the card (below would be off-screen for hand cards)
	if show_cost:
		var sell_value: int = int(int(data.get("storeCost", 0)) / 2.0)
		var num_str := "%d" % sell_value
		var coin_size := Vector2(16.0, 16.0)
		var total_w := coin_size.x + 3.0 + _text_w(num_str, 10)
		var start_x := (card_size.x - total_w) / 2.0
		var coin_y := -(coin_size.y + 3.0)
		var coin_center_y := coin_y + coin_size.y * 0.5
		var font_size := 16
		# _text(Vector2(start_x - 20.0, coin_center_y + 5.0), "Sell", 14, GOLD_COLOR)
		_tex(COIN_TEXTURE, Vector2(start_x, coin_y), coin_size)
		_text(Vector2(start_x + coin_size.x + 3.0, coin_center_y + 5.0), num_str, font_size, GOLD_COLOR)

	if preview_only:
		var cost: int = int(data.get("storeCost", 0))
		if preview_sell:
			cost = int(cost / 2.0)
		var is_tech := CardData.get_type(card_id) == "Tech" and not preview_sell
		var icon := BEAKER_TEXTURE if is_tech else COIN_TEXTURE
		var cost_color := Color(0.4, 0.78, 1.0, 1) if is_tech else GOLD_COLOR
		var num_str := "%d" % cost
		var coin_size := Vector2(int(16.0/PREVIEW_SCALE), int(16.0/PREVIEW_SCALE) )
		var font_size := int(16.0 / PREVIEW_SCALE)  # 16px on screen after preview scaling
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
		_text(Vector2(start_x + coin_size.x + 2.0, icon_center_y + 2.0), num_str, font_size, cost_color)

	if highlighted:
		var k := scaled_size() / card_size  # the card's draw scale
		var grow: Vector2 = (CARD_OUTLINE.get_size() - card_size) / 2.0
		draw_texture_rect(CARD_OUTLINE, Rect2(-grow * k, CARD_OUTLINE.get_size() * k), false, _chrome(Color.WHITE))
	if stack_count > 1:
		_draw_stack_count()

# "xN" in a dark box with a white border at the top-left, just above the card name (see
# COUNT_LEFT): clear of the cards overlapping a hand card's right side and of a shop card's
# neighbors. Fades with the chrome.
func _draw_stack_count() -> void:
	var s := "x%d" % stack_count
	var text_w := LABEL_FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_FONT_SIZE).x
	var w := maxf(text_w + 6.0, COUNT_H)
	var k := scaled_size().x / card_size.x
	var r := Rect2(Vector2(COUNT_LEFT * k, COUNT_BOTTOM * k - COUNT_H).round(), Vector2(w, COUNT_H).round())
	var center := r.get_center()
	draw_rect(r, _chrome(COUNT_BG))
	draw_rect(r.grow(-0.5), _chrome(COUNT_TEXT), false, 1.0)
	var asc := LABEL_FONT.get_ascent(COUNT_FONT_SIZE)
	var desc := LABEL_FONT.get_descent(COUNT_FONT_SIZE)
	var baseline := roundf(center.y + (asc - desc) / 2.0)
	draw_string(LABEL_FONT, Vector2(r.position.x, baseline), s, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, COUNT_FONT_SIZE, _chrome(COUNT_TEXT))

func _load_sprite() -> void:
	_sprite_tex = null
	_sprite_frames = 0
	_sprite_frame = 0
	_sprite_accum = 0.0
	if card_id.is_empty():
		return
	var data: Dictionary = CardData.get_all().get(card_id, {})
	var path: String = data.get("sprite", "")
	if path.is_empty():
		return
	var tex: Texture2D = load("res://" + path) if not path.begins_with("res://") else load(path)
	if tex == null:
		return
	_sprite_tex = tex
	_sprite_frame_size = CardData.sprite_res(data)
	@warning_ignore("integer_division")  # whole frames only
	_sprite_frames = maxi(1, tex.get_width() / _sprite_frame_size.x)
	_sprite_row = CardData.sprite_row(data)
	_sprite_fps = float(data.get("spriteFPS", SPRITE_FPS))
	set_process(_sprite_frames > 1)

func _ready() -> void:
	_load_sprite()

func _process(delta: float) -> void:
	if _sprite_frames <= 1 or not is_preview:
		return
	_sprite_accum += delta
	var advance := int(_sprite_accum * _sprite_fps)
	if advance > 0:
		_sprite_accum -= float(advance) / _sprite_fps
		_sprite_frame = (_sprite_frame + advance) % _sprite_frames
		queue_redraw()

func _input(event: InputEvent) -> void:
	# A card freed this frame (e.g. just sold) can still get events before deletion
	if preview_only or stacked or is_queued_for_deletion() or not is_visible_in_tree():
		return
	if GameState.input_blocked:
		if _hovered:
			_hovered = false
			mouse_exited.emit()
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
	if preview_only or stacked or is_queued_for_deletion() or not is_visible_in_tree() or GameState.input_blocked:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var local := to_local(event.position)
		var in_card := Rect2(Vector2.ZERO, scaled_size()).has_point(local)
		if event.pressed and in_card:
			if click_to_purchase:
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
