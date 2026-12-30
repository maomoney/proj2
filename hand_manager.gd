extends RefCounted
class_name HandManager

const CARD_SCRIPT      := preload("res://card.gd")
const HAND_BASE_SCALE  := 1.0
const HAND_SCALE       := 1.4
const HAND_LIFT        := 20.0
const HAND_TWEEN_T     := 0.1
const HAND_ARC_RADIUS  := 8000.0
const HAND_Y_OFFSET    := 20.0   # negative = up
const HAND_ARC_SEP_DEG   := 0.5    # separation for n <= 2
const HAND_ARC_SEP_DECAY := 0.97   # separation multiplier per card from n = 3 on
const HAND_ARC_MAX_DEG := 2.8
const TRANSITION_T     := 0.3
const DEAL_INTERVAL    := 0.12
# strip_card_above_hand: the card strips once its top edge rises this far above the top of the hand (negative = below).
const STRIP_THRESHOLD_Y := 60.0
# Cards of the same kind share one slot, as a stack: only its top card (the first of them in
# hand_nodes that has settled) is drawn and takes input, with an "xN" badge for the stack's
# size (Card.stacked, Card.stack_count). Each card is still its own node in hand_nodes and
# hand_cards, so saves and removal are unchanged, and dragging takes one card at a time. A
# card that's dragged, or on its way into its slot (dealt, added, returned after a drag), is
# loose: drawn on its own, it joins its stack when it arrives (see _settle).

signal sell_requested(card: Node2D)
signal card_drag_started
signal card_drag_ended

var hand_cards: Array[String] = []
var hand_nodes: Array[Node2D] = []
var hand_card_hovered: Node2D = null
var _hand_card_dragging: Node2D = null
var _preview_card: Node2D = null
var show_sell_value := true
var suppress_preview := false
# Pins the hover preview to the left edge instead of centering it (used by town).
var preview_left := false
const PREVIEW_LEFT_MARGIN := 20.0
const REJECT_FLASH_COLOR := Color(1.0, 0.3, 0.3)
const REJECT_FLASH_T     := 0.5  # seconds a rejected card takes to fade back from red
# Decides which hand cards are shown. Hidden cards stay in hand_cards/hand_nodes
# (order and saves are unaffected) but are parked below the viewport and skipped by layout.
var card_filter: Callable = show_all
# Optional: called with the card on drag end. Returning true means the drop was consumed
# (the handler owns the card, e.g. removes it from hand); default is unset, so no change.
var drop_handler: Callable = Callable()
# Card ids still waiting to be dealt by deal(); not yet in hand_cards.
var _deal_queue: Array[String] = []
# Set while something that isn't a hand card is dragged (e.g. a unit or worker on its way back
# to the hand): hand cards don't hover or show their preview meanwhile.
var external_drag := false:
	set(value):
		external_drag = value
		if value and hand_card_hovered != null:
			var hc := hand_card_hovered
			hand_card_hovered = null
			unhover(hc)
# While dragging a hand card above the top of the hand, fade out everything but its main sprite (used by town).
var strip_card_above_hand := false
var _deal_tween: Tween = null

static func show_all(_card_id: String) -> bool:
	return true

# The battlefield's: units are deployed from the town, so nothing shows there.
static func no_cards(_card_id: String) -> bool:
	return false

var _parent: Node2D
var _top_layer: CanvasLayer
var _sell_drop_zone: ColorRect

func setup(parent: Node2D, top_layer: CanvasLayer, sell_drop_zone: ColorRect = null) -> void:
	_parent = parent
	_top_layer = top_layer
	_sell_drop_zone = sell_drop_zone

func spawn() -> void:
	for n in hand_nodes:
		n.queue_free()
	hand_nodes.clear()
	hand_card_hovered = null
	_hand_card_dragging = null
	_free_preview()
	if hand_cards.is_empty():
		return
	for i in hand_cards.size():
		hand_nodes.append(_new_card(hand_cards[i] as String, i))
	_reindex()
	for card in hand_nodes:
		if _is_shown(card):
			card.position = slot_position(card)
			card.rotation = slot_rotation(card)
		else:
			card.position = _below_viewport(card_position(0))
			card.visible  = false

