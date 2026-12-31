extends Node2D
class_name Unit

signal cycle_finished   # a looping animation (idle/move/attack) completed one cycle
signal death_finished   # the death animation reached its last frame
signal released         # the attack animation reached release_frame: a ranged unit lets fly

enum Anim { IDLE, ATTACK, MOVE, DEATH }
enum Dir { RIGHT, LEFT, UP, DOWN }

# Battlefield animation speed; the card's "spriteFPS" only applies to its card preview.
const SPRITE_FPS := 4.0
const ANIM_FPS := { Anim.IDLE: SPRITE_FPS, Anim.ATTACK: 8.0, Anim.MOVE: 8.0, Anim.DEATH: 8.0 }
# Spritesheet rows. Right-facing rows are mirrored for left; up/down rows never are.
const ROW_IDLE_RIGHT := 0
const ROW_ATTACK_RIGHT := 1
const ROW_ATTACK_DOWN := 2
const ROW_ATTACK_UP := 3
const ROW_MOVE_RIGHT := 4
const ROW_MOVE_DOWN := 5
const ROW_MOVE_UP := 6
const ROW_DEATH_RIGHT := 7
const MIRRORED_ROWS := [ROW_IDLE_RIGHT, ROW_ATTACK_RIGHT, ROW_MOVE_RIGHT, ROW_DEATH_RIGHT]
# Cycle length (in frames) used for timing, e.g. attacks, when a sheet has one frame per row.
const FALLBACK_CYCLE_FRAMES := 6
const DEATH_FADE_T := 0.5
const MELEE_RANGE := 1  # attack range without a "range" stat: the 8 surrounding cells
# Every unit is drawn this many px above its cell (on top of any lift from elevation).
const RISE := 8.0
# Health bar shown during combat, centered this far above the unit's center.
const HEALTH_BAR_SIZE := Vector2(14.0, 2.0)
const HEALTH_BAR_RISE := 20.0
const DAMAGE_TEXT_GAP := 3.0  # px between the health bar and a damage number's baseline
const HEALTH_BAR_BG := Color(0.0, 0.0, 0.0, 0.7)
const HEALTH_BAR_PLAYER := Color(0.2, 0.85, 0.3)
const HEALTH_BAR_ENEMY := Color(0.9, 0.25, 0.25)
# Guard post: a little flag over the unit while it's set to hold a post (see hold_post), drawn
# at a fixed on-screen size whatever the grid's zoom, like the other markers.
const HOURGLASS_GAP := 1.0  # grid px between the markers' bottom and the health bar's top
const HOLD_FONT := preload("res://assets/desc_font.tres")
const HOLD_FONT_SIZE := 16
const HOLD_TEXT_GAP := 1.0  # screen px between an icon and its text
const HOLD_OUTLINE_SIZE := 4
const HOLD_OUTLINE_COLOR := Color.BLACK
const HOLD_TEXT_COLOR := Color.WHITE
const FLAG_SIZE := Vector2(9.0, 12.0)  # screen px: the guard post flag (pole height, pennant width)
const FLAG_COLOR := Color(0.95, 0.85, 0.3)
# Guard radius (battle cells) of a unit holding a post, before bonuses (Standard Bearers).
const GUARD_RADIUS := 2
# The unit's name, over everything else, at a fixed on-screen size (see _draw_name).
const NAME_FONT_SIZE := 16
const NAME_COLOR := Color(1.0, 1.0, 1.0, 0.9)
const NAME_ENEMY_COLOR := Color(1.0, 0.75, 0.75, 0.9)
const NAME_GAP := 1.0  # grid px between the name's baseline and what's under it
# Routed enemies: their name in this color. Marked ones (Spotters) get a reticle over them.
const ROUTED_COLOR := Color(1.0, 0.85, 0.2)
const MARK_COLOR := Color(1.0, 0.3, 0.2)
# What an enemy carries from looting (see loot): each part's icon and amount, side by side over
# the health bar (over the hourglass too, while holding), at a fixed on-screen size like the
# hourglass. Icons and text colors by loot key (gold, science, resources).
const LOOT_ICONS := {
	"gold":    preload("res://assets/icons/coin8.png"),
	"science": preload("res://assets/icons/flask8.png"),
	"food":    preload("res://assets/icons/food8.png"),
	"lumber":  preload("res://assets/icons/log8.png"),
	"horse":   preload("res://assets/icons/horse8.png"),
	"copper":  preload("res://assets/icons/copper8.png"),
	"iron":    preload("res://assets/icons/iron8.png"),
	"coal":    preload("res://assets/icons/coal8.png"),
	"steel":   preload("res://assets/icons/steel8.png"),
	"oil":     preload("res://assets/icons/oil8.png"),
}
const LOOT_TEXT_COLOR := Color(0.949, 0.761, 0.051)  # gold
const LOOT_SCIENCE_COLOR := Color(0.4, 0.78, 1.0)
const LOOT_PART_GAP := 3.0  # screen px between one part's amount and the next part's icon
const LOOT_GAP := 1.0  # grid px between the marker's bottom and what's under it
# Hit flash: the sprite turns white, then fades back over FLASH_T seconds.
const FLASH_T := 0.2
const FLASH_SHADER := """
shader_type canvas_item;

void fragment() {
	COLOR.rgb = vec3(1.0);  // keep the sprite's alpha, so only its silhouette shows
}
"""

