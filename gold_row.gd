extends HBoxContainer

const FONT_SIZE    := 16
const OUTLINE_SIZE := 4
# The row's children sit flush (no container separation): these set every space in it.
const GAP_SIZE     := 3    # width of the *Gap spacers between each icon and its label
const ICON_SIZE    := 16   # square size of each *Icon TextureRect
const SPACER_SIZE  := 10   # width of the *Spacer* controls between each icon/label group
const LABEL_Y_OFFSET := 5 # px labels are nudged up to align with icons
const LACK_FLASH_COLOR := Color(1.0, 0.3, 0.3)
const LACK_FLASH_T     := 0.6  # seconds a lacking resource label takes to fade back from red

var _resources_shown := {}  # resource -> stockpile last written to its label

# Population and settlement size (see GameState.population, settlement): each a counter just
# before the resource whose offer price it sets, population before Food (units and workers),
# the settlement before Lumber (buildings). Every resource with an offer (see GameState.OFFERS)
# has a bar along its label's foot, filling toward that offer.
const POPULATION_TEX := preload("res://assets/icons/population.png")
const SETTLEMENT_TEX := preload("res://assets/icons/settlement.png")
const PROGRESS_KEYS: Dictionary[String, String] = {"population": "food", "settlement": "lumber"}  # -> the resource after it
const PAIR_GAP := 4      # px between a counter and its resource (SPACER_SIZE between groups)
const BAR_H := 2.0
const BAR_MIN_W := 18.0  # an offer resource's label's least width, so its bar has some length
const BAR_BG := Color(0, 0, 0, 0.6)
const BAR_FILL: Dictionary[String, Color] = {"food": Color(0.55, 0.85, 0.35), "lumber": Color(0.8, 0.6, 0.35),
	"horse": Color(0.85, 0.75, 0.6), "copper": Color(0.9, 0.55, 0.3)}
var _bars := {}  # offer resource -> Control: the bar under its label
var _counters_shown := {}  # population/settlement -> its label text last shown
var _fill_shown := {}  # offer resource -> its bar's fill last shown (0..1)

const GAME_FONT := preload("res://assets/game_font.tres")
const TOOLTIP_LAYER      := 15  # above the hand (10), below the menu (20)
const TOOLTIP_OFFSET     := Vector2(16, 16)
const TOOLTIP_FONT_SIZE  := 16
const TOOLTIP_COL_GAP    := 16  # px between the name and amount columns
const TOOLTIP_TITLE_COLOR   := Color.WHITE
const TOOLTIP_SECTION_COLOR := Color(0.65, 0.65, 0.65)
const TOOLTIP_NAME_COLOR    := Color(0.9, 0.9, 0.9)
const TOOLTIP_YIELD_COLOR   := Color(0.45, 0.9, 0.45)
const TOOLTIP_ENEMY_COLOR   := Color(0.95, 0.4, 0.4)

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
var _tooltip_shown := []  # [resource, breakdown, stockpile or per-turn yield] the tooltip was built for

func _ready() -> void:
	add_theme_constant_override("separation", 0)
	_build_tooltip()
	var launch_layer := CanvasLayer.new()
	add_child(launch_layer)
	launch_bar = LaunchBar.new()
	launch_layer.add_child(launch_bar)
	_add_incoming_icon()
	_add_track_counters()
	_add_progress_counters()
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
	for t: String in UpgradeData.TRACKS:  # a track's resources sit close behind its counter
		for r: String in UpgradeData.TRACKS[t]["resources"]:
			_spacer_before(resource_icon(r)).custom_minimum_size.x = PAIR_GAP

