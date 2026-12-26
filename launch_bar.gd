extends Control
class_name LaunchBar

# Launch progress, a vertical bar down the right side of the screen (added by GoldRow, so
# it's in every scene with one): the rocket on top, then "progress/goal", the bar filling up
# from the bottom with next turn's progress shown faint above the fill, and "+yield" under it.
# Reaching GameState.LAUNCH_GOAL wins the game (see Battlefield).

const ROCKET := preload("res://assets/icons/rocket.png")
const FONT := preload("res://assets/game_font.tres")
const FONT_SIZE := 16
const OUTLINE_SIZE := 4
const WIDTH := 40.0
const MARGIN := 10.0       # px from the screen's right edge
const TOP := 34.0          # px from the screen's top (below the menu button)
const BOTTOM := 70.0       # px from the screen's bottom (above the turn label)
const BAR_W := 8.0
const BAR_TOP := 34.0      # px from this control's top to the bar's (under the rocket and count)
const BAR_BOTTOM := 18.0   # px from this control's bottom to the bar's (above the yield)
const TEXT_DROP := 4.0     # px text baselines sit below where they'd be centered on a line
const BG_COLOR := Color(0.1, 0.1, 0.1, 0.8)
const BORDER_COLOR := Color.WHITE
const FILL_COLOR := Color(1.0, 0.55, 0.15)
const NEXT_COLOR := Color(1.0, 0.55, 0.15, 0.35)  # next turn's progress, above the fill
const TEXT_COLOR := Color.WHITE
const YIELD_COLOR := Color(0.45, 0.9, 0.45)

# Progress drawn while counting up (see count_to); below 0, GameState.launch_progress.
var _shown := -1.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = -MARGIN - WIDTH
	offset_right = -MARGIN
	offset_top = TOP
	offset_bottom = -BOTTOM

# Redrawn every frame: the yield changes as launch sites go up.
func _process(_delta: float) -> void:
	queue_redraw()

# Counts the shown progress from one value to another over duration seconds.
func count_to(from: int, to: int, duration: float) -> Tween:
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: _shown = v, float(from), float(to), duration)
	tw.tween_callback(func() -> void: _shown = -1.0)
	return tw

# Where the rocket's icon sits, in screen space (for float texts).
func rocket_screen_center() -> Vector2:
	return get_global_rect().position + Vector2(size.x / 2.0, ROCKET.get_height() / 2.0)

func _draw() -> void:
	var goal := GameState.LAUNCH_GOAL
	var progress := _shown if _shown >= 0.0 else float(GameState.launch_progress)
	var per_turn := GameState.launch_yield()
	draw_texture(ROCKET, Vector2(roundf((size.x - ROCKET.get_width()) / 2.0), 0.0))
	_text(ROCKET.get_height() + FONT_SIZE / 2.0 + TEXT_DROP, "%d/%d" % [roundi(progress), goal], TEXT_COLOR)
	var bar := Rect2(roundf((size.x - BAR_W) / 2.0), BAR_TOP, BAR_W, size.y - BAR_TOP - BAR_BOTTOM)
	draw_rect(bar, BG_COLOR)
	var inner := bar.grow(-1.0)
	var next := minf((progress + per_turn) / goal, 1.0)
	var done := minf(progress / goal, 1.0)
	if next > done:
		draw_rect(_fill(inner, next), NEXT_COLOR)
	if done > 0.0:
		draw_rect(_fill(inner, done), FILL_COLOR)
	draw_rect(bar.grow(-0.5), BORDER_COLOR, false, 1.0)
	if per_turn > 0:
		_text(size.y - BAR_BOTTOM / 2.0 + TEXT_DROP, "+%d" % per_turn, YIELD_COLOR)

# The bottom `frac` of the bar's inside.
static func _fill(inner: Rect2, frac: float) -> Rect2:
	var h := roundf(inner.size.y * frac)
	return Rect2(inner.position.x, inner.end.y - h, inner.size.x, h)

# Outlined text centered across the control, on baseline y.
func _text(y: float, text: String, color: Color) -> void:
	var pos := Vector2(0.0, y)
	draw_string_outline(FONT, pos, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, OUTLINE_SIZE, Color.BLACK)
	draw_string(FONT, pos, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, color)