static var _flash_material: ShaderMaterial = null

var cell_size := 32.0
# Cell the unit was placed on; unchanged while it moves around in combat.
var cell := Vector2i.ZERO
# Which side it fights on. Set after card_id, it reloads the stats: policies (see
# GameState.policy_unit_bonus) only boost the player's units.
var enemy := false:
	set(value):
		if enemy != value:
			enemy = value
			if not card_id.is_empty():
				_load_data()
# Height of the ground the unit stands on: it's drawn this many px above its position.
# Visual only; position (and so combat, y-sorting and picking) stays on the flat field.
var lift := 0.0:
	set(value):
		if lift != value:
			lift = value
			queue_redraw()
			if _health_bar != null:
				_health_bar.position.y = -(lift + RISE)
# Shows the health bar (set by Battle during combat; hidden once the unit dies).
var show_health := false:
	set(value):
		show_health = value
		_refresh_health_bar()
# Mirror the sprite horizontally (around the cell center). Set from facing and the current row.
var flip_h := false:
	set(value):
		flip_h = value
		queue_redraw()
# Last horizontal facing; idle and death (and left/right attack/move) mirror to match it.
var facing_left := false:
	set(value):
		facing_left = value
		_update_row()
# Attacking up or down at a target to screen-left: those rows (drawn facing slightly
# screen-right) are mirrored. Set by Battle with each attack.
var attack_left := false:
	set(value):
		attack_left = value
		_update_row()
var card_id: String = "":
	set(value):
		card_id = value
		_load_data()
		queue_redraw()

# Combat stats, read from the unit's card data.
var atk := 0
# Float so fractional bonus damage (e.g. high ground) adds up across hits.
var hp := 0.0:
	set(value):
		hp = value
		_refresh_health_bar()
var max_hp := 0.0
var def := 0
var speed := 0.0  # card "speed": walking pace (see Battle.SPEED_PX), may be fractional (e.g. 1.5)
# How many cells away (diagonals counting as 1) the unit can hit: its "range" stat, else melee.
var attack_range := MELEE_RANGE
var projectile_tex: Texture2D = null  # card "projectile": shot at the target instead of a melee hit
# Attack frame (0-based) a ranged unit lets its projectile fly on, emitting `released`: card
# "projectileFrame" (1-based, as the sprite editor counts), or -1 for the end of the cycle.
var release_frame := -1
# Card "piercing": the projectile flies straight to the end of the unit's range, hitting every
# opponent in its path (see Battle._shoot_piercing).
var piercing := false
# Set before combat: the unit holds a post, the cell it starts on (see Battle): it engages
# enemies coming within guard_radius of it and goes back to it after; else it advances.
var hold_post := false:
	set(value):
		hold_post = value
		_refresh_health_bar()
