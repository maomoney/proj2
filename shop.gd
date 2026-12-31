extends Node2D

const CARD_SCRIPT := preload("res://card.gd")
const REFRESH_COST_INITIAL = 2
# Each deal guarantees a building or worker (building at these odds) and a unit or tech
# (unit at these odds); see _spawn_cards.
const TOWN_GUARANTEE_BUILDING_ODDS := 0.5
const ARMY_GUARANTEE_UNIT_ODDS := 0.5
# Each paid refresh multiplies the cost by this, rounded down (2, 3, 4, 6, 9, 13, ...).
const REFRESH_COST_GROWTH := 2
# Unit cards are dealt as a stack of this many (shown "x3"); each purchase buys one.
const UNIT_STACK_SIZE := 3


const CARD_WIDTH := 78.0
const CARD_SPACING    := 79.0
const CARD_ROW_Y      := 50.0  # top of the shop's cards

const SHOP_TWEEN_T  := 0.1
const COST_LABEL_OFFSET_Y := 120.0  # below the card's bottom edge 
const COST_LABEL_HEIGHT   := 20.0
const COST_LABEL_WIDTH    := 50.0   # background rect width, centered under the card
const COST_LABEL_BG_COLOR := Color(0.12, 0.12, 0.12, 0.85)
const COST_LABEL_COLOR    := Color(0.949, 0.761, 0.051, 1)
const COST_LABEL_NO_AFFORD_COLOR := Color(0.9, 0.25, 0.25, 1)
const COST_LABEL_FONT_SIZE := 16
const COIN_TEXTURE        := preload("res://assets/icons/coin.png")
const BEAKER_TEXTURE      := preload("res://assets/icons/beaker.png")
const LABEL_FONT          := preload("res://assets/game_font.tres")
const SCIENCE_LABEL_COLOR := Color(0.4, 0.78, 1.0, 1)

var card_count := 3 # cards offered in the shop each turn, before techs' additionalCards (see _shop_size)
var cards: Array[Node2D] = []
var _hand: HandManager
var _leaving := false
var _shop_card_hovered: Node2D = null
var techs_researched: Array[String] = []
var _shop_hover_preview: Node2D = null
var gold := GameState.STARTING_GOLD  # both set from GameState in _ready
var science := GameState.STARTING_SCIENCE
var _displayed_gold := 0.0
var _displayed_science := 0.0
var _gold_tween: Tween
var _science_tween: Tween
var refresh_cost := REFRESH_COST_INITIAL
# Free refreshes left this turn (from Temples); used before paid ones, and don't raise the cost.
var free_refreshes := 0
var _policy_picker: PolicyPicker = null  # open while a policy is to be chosen
# Refresh button contents: "Refresh", then a coin and the cost (or "Refresh (N free)" alone).
var _refresh_label: Label
var _refresh_coin: TextureRect
var _refresh_cost: Label
var _top_layer: CanvasLayer
var _sell_drop_zone: ColorRect

# Background gradient, top to bottom (see GradientBackground): lamplit timber.
const BG_TOP := Color(0.20, 0.14, 0.12)
const BG_BOTTOM := Color(0.42, 0.30, 0.22)