# Resource labels show the stockpile; population and settlement their size and progress.
func _process(_delta: float) -> void:
	var stock := GameState.available_resources()
	for r in GameState.RESOURCES:
		if _resources_shown.get(r) == stock[r]:
			continue
		_resources_shown[r] = stock[r]
		resource_label(r).text = str(stock[r])
	_update_tracks(stock)
	var hand := _hand()
	for key: String in PROGRESS_KEYS:
		var text: String = str(GameState.population(hand)["total"]) if key == "population" else GameState.settlement(hand)["name"]
		if _counters_shown.get(key) != text:
			_counters_shown[key] = text
			resource_label(key).text = text
	for r: String in _bars:
		var price := GameState.offer_threshold(r)
		_bars[r].visible = price > 0  # every upgrade bought: nothing to fill toward
		var fill := clampf(float(stock[r]) / maxf(1.0, price), 0.0, 1.0)
		if _fill_shown.get(r) != fill:
			_fill_shown[r] = fill
			_bars[r].queue_redraw()
	_update_tooltip(stock)

# The cards in hand: the scene's own hand while it keeps one (the shop's only reaches
# GameState on leaving), else GameState's.
func _hand() -> Array:
	var scene := get_tree().current_scene
	var hand: Object = scene.get("_hand") if scene != null else null
	if hand != null and hand.has_method("all_cards"):
		return hand.call("all_cards")
	return GameState.hand_cards

# The upgrade tracks (see UpgradeData): after Lumber, a group per track, its counter (icon, and
# upgrades owned of all, e.g. "2/9") then its resources in era order, PAIR_GAP apart. A track's
# resources show only once the town makes or holds them (see GameState.has_resource), the
# track once any of them shows.
func _add_track_counters() -> void:
	var at := $LumberLabel.get_index() + 1
	for t: String in UpgradeData.TRACKS:
		var spacer := Control.new()
		spacer.name = "Spacer" + t.capitalize()
		var icon: TextureRect = $FoodIcon.duplicate()
		icon.name = t.capitalize() + "Icon"
		icon.texture = UpgradeData.TRACKS[t]["icon"]
		var gap: Control = $FoodGap.duplicate()
		gap.name = t.capitalize() + "Gap"
		var label: Label = $FoodLabel.duplicate()
		label.name = t.capitalize() + "Label"
		var nodes: Array[Control] = [spacer, icon, gap, label]
		for r: String in UpgradeData.TRACKS[t]["resources"]:
			nodes.append_array(_group_of(r))
		for node in nodes:
			if node.get_parent() == null:
				add_child(node)
			move_child(node, at)
			at += 1

# Resource r's nodes in the row: its spacer, icon, gap and label.
func _group_of(r: String) -> Array[Control]:
	var icon := resource_icon(r)
	return [_spacer_before(icon), icon, get_node(r.capitalize() + "Gap"), resource_label(r)]

func _spacer_before(icon: Control) -> Control:
	return get_child(icon.get_index() - 1)

# Shows each track's resources the town has, the track if any, with its upgrades owned.
func _update_tracks(_stock: Dictionary) -> void:
	for t: String in UpgradeData.TRACKS:
		var any := false
		for r: String in UpgradeData.TRACKS[t]["resources"]:
			var shown := GameState.has_resource(r)
			any = any or shown
			for node in _group_of(r):
				node.visible = shown
		for part in ["Spacer" + t.capitalize(), t.capitalize() + "Icon", t.capitalize() + "Gap", t.capitalize() + "Label"]:
			(get_node(part) as Control).visible = any
		var owned := 0
		var total := 0
		for r: String in UpgradeData.TRACKS[t]["resources"]:
			total += UpgradeData.of_resource(r).size()
			owned += UpgradeData.of_resource(r).size() - GameState.upgrade_options(r).size()
		var text := "%d/%d" % [owned, total]
		if resource_label(t).text != text:
			resource_label(t).text = text