# Battle cells around its post a holding unit guards: GUARD_RADIUS plus bonuses (set by Battle).
var guard_radius := GUARD_RADIUS
# Set by Battle: a holding unit is within its guard radius of its post (holding bonuses count).
var on_post := true
# Set by Battle: a routed enemy (see Battle._rout), and one a Spotter marks.
var routed := false:
	set(value):
		routed = value
		_refresh_health_bar()
var marked := false:
	set(value):
		if marked != value:
			marked = value
			_refresh_health_bar()
var alive := true:
	set(value):
		alive = value
		_refresh_health_bar()
# Loot taken in combat and carried (enemies; see Battle): loot key -> amount, shown over the unit
# while not empty.
var loot := {}:
	set(value):
		loot = value
		_refresh_health_bar()

var anim := Anim.IDLE
# Set while a battle steps this unit's animation itself (see advance_anim, Battle._tick): its
# attack cycles time the hits, so they must follow the battle's clock, not the frame rate.
var sim_clock := false
var dir := Dir.RIGHT
# Walk animation speed multiplier, matching the walking speed (unit speed, forest, fleeing).
var move_anim_scale := 1.0
# Card "fireRate": attack animation speed multiplier, so attacks (one per cycle) come this many
# times as often as the default (e.g. 0.5: half as often, a cycle twice as long).
var fire_rate := 1.0
# Card "type": the types it counts as (melee, ranged, cavalry, ...; see CardData.unit_types),
# and card "atkBonus": unit type -> extra atk this unit deals to units of that type (see
# atk_against).
var unit_types: Array[String] = []
var atk_bonus := {}
# Card "fleeingAtkBonus": extra atk this unit deals to fleeing enemies (see Battle._hit).
var fleeing_atk_bonus := 0
# Abilities from its card (see CardData's Horse Lords / Arsenal / Iron Bastion notes and Battle):
var charge := 0                 # "charge": extra atk on a hit after walking Battle.CHARGE_CELLS
var charge_rout := false        # "chargeRout"
var charge_kill_rout := 0       # "chargeKillRout"
var rout_below := 0.0           # "routBelow"
var rout_isolated := 0          # "routIsolated"
var routed_atk_bonus := 0       # "routedAtkBonus" (plus policies' "routedAtk")
var targets_isolated := false   # "targetsIsolated"
var horn := {}                  # "horn"
var lone_atk_bonus := 0         # "loneAtkBonus"
var stagger := 0.0              # "stagger"
var skirmish := 0               # "skirmish"
var spotter := 0.0              # "spotter"
var taunt := 0                  # "taunt"
var aura := {}                  # "aura"
var barricade := 0              # "barricade"
var opening_atk_bonus := 0      # policies' "openingAtk": extra atk in the first Battle.OPENING_T seconds
# Card "forestAtkBonus": extra atk on hits made from a forest cell; "forestStride": forest
# doesn't slow it (see Battle._step).
var forest_atk_bonus := 0
var forest_stride := false
# Card "ignoresDef": its hits aren't cut by the target's def (see Battle._hit).
var ignores_def := false
# Def of the target its hits ignore (upgrades, see UpgradeData).
var def_pierce := 0
# Bonuses from where it stands when combat starts: its card's "neighborBonus" from the allies
# around it and the town buildings' "siteBonus" (see Battle.position_bonus), set by Battle then;
# 0 outside combat.
var neighbor_atk := 0
var neighbor_def := 0
var range_bonus := 0
var fire_rate_bonus := 1.0  # attack speed multiplier from where it stands (Arrow Caches)
var neighbor_rows: Array = []  # where they come from (see Battle.position_bonus)
# Town buildings' bonuses only while holding its post (see _holding_bonus, e.g. Drill Yards): {"atk", "def"}.
var hold_bonus := {"atk": 0, "def": 0}