func _ready() -> void:
	GradientBackground.add_to(self, BG_TOP, BG_BOTTOM)
	_top_layer = CanvasLayer.new()
	_top_layer.layer = 10
	add_child(_top_layer)

	var vp := get_viewport_rect().size
	_sell_drop_zone = ColorRect.new()
	_sell_drop_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sell_drop_zone.color = Color(0.9, 0.2, 0.1, 0.25)
	_sell_drop_zone.size = Vector2(vp.x, vp.y / 2.0)
	_sell_drop_zone.position = Vector2(0.0, 0.0)
	_sell_drop_zone.z_index = -1
	add_child(_sell_drop_zone)
	_sell_drop_zone.hide()

	_hand = HandManager.new()
	_hand.setup(self, _top_layer, _sell_drop_zone)
	_hand.sell_requested.connect(_sell_hand_card)
	_hand.card_drag_started.connect(func() -> void: $UI/TitleRow/RefreshButton.disabled = true)
	_hand.card_drag_ended.connect(func() -> void: $UI/TitleRow/RefreshButton.disabled = false)
	_build_refresh_button()
	_hand.preview_left = true  # like the town's and battlefield's
	$UI/GoldRow.launch_bar.collapsible = true  # opens on hover, clear of the shop's cards

	# Load from GameState (set by town or save/load)
	free_refreshes    = GameState.free_refreshes()
	gold              = GameState.gold
	science           = GameState.science
	techs_researched.assign(GameState.techs_researched)
	_hand.hand_cards.assign(GameState.hand_cards)

	if GameState.should_load_save:
		GameState.should_load_save = false
		var state := GameState.load_game()
		gold = state.get("gold", gold)
		science = state.get("science", science)
		_hand.hand_cards.assign(state.get("hand_cards", _hand.hand_cards))
		techs_researched.assign(GameState.techs_researched)
		if GameState.shop_refresh_cost > 0:
			refresh_cost = GameState.shop_refresh_cost
		if GameState.shop_free_refreshes >= 0:
			free_refreshes = GameState.shop_free_refreshes
		# The saved shop's card ids, in order; spawned cards are laid out by index. An empty
		# shop (all bought) stays empty.
		var card_ids: Array = state.get("cards", [])
		var card_counts: Array = state.get("card_counts", [])
		_spawn_cards(card_ids.size())
		for i in cards.size():
			if i < card_ids.size():
				cards[i].card_id  = card_ids[i]
				# Saves from before stacks: one of each.
				cards[i].stack_count = int(card_counts[i]) if i < card_counts.size() else 1
				cards[i].queue_redraw()
				# Cost label was built with the random pool id; update it to match the saved card.
				if cards[i].has_meta("cost_label"):
					var data: Dictionary = CardData.get_all().get(cards[i].card_id, {})
					var saved_is_tech := CardData.get_type(cards[i].card_id) == "Tech"
					var lbl := cards[i].get_meta("cost_label") as Label
					lbl.text = "%d" % int(data.get("storeCost", 0))
					lbl.add_theme_color_override("font_color", SCIENCE_LABEL_COLOR if saved_is_tech else COST_LABEL_COLOR)
					if cards[i].has_meta("cost_label_icon"):
						(cards[i].get_meta("cost_label_icon") as TextureRect).texture = BEAKER_TEXTURE if saved_is_tech else COIN_TEXTURE
	else:
		GameState.shop_roll = 0  # a new turn's shop
		_spawn_cards()

	_hand.deal(_hand.hand_cards.duplicate())
	_set_gold_display(gold)
	_set_science_display(science)
	_update_gold_label()
	if GameState.pending_policy >= 0:  # a battle just ended: its policy first
		_policy_picker = PolicyPicker.open(self, GameState.pending_policy)
		_policy_picker.chosen.connect(_on_policy_chosen)

# A policy was adopted: one granting free refreshes counts this turn already; the rest take
# effect as they come up (shop size next turn, yields at the next yield, ...).
func _on_policy_chosen(id: String) -> void:
	_policy_picker = null
	free_refreshes += int(PolicyData.get_policy(id).get("freeRefreshes", 0))
	_update_gold_label()
	quick_save()

# Cards the shop offers each turn: card_count, plus the additionalCards of researched techs.
func _shop_size() -> int:
	return card_count + CardData.additional_cards(techs_researched) + GameState.policy_int("shopCards")

# Deals count cards: this turn's roll number GameState.shop_roll, drawn from its own seed (see
# GameState.roll_rng), so saving and reloading never changes what a roll offers.
func _spawn_cards(count: int = _shop_size()) -> void:
	var rng := GameState.roll_rng(["shop", GameState.turn, GameState.shop_roll])
	for card in cards:
		_free_cost_label(card)
		card.queue_free()
	cards.clear()

	var all_ids := CardData.get_all().keys()

	# Build the pool: shuffle all ids, pick count with constraints.
	# Constraint 1: at least 1 building or worker (50/50) and at least 1 unit or tech (75/25),
	# the other of a pair if none of one is eligible.
	# Constraint 2: no duplicate techs.
	# Constraint 3: skip techs already researched.
	# Constraint 4: skip cards whose techs aren't researched (see CardData.requirements_met).
	var eligible_ids: Array[String] = []
	for id in all_ids:
		if not CardData.requirements_met(id, techs_researched):
			continue
		if CardData.get_type(id) == "Tech" and techs_researched.has(id):
			continue
		eligible_ids.append(id)

	var pool: Array[String] = []
	var town_types: Array[String] = ["Building", "Worker"]
	if rng.randf() < 1.0 - TOWN_GUARANTEE_BUILDING_ODDS:
		town_types.reverse()
	_add_guaranteed(pool, eligible_ids, town_types, count, rng)
	var army_types: Array[String] = ["Unit", "Tech"]
	if rng.randf() < 1.0 - ARMY_GUARANTEE_UNIT_ODDS:
		army_types.reverse()
	_add_guaranteed(pool, eligible_ids, army_types, count, rng)
	var used_techs: Dictionary = {}
	for id in pool:
		if CardData.get_type(id) == "Tech":
			used_techs[id] = true
	var attempts := 0
	while pool.size() < count and attempts < count * 20:
		attempts += 1
		var id: String = eligible_ids[rng.randi() % eligible_ids.size()]
		if CardData.get_type(id) == "Tech" and used_techs.has(id):
			continue
		if CardData.get_type(id) == "Tech":
			used_techs[id] = true
		pool.append(id)
	# Shuffle so the guaranteed card isn't always first (Fisher-Yates, with the roll's rng).
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := pool[i]
		pool[i] = pool[j]
		pool[j] = tmp

	for i in count:
		var card := Node2D.new()
		card.set_script(CARD_SCRIPT)
		card.name    = "Card%d" % i
		card.card_id = pool[i] if i < pool.size() else all_ids[rng.randi() % all_ids.size()]
		card.stack_count = _deal_count(card.card_id)
		add_child(card)
		card.set_meta("shop_index", i)
		card.position = _shop_card_position(i, count)
		card.click_to_purchase = true
		card.purchased.connect(_on_card_purchased.bind(card))
		_connect_shop_hover(card)
		cards.append(card)
		_add_cost_label(card)