# Animates to a new filter: newly hidden cards slide off the bottom, newly shown
# cards slide up from below, and everything visible tweens to its recalculated slot.
# Returns the tween so callers can await `.finished` (e.g. before a scene change).
func set_filter(filter: Callable) -> Tween:
	if hand_card_hovered != null:
		var hc := hand_card_hovered
		hand_card_hovered = null
		hc._hovered = false
		unhover(hc)
	_free_preview()
	card_filter = filter
	_restack()
	var tw := _parent.create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(TRANSITION_T)  # keeps the tween valid when nothing moves
	for card in hand_nodes:
		if _is_shown(card):
			if not card.visible:
				card.visible  = true
				card.position = _below_viewport(slot_position(card))
				card.rotation = slot_rotation(card)
			tw.tween_property(card, "position", slot_position(card), TRANSITION_T)
			tw.tween_property(card, "rotation", slot_rotation(card), TRANSITION_T)
		elif card.visible:
			tw.tween_property(card, "position", _below_viewport(card.position), TRANSITION_T)
			tw.tween_callback(card.hide).set_delay(TRANSITION_T)
	return tw

func process_drag() -> void:
	var card := _hand_card_dragging
	if card == null:
		return
	if strip_card_above_hand:
		card.set_chrome_visible(card.global_position.y >= hand_top_y() - STRIP_THRESHOLD_Y)
	var ids := _slot_ids()
	if ids.size() <= 1:
		return
	# The card's whole stack moves with it (the rest of it tweens to the new slot), so stacks
	# rearrange like single cards; the card rejoins it there.
	var shown := _shown_nodes()
	var card_w := 100.0 * HAND_BASE_SCALE
	var drag_center_x := card.position.x + card_w / 2.0
	var target_slot := 0
	var min_dist    := INF
	for j in ids.size():
		var slot_cx := card_position(j).x + card_w / 2.0
		var d       := absf(drag_center_x - slot_cx)
		if d < min_dist:
			min_dist    = d
			target_slot = j
	if target_slot == ids.find(card.card_id):
		return
	ids.erase(card.card_id)
	ids.insert(target_slot, card.card_id)
	# Shown cards, grouped in the new slot order, permute among the hand indices they already
	# occupy; hidden cards stay put.
	var ordered: Array[Node2D] = []
	for id in ids:
		for n in shown:
			if n.card_id == id:
				ordered.append(n)
	var k := 0
	for i in hand_nodes.size():
		if _is_shown(hand_nodes[i]):
			hand_nodes[i] = ordered[k]
			k += 1
	_reindex()
	for n in shown:
		if n != card:
			_tween_to_slot(n, HAND_TWEEN_T)

# Adds a card to the hand. It slides in from below the viewport, or from `from` (a position
# in the parent, e.g. where a card dragged from the field was let go), and joins its stack
# when it arrives. Returns the card.
func add_card(card_id: String, from: Variant = null) -> Node2D:
	return add_cards([card_id], from)[0]

# Adds several cards at once, all from the same place: each kind flies in as one card, its
# badge showing how many, and joins its stack on arrival. Returns the cards, in order.
func add_cards(card_ids: Array[String], from: Variant = null) -> Array[Node2D]:
	var added: Array[Node2D] = []
	var leads := {}  # card_id -> the card of that kind drawn while they fly in
	for card_id in card_ids:
		var card := _new_card(card_id, hand_nodes.size())
		hand_nodes.append(card)
		added.append(card)
		if not _is_shown(card):
			card.position = _below_viewport(card_position(0))
			card.visible  = false
			continue
		card.set_meta("loose", true)
		if leads.has(card_id):
			card.set_meta("carried_by", leads[card_id])
		else:
			leads[card_id] = card
	_reindex()
	for card in added:
		if not card.visible:
			continue
		var slot := slot_position(card)
		card.position = (from as Vector2) if from != null else _below_viewport(slot)
		card.rotation = slot_rotation(card)
	# Tween all shown cards to their updated slots; the leads settle when they arrive.
	for n in _shown_nodes():
		if n.has_meta("carried_by"):
			continue
		var tw := _tween_to_slot(n, HAND_TWEEN_T * 3)
		if leads.values().has(n):
			tw.chain().tween_callback(_settle.bind(n))
	return added

# Clears the hand and slides the given cards in one at a time via add_card.
func deal(card_ids: Array[String]) -> void:
	hand_cards.clear()
	spawn()
	_deal_queue.assign(card_ids)
	if _deal_tween != null:
		_deal_tween.kill()
	_deal_tween = null
	if _deal_queue.is_empty():
		return
	_deal_tween = _parent.create_tween()
	for i in _deal_queue.size():
		_deal_tween.tween_callback(_deal_next)
		_deal_tween.tween_interval(DEAL_INTERVAL)