var _tex: Texture2D = null
var _frame_size := CardData.DEFAULT_SPRITE_RES
var _frames := 1
var _frame := 0
var _row := ROW_IDLE_RIGHT
var _accum := 0.0
# Child drawn above every unit (z_index 1) so bars aren't covered by units lower on screen.
# Not affected by the enemy palette material (CanvasItems don't inherit it by default).
var _health_bar: Node2D = null
# Child of the health bar node: the guard post flag, counter-scaled against the zoom.
var _hold_marker: Node2D = null
# Child of the health bar node: the unit's name, counter-scaled against the zoom.
var _name_marker: Node2D = null
# Child of the health bar node: the carried loot, counter-scaled against the zoom.
var _loot_marker: Node2D = null
# Child that redraws the sprite as a white silhouette over it, shown only while flashing.
# Its own material, so enemies' palette swap underneath is untouched.
var _flash: Node2D = null
var _flash_tween: Tween = null

func _ready() -> void:
	_health_bar = Node2D.new()
	_health_bar.z_index = 1
	_health_bar.position.y = -(lift + RISE)
	_health_bar.draw.connect(_draw_health_bar)
	add_child(_health_bar)
	_hold_marker = Node2D.new()
	_hold_marker.draw.connect(_draw_hold_marker)
	_health_bar.add_child(_hold_marker)
	_loot_marker = Node2D.new()
	_loot_marker.draw.connect(_draw_loot_marker)
	_health_bar.add_child(_loot_marker)
	_name_marker = Node2D.new()
	_name_marker.draw.connect(_draw_name)
	_health_bar.add_child(_name_marker)
	_flash = Node2D.new()
	_flash.material = _get_flash_material()
	_flash.visible = false
	_flash.draw.connect(_draw_sprite.bind(_flash))
	add_child(_flash)
	_load_data()
	_refresh_health_bar()

func _refresh_health_bar() -> void:
	if _health_bar == null:
		return
	_health_bar.visible = alive and not card_id.is_empty()
	_health_bar.queue_redraw()
	_hold_marker.visible = hold_post
	_loot_marker.visible = not loot.is_empty()
	_update_hold_marker_scale()
	# Markers stack up from the bottom center: just above the bars in combat; before combat,
	# where they will be. Their heights are screen px, so converted to grid px.
	var bar_top := roundf(cell_size / 2.0 - HEALTH_BAR_RISE - HEALTH_BAR_SIZE.y / 2.0) - 1.0
	var y := bar_top - HOURGLASS_GAP if show_health else bar_top + HEALTH_BAR_SIZE.y + 2.0
	var s := _hold_marker.scale.y
	if _hold_marker.visible:
		_hold_marker.position = Vector2(cell_size / 2.0, y)
		_hold_marker.queue_redraw()
		y -= (FLAG_SIZE.y + 1.0) * s
	if _loot_marker.visible:
		_loot_marker.position = Vector2(cell_size / 2.0, y - LOOT_GAP)
		_loot_marker.queue_redraw()
		y -= LOOT_GAP + 9.0 * s
	_name_marker.position = Vector2(cell_size / 2.0, y - NAME_GAP)
	_name_marker.queue_redraw()

# Undo the grid's zoom so the markers (flag, loot, name) are drawn 1:1 on screen.
func _update_hold_marker_scale() -> void:
	var s := _health_bar.get_global_transform().get_scale()
	if s.x != 0.0 and s.y != 0.0:
		_hold_marker.scale = Vector2.ONE / s
		_loot_marker.scale = Vector2.ONE / s
		_name_marker.scale = Vector2.ONE / s