# How many of card_id one shop slot holds when dealt: UNIT_STACK_SIZE for a unit, else 1.
static func _deal_count(card_id: String) -> int:
	return UNIT_STACK_SIZE if CardData.get_type(card_id) == "Unit" else 1

# Adds a random eligible card of the first of types that has one to pool, if pool has room.
func _add_guaranteed(pool: Array[String], eligible_ids: Array[String], types: Array[String], count: int, rng: RandomNumberGenerator) -> void:
	if pool.size() >= count:
		return
	for type in types:
		var of_type := eligible_ids.filter(func(id: String) -> bool: return CardData.get_type(id) == type)
		if not of_type.is_empty():
			pool.append(of_type[rng.randi() % of_type.size()])
			return

# Cost labels are separate nodes pinned to the shop slot, so they don't follow hover.
func _add_cost_label(card: Node2D) -> void:
	var data: Dictionary = CardData.get_all().get(card.card_id, {})

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(COST_LABEL_WIDTH, COST_LABEL_HEIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = COST_LABEL_BG_COLOR
	panel.add_theme_stylebox_override("panel", bg)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hbox)

	var is_tech := CardData.get_type(card.card_id) == "Tech"
	var icon_rect := TextureRect.new()
	icon_rect.texture = BEAKER_TEXTURE if is_tech else COIN_TEXTURE
	icon_rect.custom_minimum_size = Vector2(16, 16)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(icon_rect)

	var label := Label.new()
	label.text = "%d" % int(data.get("storeCost", 0))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", SCIENCE_LABEL_COLOR if is_tech else COST_LABEL_COLOR)
	label.add_theme_font_override("font", LABEL_FONT)
	label.add_theme_font_size_override("font_size", COST_LABEL_FONT_SIZE)
	hbox.add_child(label)

	# card.position is its slot at spawn time; cards[] is still filling, so _shop_card_position would be off.
	panel.position = card.position + _cost_label_offset()
	add_child(panel)
	card.set_meta("cost_label", label)
	card.set_meta("cost_label_icon", icon_rect)
	card.set_meta("cost_label_root", panel)

func _cost_label_position(index: int) -> Vector2:
	return _shop_card_position(index) + _cost_label_offset()

func _cost_label_offset() -> Vector2:
	return Vector2((CARD_WIDTH - COST_LABEL_WIDTH) / 2.0, COST_LABEL_OFFSET_Y)

func _free_cost_label(card: Node2D) -> void:
	if card.has_meta("cost_label_root"):
		var root: Control = card.get_meta("cost_label_root")
		if is_instance_valid(root):
			root.queue_free()
		card.remove_meta("cost_label_root")
	if card.has_meta("cost_label"):
		card.remove_meta("cost_label")

func _free_shop_preview() -> void:
	if is_instance_valid(_shop_hover_preview):
		_shop_hover_preview.queue_free()
	_shop_hover_preview = null

func _preview_position(mouse: Vector2) -> Vector2:
	var preview_w: float = CARD_WIDTH * CARD_SCRIPT.PREVIEW_SCALE
	var right_of_center := mouse.x > get_viewport_rect().size.x / 2.0
	return Vector2(mouse.x - (preview_w if right_of_center else 0.0), mouse.y).round()

