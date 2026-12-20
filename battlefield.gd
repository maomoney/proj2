extends Node2D

var _hand: HandManager
var _top_layer: CanvasLayer

func _ready() -> void:
	_top_layer = CanvasLayer.new()
	_top_layer.layer = 10
	add_child(_top_layer)

	_hand = HandManager.new()
	_hand.show_sell_value = false
	_hand.card_filter = HandManager.battle_filter
	_hand.preview_left = true
	_hand.setup(self, _top_layer)
	_hand.hand_cards.assign(GameState.hand_cards)
	_hand.spawn()

func _process(_delta: float) -> void:
	_hand.process_drag()

func quick_save() -> void:
	GameState.hand_cards.assign(_hand.hand_cards)
	GameState.save_game([], _hand.hand_cards, GameState.gold, GameState.science, "battlefield")

func _on_done_button_pressed() -> void:
	GameState.hand_cards.assign(_hand.hand_cards)
	get_tree().change_scene_to_file("res://shop.tscn")