# The unit's name centered over the marker's origin (its baseline), outlined; routed enemies'
# in ROUTED_COLOR. A marked one (Spotters) gets a reticle under its name.
func _draw_name() -> void:
	var text: String = CardData.UNITS.get(card_id, {}).get("name", card_id)
	var w := HOLD_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT_SIZE).x
	var pos := Vector2(-roundf(w / 2.0), 0.0)
	var color := ROUTED_COLOR if routed else (NAME_ENEMY_COLOR if enemy else NAME_COLOR)
	_name_marker.draw_string_outline(HOLD_FONT, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT_SIZE, HOLD_OUTLINE_SIZE, HOLD_OUTLINE_COLOR)
	_name_marker.draw_string(HOLD_FONT, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT_SIZE, color)
	if marked:
		var c := Vector2(pos.x - 7.0, -4.0)
		_name_marker.draw_arc(c, 4.0, 0.0, TAU, 12, HOLD_OUTLINE_COLOR, 3.0)
		_name_marker.draw_arc(c, 4.0, 0.0, TAU, 12, MARK_COLOR, 1.0)
		_name_marker.draw_rect(Rect2(c - Vector2(0.5, 0.5), Vector2.ONE), MARK_COLOR)

# Text color of loot key k's amount: gold's, science's, or white for a resource.
static func loot_color(k: String) -> Color:
	return LOOT_TEXT_COLOR if k == "gold" else (LOOT_SCIENCE_COLOR if k == "science" else Color.WHITE)

# Each part carried, its icon then its amount, in a row centered on the marker's origin (the
# shared bottom of the icons and the text's baseline), like the hold marker.
func _draw_loot_marker() -> void:
	var parts: Array = []  # [icon, text, text width]
	var total_w := 0.0
	for k: String in loot:
		var icon: Texture2D = LOOT_ICONS.get(k, LOOT_ICONS["gold"])
		var text := str(loot[k])
		var text_w := HOLD_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, HOLD_FONT_SIZE).x
		total_w += (LOOT_PART_GAP if not parts.is_empty() else 0.0) + icon.get_width() + HOLD_TEXT_GAP + text_w
		parts.append([k, icon, text, text_w])
	var x := -roundf(total_w / 2.0)
	for p: Array in parts:
		var icon: Texture2D = p[1]
		_loot_marker.draw_texture(icon, Vector2(x, -icon.get_height()))
		var text_pos := Vector2(x + icon.get_width() + HOLD_TEXT_GAP, 0.0)
		_loot_marker.draw_string_outline(HOLD_FONT, text_pos, p[2], HORIZONTAL_ALIGNMENT_LEFT, -1, HOLD_FONT_SIZE, HOLD_OUTLINE_SIZE, HOLD_OUTLINE_COLOR)
		_loot_marker.draw_string(HOLD_FONT, text_pos, p[2], HORIZONTAL_ALIGNMENT_LEFT, -1, HOLD_FONT_SIZE, loot_color(p[0]))
		x = text_pos.x + p[3] + LOOT_PART_GAP

# A flag on a pole, its foot on the marker's origin: the unit holds a post.
func _draw_hold_marker() -> void:
	var h := FLAG_SIZE.y
	var w := FLAG_SIZE.x
	var pole := Rect2(-w / 2.0, -h, 1.0, h)
	var pennant := PackedVector2Array([Vector2(-w / 2.0 + 1.0, -h), Vector2(w / 2.0, -h + 3.0), Vector2(-w / 2.0 + 1.0, -h + 6.0)])
	_hold_marker.draw_rect(pole.grow(1.0), HOLD_OUTLINE_COLOR)
	var outline := PackedVector2Array([pennant[0] + Vector2(0, -1), pennant[1] + Vector2(1.5, 0), pennant[2] + Vector2(0, 1)])
	_hold_marker.draw_colored_polygon(outline, HOLD_OUTLINE_COLOR)
	_hold_marker.draw_rect(pole, HOLD_TEXT_COLOR)
	_hold_marker.draw_colored_polygon(pennant, FLAG_COLOR)

# Health bar (in combat only; the markers are child nodes).
func _draw_health_bar() -> void:
	var size := HEALTH_BAR_SIZE
	var pos := (Vector2(cell_size, cell_size) / 2.0 - Vector2(size.x / 2.0, HEALTH_BAR_RISE + size.y / 2.0)).round()
	if not show_health:
		return
	_health_bar.draw_rect(Rect2(pos - Vector2.ONE, Vector2(size.x + 2.0, size.y + 2.0)), HEALTH_BAR_BG)
	var frac := clampf(float(hp) / float(max_hp), 0.0, 1.0) if max_hp > 0 else 0.0
	var fill := Rect2(pos, Vector2(roundf(size.x * frac), size.y))
	_health_bar.draw_rect(fill, health_color())

