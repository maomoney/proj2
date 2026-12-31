extends CanvasLayer
class_name GradientBackground

# A full-screen vertical gradient behind everything in a scene: its own canvas layer under the
# world and the UI (BG_LAYER), so cameras and zoom don't move it. Each scene picks its colors
# (see add_to).

const BG_LAYER := -100
const STEPS := 256  # gradient texture height: enough steps that bands don't show

# Adds a gradient from top to bottom behind everything in scene; returns it.
static func add_to(scene: Node, top: Color, bottom: Color) -> GradientBackground:
	var bg := GradientBackground.new()
	bg.layer = BG_LAYER
	var gradient := Gradient.new()
	gradient.set_color(0, top)
	gradient.set_color(1, bottom)
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(0.0, 1.0)
	tex.width = 1
	tex.height = STEPS
	var rect := TextureRect.new()
	rect.texture = tex
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # smooth, not nearest-pixel bands
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_child(rect)
	scene.add_child(bg)
	scene.move_child(bg, 0)
	return bg
