extends HBoxContainer

const FONT_SIZE    := 16
const OUTLINE_SIZE := 4
const GAP_SIZE     := 0    # width of the *Gap spacers between each icon and its label
const ICON_SIZE    := 16   # square size of each *Icon TextureRect
const SPACER_SIZE  := 8   # width of the *Spacer* controls between each icon/label group
const LABEL_Y_OFFSET := 5 # px labels are nudged up to align with icons

func _ready() -> void:
	# Scenes that track their own totals (e.g. shop) overwrite these in their _ready.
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

func _notification(what: int) -> void:
	# HBoxContainer re-sorts children's positions on its own; nudge labels
	# up every time it does so the offset isn't overwritten.
	if what == NOTIFICATION_SORT_CHILDREN:
		for child in get_children():
			if child is Label:
				child.position.y -= LABEL_Y_OFFSET
