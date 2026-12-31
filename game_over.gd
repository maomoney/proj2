extends Node2D

# Shown when the run ends (see Battlefield): "Victory" once the launch progress is full
# (GameState.run_won), else "Game Over" (out of HP); then the run's stats, and a button back to
# the main menu.

const FONT := preload("res://assets/game_font.tres")
const TITLE_SIZE := 32
const TITLE_COLOR := Color(0.95, 0.35, 0.35, 1)
const VICTORY_COLOR := Color(0.949, 0.761, 0.051, 1)
const NAME_COLOR := Color(0.65, 0.65, 0.65)
const VALUE_COLOR := Color.WHITE
const WIDTH := 220.0
const TITLE_GAP := 16  # px under the title
const BUTTON_GAP := 20  # px above the button

# Background gradient, top to bottom (see GradientBackground): fading to dark.
const BG_TOP := Color(0.08, 0.08, 0.10)
const BG_BOTTOM := Color(0.24, 0.17, 0.24)

func _ready() -> void:
	GradientBackground.add_to(self, BG_TOP, BG_BOTTOM)
	var ui := CanvasLayer.new()
	add_child(ui)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = WIDTH
	center.add_child(box)

	var won := GameState.run_won
	var title := _label("Victory" if won else "Game Over", VICTORY_COLOR if won else TITLE_COLOR, HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_font_size_override("font_size", TITLE_SIZE)
	box.add_child(title)
	box.add_child(_gap(TITLE_GAP))

	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	for row: Array in _stats():
		var name_label := _label(row[0], NAME_COLOR, HORIZONTAL_ALIGNMENT_LEFT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(name_label)
		grid.add_child(_label(str(row[1]), VALUE_COLOR, HORIZONTAL_ALIGNMENT_RIGHT))

	box.add_child(_gap(BUTTON_GAP))
	var exit := Button.new()
	exit.text = "Main Menu"
	exit.add_theme_font_override("font", FONT)
	exit.pressed.connect(_on_exit_pressed)
	box.add_child(exit)

# [name, value] per line of the summary.
func _stats() -> Array:
	var stats := GameState.run_stats
	var workers := 0
	for t: Dictionary in GameState.tiles:
		workers += int(t.get("workers", 0))
	return [
		["Turns survived", GameState.turn],
		["HP", GameState.hp],
		["Battles won", stats.get("wins", 0)],
		["Battles lost", stats.get("losses", 0)],
		["Battles drawn", stats.get("draws", 0)],
		["Enemies defeated", stats.get("enemies_defeated", 0)],
		["Buildings", GameState.tiles.size()],
		["Workers", workers],
		["Technologies", GameState.techs_researched.size()],
		["Cells explored", GameState.explored.size()],
		["Gold", GameState.gold],
	]

func _label(text: String, color: Color, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.add_theme_font_override("font", FONT)
	label.add_theme_color_override("font_color", color)
	return label

func _gap(h: int) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = h
	return gap

func _on_exit_pressed() -> void:
	get_tree().change_scene_to_file("res://main.tscn")