# The population and settlement counters, each built like a resource's (icon, gap, label) just
# before its resource's icon, PAIR_GAP apart; and the offer resources' bars.
func _add_progress_counters() -> void:
	for key: String in PROGRESS_KEYS:
		var icon: TextureRect = $FoodIcon.duplicate()
		icon.name = key.capitalize() + "Icon"
		icon.texture = POPULATION_TEX if key == "population" else SETTLEMENT_TEX
		var gap: Control = $FoodGap.duplicate()
		gap.name = key.capitalize() + "Gap"
		var label: Label = $FoodLabel.duplicate()
		label.name = key.capitalize() + "Label"
		var pair_gap := Control.new()
		pair_gap.name = key.capitalize() + "Pair"  # not named "*Gap": _ready would size it as one
		pair_gap.custom_minimum_size.x = PAIR_GAP
		var at := resource_icon(PROGRESS_KEYS[key]).get_index()
		for node: Control in [icon, gap, label, pair_gap]:
			add_child(node)
			move_child(node, at)
			at += 1
	for r: String in GameState.OFFERS.keys() + UpgradeData.resources():
		var label := resource_label(r)
		label.custom_minimum_size.x = BAR_MIN_W
		var bar := Control.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_top = 1.0
		bar.anchor_bottom = 1.0
		bar.anchor_right = 1.0
		bar.offset_top = -BAR_H - 1.0
		bar.offset_bottom = -1.0
		bar.draw.connect(_draw_bar.bind(bar, r))
		label.add_child(bar)
		_bars[r] = bar

func _draw_bar(bar: Control, r: String) -> void:
	var fill: float = _fill_shown.get(r, 0.0)
	var rect := Rect2(Vector2.ZERO, bar.size)
	bar.draw_rect(rect, BAR_BG)
	if fill > 0.0:
		bar.draw_rect(Rect2(rect.position, Vector2(roundf(rect.size.x * fill), rect.size.y)), BAR_FILL.get(r, Color.WHITE))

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

# Resource or currency whose icon or label is under the mouse, "population" or "settlement"
# for those counters, INCOMING_KEY for the incoming enemies box, or "".
func _hovered_resource() -> String:
	if GameState.input_blocked:
		return ""
	var mouse := get_global_mouse_position()
	if _incoming.get_global_rect().has_point(mouse):
		return INCOMING_KEY
	for r in GameState.CURRENCY_KEYS.keys() + PROGRESS_KEYS.keys() + UpgradeData.TRACKS.keys() + GameState.RESOURCES:
		if not resource_icon(r).is_visible_in_tree():
			continue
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

# Shows the hovered resource's stockpile and yield by card type next to the cursor.
func _update_tooltip(stock: Dictionary) -> void:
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
	elif PROGRESS_KEYS.has(r):
		var key := [r, _counters_shown.get(r), stock[PROGRESS_KEYS[r]], GameState.offer_threshold(PROGRESS_KEYS[r])]
		if key != _tooltip_shown:
			_tooltip_shown = key
			_fill_progress_tooltip(r, stock[PROGRESS_KEYS[r]])
	elif UpgradeData.TRACKS.has(r):
		var key := [r, GameState.upgrades.size(), stock]
		if key != _tooltip_shown:
			_tooltip_shown = key
			_fill_track_tooltip(r, stock)
	else:
		var breakdown := GameState.resource_breakdown(r)
		var currency := GameState.CURRENCY_KEYS.has(r)
		var key := [r, breakdown, GameState.turn_yield(r) if currency else stock[r]]
		if key != _tooltip_shown:
			_tooltip_shown = key
			if currency:
				_fill_currency_tooltip(r, breakdown)
			else:
				_fill_tooltip(r, breakdown, stock[r])
	# Keep it on screen near the cursor.
	var tip_size := _tooltip.get_combined_minimum_size()
	var view := get_viewport_rect().size
	var pos := get_global_mouse_position() + TOOLTIP_OFFSET
	_tooltip.position = Vector2(minf(pos.x, view.x - tip_size.x), minf(pos.y, view.y - tip_size.y))
	_tooltip.size = tip_size