func _deal_next() -> void:
	if not _deal_queue.is_empty():
		add_card(_deal_queue.pop_front())

# Every card in the hand, including ones not yet dealt. Use this when saving.
func all_cards() -> Array[String]:
	var out: Array[String] = hand_cards.duplicate()
	out.append_array(_deal_queue)
	return out

func remove_card(card: Node2D) -> void:
	remove_and_reindex(card)

func remove_and_reindex(card: Node2D) -> void:
	hand_nodes.erase(card)
	for n in hand_nodes:  # cards it carried in join their stack now
		if _carrier(n) == card:
			n.remove_meta("carried_by")
			n.remove_meta("loose")
			n.position = slot_position(n)
	if hand_card_hovered == card:
		hand_card_hovered = null
	_free_preview()
	card.queue_free()
	_reindex()
	for n in _shown_nodes():
		var tw := _tween_to_slot(n, HAND_TWEEN_T)
		tw.tween_property(n, "scale", Vector2(HAND_BASE_SCALE, HAND_BASE_SCALE), HAND_TWEEN_T)

# --- Layout over shown cards ---

func _is_shown(card: Node2D) -> bool:
	return card_filter.call(card.card_id)

func _shown_nodes() -> Array[Node2D]:
	var out: Array[Node2D] = []
	out.assign(hand_nodes.filter(_is_shown))
	return out

# The card ids that have a slot, in hand order: one per kind among the shown cards (a stack).
func _slot_ids() -> Array[String]:
	var out: Array[String] = []
	for n in hand_nodes:
		if _is_shown(n) and not out.has(n.card_id):
			out.append(n.card_id)
	return out

func _shown_count() -> int:
	return _slot_ids().size()

# Index of the card's stack among the slots (its layout slot).
func _slot(card: Node2D) -> int:
	return _slot_ids().find(card.card_id)

func slot_position(card: Node2D) -> Vector2:
	return card_position(_slot(card))

func slot_rotation(card: Node2D) -> float:
	return card_rotation(_slot(card))

func _below_viewport(pos: Vector2) -> Vector2:
	return pos + Vector2(0.0, _parent.get_viewport_rect().size.y)

# Tints a card red and fades it back; for a drop that's refused, before it returns to the hand.
func flash_reject(card: Node2D) -> void:
	# Only the color channels, leaving the card's alpha as it is.
	card.modulate = Color(REJECT_FLASH_COLOR, card.modulate.a)
	var tw := _parent.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for ch in ["r", "g", "b"]:
		tw.tween_property(card, "modulate:" + ch, 1.0, REJECT_FLASH_T)

# Tweens a card back to its place in the hand, at its normal size; it rejoins its stack there.
func return_to_slot(card: Node2D) -> void:
	card.set_meta("loose", true)
	_restack()
	var tw := _tween_to_slot(card, HAND_TWEEN_T)
	tw.tween_property(card, "scale", Vector2(HAND_BASE_SCALE, HAND_BASE_SCALE), HAND_TWEEN_T)
	tw.chain().tween_callback(_settle.bind(card))

func _tween_to_slot(card: Node2D, t: float) -> Tween:
	var tw := _parent.create_tween().set_parallel(true)
	tw.tween_property(card, "position", slot_position(card), t)
	tw.tween_property(card, "rotation", slot_rotation(card), t)
	return tw

# Syncs hand_cards, hand_index and z order to hand_nodes, after grouping each kind's shown
# cards together (in slot order, among the indices shown cards hold); then restacks.
func _reindex() -> void:
	var shown := _shown_nodes()
	var ordered: Array[Node2D] = []
	for id in _slot_ids():
		for n in shown:
			if n.card_id == id:
				ordered.append(n)
	var k := 0
	for i in hand_nodes.size():
		if _is_shown(hand_nodes[i]):
			hand_nodes[i] = ordered[k]
			k += 1
	hand_cards.clear()
	for i in hand_nodes.size():
		hand_nodes[i].set_meta("hand_index", i)
		hand_nodes[i].z_index = i
		hand_cards.append(hand_nodes[i].card_id)
	_restack()

# Dragged, or on its way into its slot: drawn on its own, not part of its stack.
func _is_loose(card: Node2D) -> bool:
	return card.dragging or card == _hand_card_dragging or card.has_meta("loose")