func _process(_delta: float) -> void:
	_hand.process_drag()
	var want_preview: bool = _shop_card_hovered != null and _hand._hand_card_dragging == null
	if want_preview:
		if not is_instance_valid(_shop_hover_preview):
			var preview := Node2D.new()
			preview.set_script(CARD_SCRIPT)
			preview.preview_only = true
			preview.is_preview = true
			preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_top_layer.add_child(preview)
			_shop_hover_preview = preview
		if _shop_hover_preview.card_id != _shop_card_hovered.card_id:
			_shop_hover_preview.card_id = _shop_card_hovered.card_id
			_shop_hover_preview.queue_redraw()
		_shop_hover_preview.position = _preview_position(get_viewport().get_mouse_position())
	else:
		_free_shop_preview()

func _shop_card_position(index: int, count: int = -1) -> Vector2:
	var n := count if count >= 0 else cards.size()
	var total_span := (n - 1) * CARD_SPACING + CARD_WIDTH
	var start_x    := (get_viewport_rect().size.x - total_span) / 2.0
	return Vector2(int(start_x + index * CARD_SPACING), CARD_ROW_Y)

func _connect_shop_hover(card: Node2D) -> void:
	card.mouse_entered.connect(func() -> void:
		_shop_card_hovered = card
		card.highlighted = true
	)
	card.mouse_exited.connect(func() -> void:
		if _shop_card_hovered == card:
			_shop_card_hovered = null
		card.highlighted = false
	)

func _reindex_shop_cards() -> void:
	var n := cards.size()
	for i in n:
		cards[i].set_meta("shop_index", i)
		var target := _shop_card_position(i)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(cards[i], "position", target, 3*SHOP_TWEEN_T)
		tw.tween_property(cards[i], "scale",    Vector2.ONE, 3*SHOP_TWEEN_T)
		if cards[i].has_meta("cost_label_root"):
			tw.tween_property(cards[i].get_meta("cost_label_root"), "position", _cost_label_position(i), 3*SHOP_TWEEN_T)

func _sell_hand_card(card: Node2D) -> void:
	var data: Dictionary = CardData.get_all().get(card.card_id, {})
	var refund: int = int(int(data.get("storeCost", 0)) / 2.0)
	var is_tech := CardData.get_type(card.card_id) == "Tech"
	if is_tech:
		_change_science(refund)
	else:
		_change_gold(refund)
	FloatText.spawn(_top_layer, _card_screen_center(card), refund, is_tech)
	_hand.remove_card(card)
	_update_gold_label()

func _update_gold_label() -> void:
	var free := free_refreshes > 0
	_refresh_label.text = "Refresh (%d free)" % free_refreshes if free else "Refresh"
	_refresh_cost.text = str(refresh_cost)
	_refresh_coin.visible = not free
	_refresh_cost.visible = not free
	_update_cost_label_colors()

# Replaces the button's text with a row of label, coin icon and cost label, and keeps the
# button sized to fit that row.
func _build_refresh_button() -> void:
	var button: Button = $UI/TitleRow/RefreshButton
	button.text = ""
	var style := button.get_theme_stylebox("normal")
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 3)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = style.get_margin(SIDE_LEFT)
	row.offset_top = style.get_margin(SIDE_TOP)
	row.offset_right = -style.get_margin(SIDE_RIGHT)
	row.offset_bottom = -style.get_margin(SIDE_BOTTOM)
	button.add_child(row)
	_refresh_label = _refresh_button_label(button)
	row.add_child(_refresh_label)
	_refresh_coin = TextureRect.new()
	_refresh_coin.texture = COIN_TEXTURE
	_refresh_coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refresh_coin.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	row.add_child(_refresh_coin)
	_refresh_cost = _refresh_button_label(button)
	_refresh_cost.add_theme_color_override("font_color", COST_LABEL_COLOR)
	row.add_child(_refresh_cost)
	var fit := func() -> void:
		button.custom_minimum_size = row.get_combined_minimum_size() + style.get_minimum_size()
	row.minimum_size_changed.connect(fit)
	fit.call()
	# Dim the contents with the button while it's disabled (during card drags).
	var dim := func() -> void:
		row.modulate = button.get_theme_color("font_disabled_color") if button.disabled else Color.WHITE
	button.draw.connect(dim)

func _refresh_button_label(button: Button) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", button.get_theme_font("font"))
	label.add_theme_font_size_override("font_size", button.get_theme_font_size("font_size"))
	label.add_theme_color_override("font_color", button.get_theme_color("font_color"))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label

