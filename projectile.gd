extends Node2D
class_name Projectile

# A missile (e.g. an arrow) flying in an arc from a shooter to its target, pointing along
# its flight. It follows the target if it moves, lands after a time set by the distance at
# launch, emits `landed`, then frees itself. The texture points right. A straight one
# (create_straight, e.g. a ballista bolt) flies flat to a fixed point instead.

signal landed
signal moved(from: Vector2, to: Vector2)  # each step of the flight (grid-local), the last one included

const SPEED := 200.0     # grid px/s, over the distance at launch
const MIN_TIME := 0.15   # seconds, even point-blank
const ARC := 0.15        # peak height as a fraction of the distance

var _tex: Texture2D
var _from := Vector2.ZERO
var _aim: Callable        # () -> Vector2: where it's headed now (grid-local)
var _time := 1.0
var _height := 0.0
var _t := 0.0
# Set while a battle steps the flight itself (see advance, Battle._tick): the damage lands with
# it, so it must follow the battle's clock, not the frame rate.
var sim_clock := false

# tex: the projectile's texture. from: grid-local launch point. aim: returns the grid-local
# point to land on, asked every frame so a moving target is followed.
static func create(tex: Texture2D, from: Vector2, aim: Callable) -> Projectile:
	var p := Projectile.new()
	p._tex = tex
	p._from = from
	p._aim = aim
	var dist := from.distance_to(aim.call())
	p._time = maxf(MIN_TIME, dist / SPEED)
	p._height = dist * ARC
	p.position = from
	p.rotation = (p._at(0.05) - from).angle()
	return p

# A flat flight from `from` to `to` (grid-local) at speed px/s.
static func create_straight(tex: Texture2D, from: Vector2, to: Vector2, speed := SPEED) -> Projectile:
	var p := create(tex, from, func() -> Vector2: return to)
	p._height = 0.0
	p._time = maxf(MIN_TIME, from.distance_to(to) / speed)
	p.rotation = (to - from).angle()
	return p

func _ready() -> void:
	z_index = 1  # above units, with the health bars

# The point on the arc at fraction p of the flight.
func _at(p: float) -> Vector2:
	var to: Vector2 = _aim.call()
	return _from.lerp(to, p) - Vector2(0.0, _height * 4.0 * p * (1.0 - p))

func _process(delta: float) -> void:
	if not sim_clock:
		advance(delta)

# Moves the flight on by delta seconds; lands (and frees itself) at the end.
func advance(delta: float) -> void:
	if is_queued_for_deletion():
		return
	_t += delta
	var pos := _at(minf(1.0, _t / _time))
	if pos != position:
		rotation = (pos - position).angle()
		var prev := position
		position = pos
		moved.emit(prev, pos)
	if _t >= _time:
		landed.emit()
		queue_free()

func _draw() -> void:
	draw_texture(_tex, -Vector2(_tex.get_size()) / 2.0)