# A resource: how much is stored, then what's added to it each peace turn (battle turns yield
# nothing), by card type.
func _fill_tooltip(r: String, breakdown: Dictionary, stock: int) -> void:
	_clear_tooltip()
	_tooltip_row(r.capitalize(), TOOLTIP_TITLE_COLOR, "%d stored" % stock, TOOLTIP_TITLE_COLOR)
	var per_turn: int = GameState.total_yield()[r]
	_tooltip_row("Per peace turn", TOOLTIP_SECTION_COLOR, "%+d" % per_turn if per_turn != 0 else "0", TOOLTIP_YIELD_COLOR)
	if GameState.OFFERS.has(r):  # see GameState.OFFERS
		_tooltip_row("%s offer at" % GameState.OFFERS[r]["kind"], TOOLTIP_SECTION_COLOR,
			str(GameState.offer_threshold(r)), TOOLTIP_TITLE_COLOR)
	elif UpgradeData.PRICES.has(r):  # see UpgradeData
		var price := GameState.upgrade_price(r)
		_tooltip_row("Next upgrade at" if price > 0 else "Every upgrade bought", TOOLTIP_SECTION_COLOR,
			str(price) if price > 0 else "", TOOLTIP_TITLE_COLOR)
	_tooltip_sections(breakdown)

# Gold or science: what's gained per turn, from the base yield and buildings.
func _fill_currency_tooltip(r: String, breakdown: Dictionary) -> void:
	_clear_tooltip()
	var per_turn := GameState.turn_yield(r)
	_tooltip_row(r.capitalize(), TOOLTIP_TITLE_COLOR, ("%+d" if per_turn != 0 else "%d") % per_turn + " per peace turn", TOOLTIP_TITLE_COLOR)
	_tooltip_sections(breakdown, GameState.base_yield(r))

# Population: its units and workers, then the Food toward the next unit or worker offer and
# what each person adds to it. Settlement: its size and buildings, the Lumber toward the next
# building offer, and the next size.
func _fill_progress_tooltip(key: String, stock: int) -> void:
	_clear_tooltip()
	var r := PROGRESS_KEYS[key]
	var price := GameState.offer_threshold(r)
	var hand := _hand()
	if key == "population":
		var pop := GameState.population(hand)
		_tooltip_row("Population", TOOLTIP_TITLE_COLOR, str(pop["total"]), TOOLTIP_TITLE_COLOR)
		_tooltip_row("  Units", TOOLTIP_NAME_COLOR, str(pop["units"]), TOOLTIP_NAME_COLOR)
		_tooltip_row("  Workers", TOOLTIP_NAME_COLOR, str(pop["workers"]), TOOLTIP_NAME_COLOR)
		_tooltip_row("Next unit or worker", TOOLTIP_SECTION_COLOR, "%d / %d Food" % [stock, price], TOOLTIP_YIELD_COLOR)
		_tooltip_row("  +%d Food per person" % GameState.FOOD_PER_PERSON, TOOLTIP_SECTION_COLOR, "", TOOLTIP_SECTION_COLOR)
	else:
		var s := GameState.settlement(hand)
		_tooltip_row(s["name"], TOOLTIP_TITLE_COLOR, "%d buildings" % s["count"], TOOLTIP_TITLE_COLOR)
		_tooltip_row("Next building", TOOLTIP_SECTION_COLOR, "%d / %d Lumber" % [stock, price], TOOLTIP_YIELD_COLOR)
		var next: Dictionary = s["next"]
		if not next.is_empty():
			_tooltip_row("  %s at %d buildings" % [next["name"], next["buildings"]], TOOLTIP_SECTION_COLOR,
				"%d Lumber" % next["lumber"], TOOLTIP_SECTION_COLOR)

