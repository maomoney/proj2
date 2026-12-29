extends HBoxContainer

const FONT_SIZE    := 16
const OUTLINE_SIZE := 4
const GAP_SIZE     := 0    # width of the *Gap spacers between each icon and its label
const ICON_SIZE    := 16   # square size of each *Icon TextureRect
const SPACER_SIZE  := 8   # width of the *Spacer* controls between each icon/label group
const LABEL_Y_OFFSET := 5 # px labels are nudged up to align with icons
const LACK_FLASH_COLOR := Color(1.0, 0.3, 0.3)
const LACK_FLASH_T     := 0.6  # seconds a lacking resource label takes to fade back from red

var _resources_shown := {}  # resource -> [available, total] last written to its label
# resource -> available shown in place of the real value, e.g. counting down as it's sold after
# combat. Lasts as long as this gold row (until the scene changes).
var _available_override := {}

const GAME_FONT := preload("res://assets/game_font.tres")
const TOOLTIP_LAYER      := 15  # above the hand (10), below the menu (20)
const TOOLTIP_OFFSET     := Vector2(16, 16)
const TOOLTIP_FONT_SIZE  := 16
const TOOLTIP_COL_GAP    := 16  # px between the name and amount columns
const TOOLTIP_TITLE_COLOR   := Color.WHITE
const TOOLTIP_SECTION_COLOR := Color(0.65, 0.65, 0.65)
const TOOLTIP_NAME_COLOR    := Color(0.9, 0.9, 0.9)
const TOOLTIP_YIELD_COLOR   := Color(0.45, 0.9, 0.45)
const TOOLTIP_UPKEEP_COLOR  := Color(0.95, 0.4, 0.4)
const TOOLTIP_GOLD_COLOR    := Color(0.949, 0.761, 0.051, 1)
const COIN_TEX := preload("res://assets/icons/coin.png")

var launch_bar: LaunchBar  # down the right side of the screen, on its own layer
# A box left of the launch bar's rocket: hovering it shows this turn's incoming enemies.
var _incoming: Control
const INCOMING_SIZE := 16.0
const INCOMING_GAP := 4.0   # px between the box and the launch bar's left edge (clear of its hover area)
const INCOMING_FILL := Color(0.55, 0.35, 0.15)
const INCOMING_LINE := Color(0.2, 0.12, 0.05)
const INCOMING_KEY := "incoming"  # the tooltip's subject for the box (see _hovered_resource)
var _tooltip: PanelContainer
var _tooltip_grid: GridContainer
var _tooltip_shown := []  # [resource, breakdown, available, total] the tooltip was built for

func _ready() -> void:
	_build_tooltip()
	var launch_layer := CanvasLayer.new()
	add_child(launch_layer)
	launch_bar = LaunchBar.new()
	launch_layer.add_child(launch_bar)
	_add_incoming_icon()
	# Scenes that track their own totals (e.g. shop) overwrite these in their _ready.
	$HpLabel.text      = str(GameState.hp)
	$GoldLabel.text    = str(GameState.gold)
	$ScienceLabel.text = str(GameState.science)
	for child in get_children():
		if child is TextureRect and child.name.ends_with("Icon"):
			child.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
			continue
		if child is Control and child.name.begins_with("Spacer"):
			child.custom_minimum_size = Vector2(SPACER_SIZE, 0)
			continue
		if child is Control and child.name.ends_with("Gap"):
			child.custom_minimum_size.x = GAP_SIZE
			continue
		var label := child as Label
		if label == null:
			continue
		if label.label_settings != null:
			label.label_settings.font_size    = FONT_SIZE
			label.label_settings.outline_size = OUTLINE_SIZE
		else:
			label.add_theme_font_size_override("font_size", FONT_SIZE)
			label.add_theme_constant_override("outline_size", OUTLINE_SIZE)

# Resource labels show "available/total": what's left after upkeep, out of the town's total yield.
func _process(_delta: float) -> void:
	var avail := GameState.available_resources()
	for r: String in _available_override:
		avail[r] = _available_override[r]
	var total := GameState.total_yield()
	for r in GameState.RESOURCES:
		var shown := [avail[r], total[r]]
		if _resources_shown.get(r) == shown:
			continue
		_resources_shown[r] = shown
		resource_label(r).text = "%d/%d" % shown
	_update_tooltip(avail, total)

# Counts resource r's available amount on its label down to 0 over duration seconds; it then
# stays at 0 while this gold row lives.
func count_down_resource(r: String, duration: float) -> Tween:
	var from: int = GameState.available_resources()[r]
	_available_override[r] = from
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: _available_override[r] = roundi(v), float(from), 0.0, duration)
	return tw

# Counts the gold label from one value to another over duration seconds.
func count_gold(from: int, to: int, duration: float) -> Tween:
	return _count_label($GoldLabel, from, to, duration)

# Counts the HP label from one value to another over duration seconds.
func count_hp(from: int, to: int, duration: float) -> Tween:
	return _count_label($HpLabel, from, to, duration)