# Cost labels turn red when the card's currency (gold, or science for techs) can't cover it.
func _update_cost_label_colors() -> void:
	for card in cards:
		if not card.has_meta("cost_label"):
			continue
		var cost := int(CardData.get_all().get(card.card_id, {}).get("storeCost", 0))
		var is_tech := CardData.get_type(card.card_id) == "Tech"
		var color := SCIENCE_LABEL_COLOR if is_tech else COST_LABEL_COLOR
		if (science if is_tech else gold) < cost:
			color = COST_LABEL_NO_AFFORD_COLOR
		(card.get_meta("cost_label") as Label).add_theme_color_override("font_color", color)

# Changes gold and animates the label counting from the old value to the new one.
func _change_gold(amount: int) -> void:
	if amount == 0:
		return
	gold += amount
	if _gold_tween:
		_gold_tween.kill()
	var label: Label = $UI/GoldRow/GoldLabel
	var flash := Color(1.0, 0.4, 0.4) if amount < 0 else Color(0.4, 1.0, 0.4)
	var duration := clampf(absf(amount) * 0.05, 0.25, 0.8)
	label.modulate = flash
	_gold_tween = create_tween().set_parallel(true)
	_gold_tween.tween_method(_set_gold_display, _displayed_gold, float(gold), duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_gold_tween.tween_property(label, "modulate", Color.WHITE, duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _set_gold_display(value: float) -> void:
	_displayed_gold = value
	$UI/GoldRow/GoldLabel.text = "%d" % roundi(value)

func _set_science_display(value: float) -> void:
	_displayed_science = value
	$UI/GoldRow/ScienceLabel.text = "%d" % roundi(value)

const SCIENCE_LABEL_NORMAL := Color(0.4, 0.78, 1.0, 1)

func _change_science(amount: int) -> void:
	if amount == 0:
		return
	science += amount
	if _science_tween:
		_science_tween.kill()
	var label: Label = $UI/GoldRow/ScienceLabel
	var flash := Color(1.0, 0.4, 0.4) if amount < 0 else Color(0.4, 1.0, 0.4)
	var duration := clampf(absf(amount) * 0.05, 0.25, 0.8)
	label.add_theme_color_override("font_color", flash)
	_science_tween = create_tween().set_parallel(true)
	_science_tween.tween_method(_set_science_display, _displayed_science, float(science), duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_science_tween.tween_method(
		func(c: Color) -> void: label.add_theme_color_override("font_color", c),
		flash, SCIENCE_LABEL_NORMAL, duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _on_card_purchased(card: Node2D) -> void:
	var data: Dictionary = CardData.get_all().get(card.card_id, {})
	var cost: int = data.get("storeCost", 0)
	var is_tech := CardData.get_type(card.card_id) == "Tech"
	var currency := science if is_tech else gold
	if currency < cost:
		# Can't afford it: flash red.
		var tw := create_tween()
		tw.tween_property(card, "modulate", Color(1.0, 0.0, 0.0), SHOP_TWEEN_T)
		tw.tween_property(card, "modulate", Color.WHITE, SHOP_TWEEN_T * 2)
		return
	if is_tech:
		_change_science(-cost)
		techs_researched.append(card.card_id)
	else:
		_change_gold(-cost)
		_hand.add_card(card.card_id)
	FloatText.spawn(_top_layer, _card_screen_center(card), -cost, is_tech)
	if card.stack_count > 1:  # one of a stack bought: the rest stay in the slot
		card.stack_count -= 1
		_update_gold_label()
		return
	if _shop_card_hovered == card:
		_shop_card_hovered = null
	_free_cost_label(card)
	cards.erase(card)
	card.queue_free()
	_reindex_shop_cards()
	_update_gold_label()

func _on_refresh_pressed() -> void:
	if free_refreshes > 0:
		free_refreshes -= 1
	elif gold < refresh_cost:
		return
	else:
		_change_gold(-refresh_cost)
		refresh_cost = floori(refresh_cost * REFRESH_COST_GROWTH)
	GameState.shop_roll += 1
	_spawn_cards()
	_update_gold_label()

func quick_save() -> void:
	GameState.techs_researched.assign(techs_researched)
	GameState.shop_refresh_cost = refresh_cost
	GameState.shop_free_refreshes = free_refreshes
	GameState.save_game(cards, _hand.all_cards(), gold, science)

func _on_done_button_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	GameState.hand_cards.assign(_hand.all_cards())
	GameState.gold = gold
	GameState.science = science
	GameState.techs_researched.assign(techs_researched)
	GameState.swap_scene("res://town.tscn")

# Screen-space center of a card, accounting for its parent, scale and rotation.
func _card_screen_center(card: Node2D) -> Vector2:
	return card.get_global_transform_with_canvas() * (card.card_size / 2.0)
