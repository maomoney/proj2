extends HBoxContainer

const FONT_SIZE    := 10
const OUTLINE_SIZE := 8
const GAP_SIZE     := 3   # width of the *Gap spacers between each icon and its label

func _ready() -> void:
	for child in get_children():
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