# Counts the science label from one value to another over duration seconds.
func count_science(from: int, to: int, duration: float) -> Tween:
	return _count_label($ScienceLabel, from, to, duration)

func _count_label(label: Label, from: int, to: int, duration: float) -> Tween:
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: label.text = str(roundi(v)), float(from), float(to), duration)
	return tw

# Flashes the labels of the given resources red, e.g. when a placement lacks them.
func flash_resources(resources: Array[String]) -> void:
	for r in resources:
		var label := resource_label(r)
		label.modulate = LACK_FLASH_COLOR
		label.create_tween().tween_property(label, "modulate", Color.WHITE, LACK_FLASH_T) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

# Label of a resource, or of currency "gold"/"science".
func resource_label(r: String) -> Label:
	return get_node(r.capitalize() + "Label") as Label

func resource_icon(r: String) -> TextureRect:
	return get_node(("Coin" if r == "gold" else r.capitalize()) + "Icon") as TextureRect

# The incoming enemies box, bottom-aligned with the launch bar's rocket, INCOMING_GAP left of the
# bar itself, so it doesn't overlap the bar's hover area (the whole bar width, see LaunchBar).
func _add_incoming_icon() -> void:
	_incoming = Control.new()
	_incoming.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_incoming.anchor_top = 1.0
	_incoming.anchor_bottom = 1.0
	_incoming.offset_right = -INCOMING_GAP
	_incoming.offset_left = _incoming.offset_right - INCOMING_SIZE
	_incoming.offset_top = -INCOMING_SIZE
	_incoming.offset_bottom = 0.0
	_incoming.draw.connect(_draw_incoming)
	launch_bar.add_child(_incoming)

# A crate: filled, outlined, with a plank across its middle and a brace corner to corner.
func _draw_incoming() -> void:
	var r := Rect2(Vector2.ZERO, Vector2(INCOMING_SIZE, INCOMING_SIZE))
	_incoming.draw_rect(r, INCOMING_FILL)
	var inner := r.grow(-2.0)
	_incoming.draw_line(Vector2(inner.position.x, r.get_center().y), Vector2(inner.end.x, r.get_center().y), INCOMING_LINE, 1.0)
	_incoming.draw_line(inner.position, inner.end, INCOMING_LINE, 1.0)
	_incoming.draw_rect(r.grow(-0.5), INCOMING_LINE, false, 1.0)
	_incoming.draw_rect(inner.grow(-0.5), INCOMING_LINE, false, 1.0)

# Resource or currency whose icon or label is under the mouse, INCOMING_KEY for the incoming
# enemies box, or "".
func _hovered_resource() -> String:
	if GameState.input_blocked:
		return ""
	var mouse := get_global_mouse_position()
	if _incoming.get_global_rect().has_point(mouse):
		return INCOMING_KEY
	for r in GameState.CURRENCY_KEYS.keys() + GameState.RESOURCES:
		if resource_icon(r).get_global_rect().merge(resource_label(r).get_global_rect()).has_point(mouse):
			return r
	return ""

func _build_tooltip() -> void:
	var layer := CanvasLayer.new()
	layer.layer = TOOLTIP_LAYER
	add_child(layer)
	_tooltip = PanelContainer.new()
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.visible = false
	layer.add_child(_tooltip)
	_tooltip_grid = GridContainer.new()
	_tooltip_grid.columns = 2
	_tooltip_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_grid.add_theme_constant_override("h_separation", TOOLTIP_COL_GAP)
	_tooltip.add_child(_tooltip_grid)

# Shows the hovered resource's yield and upkeep by card type next to the cursor.
func _update_tooltip(avail: Dictionary, total: Dictionary) -> void:
	var r := _hovered_resource()
	_tooltip.visible = r != ""
	if r == "":
		_tooltip_shown = []
		return
	if r == INCOMING_KEY:
		# Worked out once per hover (it's a dice roll's worth of work).
		if _tooltip_shown.is_empty() or _tooltip_shown[0] != INCOMING_KEY:
			_tooltip_shown = [INCOMING_KEY]
			_fill_incoming_tooltip(GameState.incoming_enemies())
	else:
		var breakdown := GameState.resource_breakdown(r)
		var currency := GameState.CURRENCY_KEYS.has(r)
		var key := [r, breakdown] + ([GameState.turn_yield(r)] if currency else [avail[r], total[r]])
		if key != _tooltip_shown:
			_tooltip_shown = key
			if currency:
				_fill_currency_tooltip(r, breakdown)
			else:
				_fill_tooltip(r, breakdown, avail[r], total[r])
	# Keep it on screen near the cursor.
	var tip_size := _tooltip.get_combined_minimum_size()
	var view := get_viewport_rect().size
	var pos := get_global_mouse_position() + TOOLTIP_OFFSET
	_tooltip.position = Vector2(minf(pos.x, view.x - tip_size.x), minf(pos.y, view.y - tip_size.y))
	_tooltip.size = tip_size

