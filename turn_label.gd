extends Label

func _ready() -> void:
	text = "Turn %d" % GameState.turn