# An upgrade track: its name and upgrades owned, then per resource its stock toward its next
# upgrade, and the upgrades owned under it; then its track bonuses: those owned, and what the
# next one needs (upgrades owned, then its price).
func _fill_track_tooltip(t: String, stock: Dictionary) -> void:
	_clear_tooltip()
	var track: Dictionary = UpgradeData.TRACKS[t]
	_tooltip_row(track["name"], TOOLTIP_TITLE_COLOR, resource_label(t).text + " upgrades", TOOLTIP_TITLE_COLOR)
	for r: String in track["resources"]:
		var price := GameState.upgrade_price(r)
		_tooltip_row(r.capitalize(), TOOLTIP_SECTION_COLOR, "%d / %d" % [stock[r], price] if price > 0 else "done", TOOLTIP_YIELD_COLOR)
		for id in UpgradeData.of_resource(r):
			if GameState.upgrades.has(id):
				_tooltip_row("  " + UpgradeData.UPGRADES[id]["name"], TOOLTIP_NAME_COLOR, "", TOOLTIP_NAME_COLOR)
	_tooltip_row("Track bonuses", TOOLTIP_SECTION_COLOR, "", TOOLTIP_SECTION_COLOR)
	for b: Dictionary in UpgradeData.TRACK_BONUSES[t]:
		if GameState.upgrades.has(b["id"]):
			_tooltip_row("  " + b["name"], TOOLTIP_NAME_COLOR, "", TOOLTIP_NAME_COLOR)
	var next := GameState.next_track_bonus(t)
	if not next.is_empty():
		_tooltip_row("  Next: " + next["name"], TOOLTIP_SECTION_COLOR,
			"%d / %d upgrades" % [GameState.track_count(t), int(next["needs"])], TOOLTIP_YIELD_COLOR)
		var price: Dictionary = next["price"]
		for r: String in price:
			_tooltip_row("    " + r.capitalize(), TOOLTIP_NAME_COLOR, "%d / %d" % [int(stock.get(r, 0)), int(price[r])], TOOLTIP_YIELD_COLOR)

# The coming battle's enemies: how many in all, then a row per unit type with its count.
func _fill_incoming_tooltip(counts: Dictionary) -> void:
	_clear_tooltip()
	var total := 0
	for id: String in counts:
		total += int(counts[id])
	_tooltip_row("Incoming enemies", TOOLTIP_TITLE_COLOR, str(total), TOOLTIP_TITLE_COLOR)
	var left := GameState.turns_until_combat()
	_tooltip_row("  Turn %d" % GameState.next_combat_turn(), TOOLTIP_SECTION_COLOR,
		"this turn" if left == 0 else "in %d turn%s" % [left, "" if left == 1 else "s"], TOOLTIP_SECTION_COLOR)
	for id: String in counts:
		var unit_name: String = CardData.UNITS.get(id, {}).get("name", id)
		_tooltip_row("  " + unit_name, TOOLTIP_NAME_COLOR, "x%d" % int(counts[id]), TOOLTIP_ENEMY_COLOR)

func _clear_tooltip() -> void:
	for child in _tooltip_grid.get_children():
		_tooltip_grid.remove_child(child)
		child.queue_free()

# The yield section, a row per card type; a base yield, if given, leads it.
func _tooltip_sections(breakdown: Dictionary, base := 0) -> void:
	var all := CardData.get_all()
	var rows: Array = breakdown["yield"]
	if rows.is_empty() and base == 0:
		_tooltip_row("No yield", TOOLTIP_SECTION_COLOR, "", TOOLTIP_SECTION_COLOR)
		return
	_tooltip_row("Yield", TOOLTIP_SECTION_COLOR, "", TOOLTIP_SECTION_COLOR)
	if base != 0:
		_tooltip_row("  Base", TOOLTIP_NAME_COLOR, "+%d" % base, TOOLTIP_YIELD_COLOR)
	for row: Dictionary in rows:
		var title: String = all.get(row["card_id"], {}).get("name", row["card_id"])
		if row["count"] > 1:
			title += " x%d" % row["count"]
		_tooltip_row("  " + title, TOOLTIP_NAME_COLOR, "+" + str(row["amount"]), TOOLTIP_YIELD_COLOR)

func _tooltip_row(left: String, left_color: Color, right: String, right_color: Color) -> void:
	_tooltip_grid.add_child(_tooltip_label(left, left_color, HORIZONTAL_ALIGNMENT_LEFT))
	_tooltip_grid.add_child(_tooltip_label(right, right_color, HORIZONTAL_ALIGNMENT_RIGHT))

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