# The health bar's fill color, by side (also used for the damage numbers this unit deals).
func health_color() -> Color:
	return HEALTH_BAR_ENEMY if enemy else HEALTH_BAR_PLAYER

static func _get_flash_material() -> ShaderMaterial:
	if _flash_material == null:
		var shader := Shader.new()
		shader.code = FLASH_SHADER
		_flash_material = ShaderMaterial.new()
		_flash_material.shader = shader
	return _flash_material

# Flashes the sprite white (e.g. when hit). A new flash restarts one in progress.
func flash() -> void:
	if _flash == null:
		return
	if _flash_tween != null:
		_flash_tween.kill()
	_flash.show()
	# Redrawn every step, so the silhouette keeps up with the animation frame.
	_flash_tween = create_tween()
	_flash_tween.tween_method(_set_flash, 1.0, 0.0, FLASH_T).set_ease(Tween.EASE_IN)
	_flash_tween.tween_callback(_flash.hide)

func _set_flash(amount: float) -> void:
	_flash.self_modulate.a = amount
	_flash.queue_redraw()

# Grid-local point just above the health bar, where floating damage numbers start.
func damage_text_pos() -> Vector2:
	return center() - Vector2(0.0, lift + RISE + HEALTH_BAR_RISE + DAMAGE_TEXT_GAP)

# Grid-local center of the unit (the center of the cell it's drawn around).
func center() -> Vector2:
	return position + Vector2(cell_size, cell_size) / 2.0

# Grid-local middle of the drawn body (the center of the frame's top square), where
# projectiles leave from and land.
func body_center() -> Vector2:
	return center() - Vector2(0.0, lift + RISE)

func set_center(c: Vector2) -> void:
	position = c - Vector2(cell_size, cell_size) / 2.0