# Marks each stack's top card (the first settled one of its kind) and its count, hides the
# cards under it, and keeps loose cards above the stacks; cards carried in by a loose one
# (add_cards) are hidden under it and counted on its badge.
func _restack() -> void:
	var tops := {}    # card_id -> top card
	var counts := {}  # card_id -> settled shown cards of that kind
	for n in hand_nodes:
		if not _is_shown(n) or _is_loose(n):
			continue
		if not tops.has(n.card_id):
			tops[n.card_id] = n
		counts[n.card_id] = int(counts.get(n.card_id, 0)) + 1
	for i in hand_nodes.size():
		var n := hand_nodes[i]
		if _is_loose(n):
			n.stacked = n.has_meta("carried_by")
			n.stack_count = 1 + hand_nodes.filter(func(o: Node2D) -> bool:
				return _carrier(o) == n).size()
			n.z_index = hand_nodes.size() + i  # above the stacks it flies over
			continue
		var top: Node2D = tops.get(n.card_id)
		n.stacked = top != null and top != n
		n.stack_count = int(counts.get(n.card_id, 1)) if top == n else 1
		if n.stacked and n._hovered:
			n._hovered = false
			if hand_card_hovered == n:
				hand_card_hovered = null
				unhover(n)

# A loose card (and any it carried in) arrived at its slot: it joins the end of its stack.
func _settle(card_ref) -> void:  # untyped: the card may be freed (placed) before it settles
	if not is_instance_valid(card_ref) or not hand_nodes.has(card_ref):
		return
	var card: Node2D = card_ref
	var group: Array[Node2D] = [card]
	for n in hand_nodes:
		if _carrier(n) == card:
			group.append(n)
	var at := hand_nodes.find(card)  # where it was, if it's the only one of its kind
	for n in group:
		n.remove_meta("loose")
		n.remove_meta("carried_by")
		hand_nodes.erase(n)
	at = mini(at, hand_nodes.size())
	# Else after the last other card of its kind.
	for i in range(hand_nodes.size() - 1, -1, -1):
		if hand_nodes[i].card_id == card.card_id:
			at = i + 1
			break
	for j in group.size():
		hand_nodes.insert(at + j, group[j])
	for n in group:
		if n != card:
			n.position = slot_position(n)
			n.rotation = slot_rotation(n)
	_reindex()

# The loose card a card is being carried in under (add_cards), or null.
static func _carrier(card: Node2D) -> Node2D:
	return card.get_meta("carried_by") if card.has_meta("carried_by") else null

func _new_card(card_id: String, i: int) -> Node2D:
	var card := Node2D.new()
	card.set_script(CARD_SCRIPT)
	card.name    = "Hand%d" % i
	card.card_id = card_id
	_parent.add_child(card)
	card.z_index = i
	card.set_meta("hand_index", i)
	card.scale = Vector2(HAND_BASE_SCALE, HAND_BASE_SCALE)
	_connect_hover(card, i)
	return card

func card_angle(index: int) -> float:
	var n := _shown_count()
	if n <= 1:
		return -PI / 2.0
	# Separation shrinks with each card past 2, capped so the total spread stays within HAND_ARC_MAX_DEG
	var sep_deg := HAND_ARC_SEP_DEG * pow(HAND_ARC_SEP_DECAY, maxi(n - 2, 0))
	var sep := minf(sep_deg, HAND_ARC_MAX_DEG / (n - 1))
	return -PI / 2.0 + (index - (n - 1) / 2.0) * deg_to_rad(sep)

func card_rotation(index: int) -> float:
	return card_angle(index) + PI / 2.0

func card_position(index: int) -> Vector2:
	var vp     := _parent.get_viewport_rect().size
	var center := Vector2(vp.x / 2.0, vp.y + HAND_ARC_RADIUS + HAND_Y_OFFSET)
	var angle  := card_angle(index)
	var arc_pt := center + Vector2(cos(angle), sin(angle)) * HAND_ARC_RADIUS
	var card_w := 78.0 * HAND_BASE_SCALE
	var card_h := 116.0 * HAND_BASE_SCALE
	var local_bottom_center := Vector2(card_w / 2.0, card_h)
	return arc_pt - local_bottom_center.rotated(card_rotation(index))

# Screen y of the highest top edge among the shown hand slots (rotation ignored).
func hand_top_y() -> float:
	var top := INF
	for n in _shown_nodes():
		top = minf(top, slot_position(n).y)
	return top