func _fill_tooltip(r: String, breakdown: Dictionary, avail: int, total: int) -> void:
	_clear_tooltip()
	_tooltip_row(r.capitalize(), TOOLTIP_TITLE_COLOR, "%d/%d available" % [avail, total], TOOLTIP_TITLE_COLOR)
	_tooltip_sections(breakdown)
	# "Sell value: available (x value): (coin) total", what the surplus fetches after combat.
	var surplus := maxi(avail, 0)
	var value := GameState.sell_value(r)
	_tooltip_grid.add_child(_tooltip_label("Sell value:", TOOLTIP_SECTION_COLOR, HORIZONTAL_ALIGNMENT_LEFT))
	_tooltip_grid.add_child(_tooltip_gold("%d (x%d)" % [surplus, value], surplus * value))

# Gold or science: what's gained per turn, from the base yield and buildings, less upkeep.
func _fill_currency_tooltip(r: String, breakdown: Dictionary) -> void:
	_clear_tooltip()
	var per_turn := GameState.turn_yield(r)
	_tooltip_row(r.capitalize(), TOOLTIP_TITLE_COLOR, ("%+d" if per_turn != 0 else "%d") % per_turn + " per turn", TOOLTIP_TITLE_COLOR)
	_tooltip_sections(breakdown, GameState.base_yield(r))

# The coming battle's enemies: how many in all, then a row per unit type with its count.
func _fill_incoming_tooltip(counts: Dictionary) -> void:
	_clear_tooltip()
	var total := 0
	for id: String in counts:
		total += int(counts[id])
	_tooltip_row("Incoming enemies", TOOLTIP_TITLE_COLOR, str(total), TOOLTIP_TITLE_COLOR)
	for id: String in counts:
		var unit_name: String = CardData.UNITS.get(id, {}).get("name", id)
		_tooltip_row("  " + unit_name, TOOLTIP_NAME_COLOR, "x%d" % int(counts[id]), TOOLTIP_UPKEEP_COLOR)

func _clear_tooltip() -> void:
	for child in _tooltip_grid.get_children():
		_tooltip_grid.remove_child(child)
		child.queue_free()

# Yield and upkeep sections, a row per card type; a base yield, if given, leads the yields.
func _tooltip_sections(breakdown: Dictionary, base := 0) -> void:
	var all := CardData.get_all()
	for section in [["yield", "Yield", "+", TOOLTIP_YIELD_COLOR], ["upkeep", "Upkeep", "-", TOOLTIP_UPKEEP_COLOR]]:
		var rows: Array = breakdown[section[0]]
		var with_base: bool = section[0] == "yield" and base != 0
		if rows.is_empty() and not with_base:
			continue
		_tooltip_row(section[1], TOOLTIP_SECTION_COLOR, "", TOOLTIP_SECTION_COLOR)
		if with_base:
			_tooltip_row("  Base", TOOLTIP_NAME_COLOR, "+%d" % base, section[3])
		for row: Dictionary in rows:
			var title: String = all.get(row["card_id"], {}).get("name", row["card_id"])
			if row["count"] > 1:
				title += " x%d" % row["count"]
			_tooltip_row("  " + title, TOOLTIP_NAME_COLOR, section[2] + str(row["amount"]), section[3])
	if breakdown["yield"].is_empty() and breakdown["upkeep"].is_empty() and base == 0:
		_tooltip_row("No yield or upkeep", TOOLTIP_SECTION_COLOR, "", TOOLTIP_SECTION_COLOR)

func _tooltip_row(left: String, left_color: Color, right: String, right_color: Color) -> void:
	_tooltip_grid.add_child(_tooltip_label(left, left_color, HORIZONTAL_ALIGNMENT_LEFT))
	_tooltip_grid.add_child(_tooltip_label(right, right_color, HORIZONTAL_ALIGNMENT_RIGHT))

# Right-aligned "prefix (coin) amount", the amount in gold.
func _tooltip_gold(prefix: String, amount: int) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 4)
	hb.add_child(_tooltip_label(prefix, TOOLTIP_NAME_COLOR, HORIZONTAL_ALIGNMENT_RIGHT))
	var icon := TextureRect.new()
	icon.texture = COIN_TEX
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(icon)
	hb.add_child(_tooltip_label(str(amount), TOOLTIP_GOLD_COLOR, HORIZONTAL_ALIGNMENT_RIGHT))
	return hb

func _tooltip_label(text: String, color: Color, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", GAME_FONT)
	label.add_theme_font_size_override("font_size", TOOLTIP_FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", OUTLINE_SIZE)
	return label

func _notification(what: int) -> void:
	# HBoxContainer re-sorts children's positions on its own; nudge labels
	# up every time it does so the offset isn't overwritten.
	if what == NOTIFICATION_SORT_CHILDREN:
		for child in get_children():
			if child is Label:
				child.position.y -= LABEL_Y_OFFSET