func _load_data() -> void:
	_tex = null
	_frames = 1
	_frame = 0
	_accum = 0.0
	anim = Anim.IDLE
	alive = true
	set_process(false)
	if card_id.is_empty():
		return
	var data: Dictionary = CardData.UNITS.get(card_id, {})
	atk   = int(data.get("atk", 0))
	hp    = float(data.get("hp", 0))
	max_hp = hp
	def   = int(data.get("def", 0))
	# Town buildings (Blacksmith, ...) boost both sides' units alike.
	var bonus := GameState.unit_bonus(card_id)
	atk += bonus["atk"]
	def += bonus["def"]
	hold_bonus = GameState.unit_bonus(card_id, true)
	speed = float(data.get("speed", 0.0))
	attack_range = int(data.get("range", MELEE_RANGE))
	projectile_tex = _load_tex(data.get("projectile", ""))
	release_frame = int(data.get("projectileFrame", 0)) - 1 if projectile_tex != null else -1
	piercing = projectile_tex != null and bool(data.get("piercing", false))
	fire_rate = maxf(0.01, float(data.get("fireRate", 1.0)))
	unit_types = CardData.unit_types(card_id)
	atk_bonus = data.get("atkBonus", {})
	fleeing_atk_bonus = int(data.get("fleeingAtkBonus", 0))
	charge = int(data.get("charge", 0))
	charge_rout = bool(data.get("chargeRout", false))
	charge_kill_rout = int(data.get("chargeKillRout", 0))
	rout_below = float(data.get("routBelow", 0.0))
	rout_isolated = int(data.get("routIsolated", 0))
	routed_atk_bonus = int(data.get("routedAtkBonus", 0))
	targets_isolated = bool(data.get("targetsIsolated", false))
	horn = data.get("horn", {})
	lone_atk_bonus = int(data.get("loneAtkBonus", 0))
	stagger = float(data.get("stagger", 0.0))
	skirmish = int(data.get("skirmish", 0))
	spotter = float(data.get("spotter", 0.0))
	taunt = int(data.get("taunt", 0))
	aura = data.get("aura", {})
	barricade = int(data.get("barricade", 0))
	opening_atk_bonus = 0
	routed = false
	marked = false
	forest_atk_bonus = int(data.get("forestAtkBonus", 0))
	forest_stride = bool(data.get("forestStride", false))
	ignores_def = bool(data.get("ignoresDef", false))
	def_pierce = 0
	if not enemy:  # the player's policies (see PolicyData)
		var pb := GameState.policy_unit_bonus(card_id)
		atk += pb["atk"]
		def += pb["def"]
		attack_range += pb["range"]
		hp += pb["hp"]
		max_hp = hp
		fleeing_atk_bonus += pb["fleeingAtk"]
		forest_atk_bonus += pb["forestAtk"]
		routed_atk_bonus += pb["routedAtk"]
		charge += pb["charge"]
		barricade += pb["barricade"]
		opening_atk_bonus += pb["openingAtk"]
		def_pierce += pb["pierce"]
		speed *= pb["speedMult"]
		var ph := GameState.policy_unit_bonus(card_id, true)
		hold_bonus["atk"] += ph["atk"]
		hold_bonus["def"] += ph["def"]
		speed *= GameState.policy_mult("speedMult")
	var tex := _load_tex(data.get("sprite", ""))
	if tex == null:
		return
	_tex = tex
	_frame_size = CardData.sprite_res(data)
	@warning_ignore("integer_division")  # whole frames only
	_frames = maxi(1, tex.get_width() / _frame_size.x)
	# Random start (frame and time into it) so units of the same type don't idle in lockstep.
	_frame = randi() % _cycle_len()
	_accum = randf() / SPRITE_FPS
	_update_row()
	set_process(true)

# A texture from a card data path ("assets/..." or "res://..."), or null if none.
static func _load_tex(path: String) -> Texture2D:
	if path.is_empty():
		return null
	return load(path if path.begins_with("res://") else "res://" + path)

# Switches animation and direction. A new animation starts from its first frame;
# a direction change alone keeps the frame. Once dying, the unit stays dying.
func play(a: Anim, d: Dir) -> void:
	if anim == Anim.DEATH:
		return
	if d == Dir.LEFT:
		facing_left = true
	elif d == Dir.RIGHT:
		facing_left = false
	if a == anim and d == dir:
		return
	if a != anim:
		_frame = 0
		_accum = 0.0
	anim = a
	dir = d
	_update_row()

func _row_for(a: Anim, d: Dir) -> int:
	match a:
		Anim.ATTACK:
			return ROW_ATTACK_UP if d == Dir.UP else (ROW_ATTACK_DOWN if d == Dir.DOWN else ROW_ATTACK_RIGHT)
		Anim.MOVE:
			return ROW_MOVE_UP if d == Dir.UP else (ROW_MOVE_DOWN if d == Dir.DOWN else ROW_MOVE_RIGHT)
		Anim.DEATH:
			return ROW_DEATH_RIGHT
	return ROW_IDLE_RIGHT

func _update_row() -> void:
	var row := _row_for(anim, dir)
	# Sheets without that row (e.g. single-row sheets) fall back to the idle row.
	if _tex == null or (row + 1) * _frame_size.y > _tex.get_height():
		row = ROW_IDLE_RIGHT
	_row = row
	flip_h = (facing_left and row in MIRRORED_ROWS) \
		or (attack_left and (row == ROW_ATTACK_UP or row == ROW_ATTACK_DOWN))

# Seconds until the current attack's blow: its release frame for a ranged unit with one (INF
# once it's passed this cycle: the shot is already away), else the end of the cycle.
func strike_time_left() -> float:
	if anim != Anim.ATTACK or release_frame < 0:
		return cycle_time_left()
	if _frame >= release_frame:
		return INF
	return maxf(0.0, float(release_frame - _frame) / _anim_fps() - _accum)

