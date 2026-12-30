extends Label

func _ready() -> void:
	refresh()

# "Turn 4", and under it when the next combat comes ("Battle in 2", or "Battle!" on a combat
# turn). Called again when a turn starts without a scene change (see Town).
func refresh() -> void:
	var left := GameState.turns_until_combat()
	text = "Turn %d\n%s" % [GameState.turn, "Battle!" if left == 0 else "Battle in %d" % left]