func lift_card(card: Node2D) -> void:
	var global := card.global_position
	card.reparent(_top_layer)
	card.global_position = global

func drop_card(card: Node2D) -> void:
	if card.get_parent() != _parent:
		var global := card.global_position
		card.reparent(_parent)
		card.global_position = global

func unhover(card: Node2D) -> void:
	if not card.dragging:
		card.show_cost = false
	card.highlighted = false
	_free_preview()
	drop_card(card)
	var tw := _parent.create_tween().set_parallel(true)
	tw.tween_property(card, "scale",    Vector2(HAND_BASE_SCALE, HAND_BASE_SCALE), HAND_TWEEN_T)
	tw.tween_property(card, "position", slot_position(card), HAND_TWEEN_T)
	if not card.dragging:
		tw.tween_property(card, "rotation", slot_rotation(card), HAND_TWEEN_T)

func _connect_hover(card: Node2D, base_z: int) -> void:
	card.set_meta("base_z", base_z)
	var card_h: float = card.card_size.y
	card.drag_started.connect(func() -> void:
		if hand_card_hovered != null and hand_card_hovered != card:
			card.dragging = false
			var hc := hand_card_hovered
			hand_card_hovered = null
			hc._hovered = false
			hc.dragging = true
			unhover(hc)
			hc.rotation = 0.0
			hc.drag_offset = hc.to_local(_parent.get_viewport().get_mouse_position())
			hc.drag_started.emit()
			return
		_hand_card_dragging = card
		_restack()  # the next card of its kind tops the stack
		card.rotation = 0.0
		card.show_cost = show_sell_value
		lift_card(card)
		card_drag_started.emit()
		if is_instance_valid(card) and card.dragging and _sell_drop_zone != null:
			_sell_drop_zone.show()
	)
	card.drag_ended.connect(func() -> void:
		_hand_card_dragging = null
		card_drag_ended.emit()
		if _sell_drop_zone != null:
			_sell_drop_zone.hide()
		card.show_cost = false
		drop_card(card)
		if drop_handler.is_valid() and drop_handler.call(card):
			return
		card.set_chrome_visible(true)
		var drop_y: float = card.global_position.y + card_h / 2.0
		if drop_y <= _parent.get_viewport_rect().size.y / 3.0 and sell_requested.has_connections():
			sell_requested.emit(card)
		else:
			return_to_slot(card)
	)
	card.mouse_entered.connect(func() -> void:
		if hand_card_hovered == card or not hand_nodes.has(card) or external_drag:
			return
		if _hand_card_dragging != null and _hand_card_dragging != card:
			return
		if hand_card_hovered != null:
			var cur_idx: int = hand_card_hovered.get_meta("hand_index") as int
			var new_idx: int = card.get_meta("hand_index") as int
			if new_idx < cur_idx:
				return
			unhover(hand_card_hovered)
		_hover(card)
	)
	card.mouse_exited.connect(func() -> void:
		if hand_card_hovered != card:
			return
		hand_card_hovered = null
		unhover(card)
		# A card under the mouse may have had its enter rejected while this one was on top.
		# Skip if this exit came from the card starting a drag: promoting a neighbor here
		# would make drag_started redirect the drag to it.
		if _hand_card_dragging != null or card.dragging:
			return
		var next: Node2D = null
		for n in hand_nodes:
			if n != card and n._hovered and not n.dragging:
				next = n
		if next != null:
			_hover(next)
	)

func _free_preview() -> void:
	if is_instance_valid(_preview_card):
		_preview_card.queue_free()
	_preview_card = null

func _hover(card: Node2D) -> void:
	hand_card_hovered = card
	_free_preview()
	card.highlighted = true
	_parent.create_tween().tween_property(card, "position", slot_position(card) + Vector2(0.0, -HAND_LIFT), HAND_TWEEN_T)
	if suppress_preview:
		return
	var preview := Node2D.new()
	preview.set_script(CARD_SCRIPT)
	preview.card_id = card.card_id
	preview.preview_only = show_sell_value
	preview.preview_sell = show_sell_value
	preview.is_preview = true
	_top_layer.add_child(preview)
	var vp := _parent.get_viewport_rect().size
	var size: Vector2 = preview.scaled_size()
	var px := PREVIEW_LEFT_MARGIN if preview_left else (vp.x - size.x) / 2.0
	preview.position = Vector2(px, (vp.y - size.y) / 2.0 - 50).round()
	_preview_card = preview