# Seconds until the current looping animation (idle, move, attack) next completes a cycle,
# i.e. emits cycle_finished.
func cycle_time_left() -> float:
	return maxf(0.0, float(_cycle_len() - _frame) / _anim_fps() - _accum)

# Attack against other: atk plus the position bonus, the holding bonus while holding, any
# bonus against other's types (e.g. a Spearman vs cavalry) and against a routed one.
func atk_against(other: Unit) -> int:
	var total := atk + neighbor_atk + _holding_bonus("atk")
	for t in other.unit_types:
		total += int(atk_bonus.get(t, 0))
	if other.routed:
		total += routed_atk_bonus
	return total

# Defense in combat: def plus the position bonus and the holding bonus while holding.
func combat_def() -> int:
	return def + neighbor_def + _holding_bonus("def")

# Attack range in combat: the card's plus the position bonus (Archery Ranges).
func combat_range() -> int:
	return attack_range + range_bonus

# Bonuses for holding a post count while it holds one and stands within its guard radius.
func is_holding() -> bool:
	return hold_post and on_post

func _holding_bonus(stat: String) -> int:
	return int(hold_bonus[stat]) if is_holding() else 0

# Frames per second the current animation plays at: walking scaled by move_anim_scale,
# attacking by fire_rate.
func _anim_fps() -> float:
	var fps: float = ANIM_FPS[anim]
	if anim == Anim.MOVE:
		fps *= move_anim_scale
	elif anim == Anim.ATTACK:
		fps *= fire_rate * fire_rate_bonus
	return fps

func _cycle_len() -> int:
	return _frames if _frames > 1 else FALLBACK_CYCLE_FRAMES

func _process(delta: float) -> void:
	if _name_marker.scale != Vector2.ONE / _health_bar.get_global_transform().get_scale():
		_refresh_health_bar()  # follows zoom changes
	if not sim_clock:
		advance_anim(delta)

# Moves the animation on by delta seconds, emitting cycle_finished / death_finished as they
# come up. Called every frame, unless sim_clock (then by the battle, in its fixed steps).
func advance_anim(delta: float) -> void:
	var fps := _anim_fps()
	_accum += delta
	var advance := int(_accum * fps)
	if advance <= 0:
		return
	_accum -= float(advance) / fps
	var cycle := _cycle_len()
	if anim == Anim.DEATH:
		if _frame >= cycle - 1:
			return
		_frame = mini(_frame + advance, cycle - 1)
		if _frame == cycle - 1:
			death_finished.emit()
			create_tween().tween_property(self, "modulate:a", 0.0, DEATH_FADE_T)
	else:
		for i in advance:  # frame by frame, so none of the signals' frames is skipped
			_frame += 1
			if _frame >= cycle:
				_frame = 0
				cycle_finished.emit()
			if anim == Anim.ATTACK and _frame == release_frame:
				released.emit()
	queue_redraw()

# Drawn 1:1 (no resizing). The center of the frame's top square, e.g. (32, 32) in a
# 64x80 frame, sits RISE (+ lift) px above the cell's center.
func _draw() -> void:
	_draw_sprite(self)

# The current frame onto ci (the unit itself, or its flash overlay).
func _draw_sprite(ci: CanvasItem) -> void:
	if _tex == null:
		return
	var frame := mini(_frame, _frames - 1)
	var src := Rect2(frame * _frame_size.x, _row * _frame_size.y, _frame_size.x, _frame_size.y)
	var size := Vector2(_frame_size)
	var anchor := Vector2(size.x / 2.0, size.x / 2.0)
	var pos := Vector2(cell_size, cell_size) / 2.0 - anchor - Vector2(0.0, lift + RISE)
	if flip_h:
		ci.draw_set_transform(Vector2(cell_size, 0.0), 0.0, Vector2(-1.0, 1.0))
	ci.draw_texture_rect_region(_tex, Rect2(pos, size), src)
	ci.draw_set_transform(Vector2.ZERO)
