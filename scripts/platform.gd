class_name Platform
extends Node2D

## One stackable platform. Three states:
##   MOVING — oscillates horizontally, driven by _process.
##   PLACED — part of the tower, static.
##   FALLING — a cut-away overhang (or a completely missed platform) falling
##     under gravity purely as a visual; it has no collision and can never
##     interfere with later placements.
## Drawing is a rounded StyleBoxFlat plus inset shading strips; all art is
## code-drawn, no textures.

enum State { MOVING, PLACED, FALLING }

# Stage 3 special kinds. A special platform grades and cuts exactly
# like an ordinary one — the kind only changes its look, its speed
# (SPEED) and the bonus paid on placement. Use StackMath.Special.
var kind: int = StackMath.Special.NONE
# Movement multiplier applied on top of move_speed every frame:
# 1.0 for ordinary/Golden, SPEED_PLATFORM_FACTOR for Speed platforms,
# halved again while Slow Motion is active (the controller recomputes
# this every frame, so a Slow Motion started mid-flight takes effect
# immediately and expiry restores full speed mid-flight too).
var speed_factor: float = 1.0

var width: float = GameConfig.BASE_WIDTH
var height: float = GameConfig.PLATFORM_HEIGHT
var color: Color = Color.WHITE
var state: int = State.PLACED

# Movement (MOVING state).
var move_speed: float = 0.0
var move_dir: int = 1
var min_center_x: float = 0.0
var max_center_x: float = 0.0

# Falling (FALLING state).
var fall_velocity: Vector2 = Vector2.ZERO
var angular_velocity: float = 0.0
var _kill_y: float = 0.0

# Placement flash (PLACED state only): the platform briefly tints toward
# its grade colour, then fades back to its palette colour. Visual only.
var _flash_color: Color = Color.WHITE
var _flash_t: float = 0.0

var _style: StyleBoxFlat = null


func setup(p_width: float, p_color: Color, p_kind: int = StackMath.Special.NONE) -> void:
	width = p_width
	color = p_color
	kind = p_kind
	_style = StyleBoxFlat.new()
	_style.bg_color = color
	_style.set_corner_radius_all(6)
	# Stage 4 polish: a slightly stronger outline (2 -> 3 px) so the
	# platforms stay distinct from the busier Sky World backgrounds
	# (clouds, islands, sunset gradients) at a glance.
	_style.border_color = color.darkened(0.30)
	_style.set_border_width_all(3)
	queue_redraw()


## World-space rect of this platform (position is its centre).
func rect() -> Rect2:
	return Rect2(position - Vector2(width * 0.5, height * 0.5), Vector2(width, height))


## Brief scale pulse played on a PERFECT placement. Purely visual: the
## logical rect() never uses scale, so placement math is unaffected.
func snap_pulse() -> void:
	scale = Vector2(1.06, 0.92)


## Stronger pulse for a PERFECT on a hot combo (multiplier above x1):
## bigger stretch and squash, same ease-back, so a high streak reads as
## a bigger event than the first Perfect.
func combo_pulse() -> void:
	scale = Vector2(1.10, 0.86)


## Gentler landing squash for GOOD / NORMAL placements — the block still
## reads as landing, without the Perfect fanfare.
func soft_pulse() -> void:
	scale = Vector2(1.03, 0.96)


## Tint the platform toward its grade colour; it fades back over ~0.6 s.
## Only meaningful while PLACED (falling pieces fade out instead).
func grade_flash(col: Color) -> void:
	_flash_color = col
	_flash_t = 1.0


func start_falling(velocity: Vector2, spin: float) -> void:
	state = State.FALLING
	fall_velocity = velocity
	angular_velocity = spin
	_kill_y = position.y + GameConfig.FALL_KILL_DISTANCE


func _process(delta: float) -> void:
	match state:
		State.MOVING:
			position.x += move_dir * move_speed * speed_factor * delta
			if position.x <= min_center_x:
				position.x = min_center_x
				move_dir = 1
			elif position.x >= max_center_x:
				position.x = max_center_x
				move_dir = -1
		State.FALLING:
			fall_velocity.y += GameConfig.FALL_GRAVITY * delta
			position += fall_velocity * delta
			rotation += angular_velocity * delta
			# Fade out over the last FALL_FADE_DISTANCE px before the kill line.
			var remaining: float = _kill_y - position.y
			modulate.a = clampf(remaining / GameConfig.FALL_FADE_DISTANCE, 0.0, 1.0)
			if position.y >= _kill_y:
				queue_free()
	# Ease the grade flash back to the palette colour (PLACED only).
	if state == State.PLACED and _flash_t > 0.0:
		_flash_t = maxf(0.0, _flash_t - delta / 0.6)
		modulate = _flash_color.lerp(Color.WHITE, 1.0 - _flash_t)
		if _flash_t <= 0.0:
			modulate = Color.WHITE
	# Ease the snap pulse back to scale 1 (visual only).
	if scale != Vector2.ONE:
		var t: float = 1.0 - exp(-12.0 * delta)
		scale = scale.lerp(Vector2.ONE, t)
		if scale.distance_to(Vector2.ONE) < 0.001:
			scale = Vector2.ONE


func _draw() -> void:
	var r := Rect2(Vector2(-width * 0.5, -height * 0.5), Vector2(width, height))
	if _style != null:
		draw_style_box(_style, r)
	else:
		draw_rect(r, color)
	# Inset shading strips stay inside the rounded corners. Stage 4:
	# the top gloss is stronger (lightened 0.35) so the platforms keep
	# their cheerful cartoon highlight against every sky phase.
	draw_rect(Rect2(-width * 0.5 + 6.0, height * 0.5 - 9.0, width - 12.0, 5.0), color.darkened(0.22))
	draw_rect(Rect2(-width * 0.5 + 6.0, -height * 0.5 + 3.0, width - 12.0, 4.0), color.lightened(0.35))
	# Stage 3 special markings, drawn in white so they read at a glance
	# even while the platform is moving: a star for Golden, two chevrons
	# pointing in the direction of travel for Speed. The markings are
	# centred and small enough to survive narrow cuts.
	if kind == StackMath.Special.GOLDEN:
		draw_colored_polygon(_star_points(9.0), Color.WHITE)
	elif kind == StackMath.Special.SPEED:
		var dir_sign: float = 1.0 if move_dir >= 0 else -1.0
		for i in range(2):
			var cx: float = dir_sign * (float(i) * 12.0 - 6.0)
			var chev := PackedVector2Array([
				Vector2(cx - dir_sign * 5.0, -7.0), Vector2(cx + dir_sign * 5.0, 0.0),
				Vector2(cx - dir_sign * 5.0, 7.0), Vector2(cx - dir_sign * 1.0, 7.0),
				Vector2(cx + dir_sign * 8.0, 0.0), Vector2(cx - dir_sign * 1.0, -7.0),
			])
			draw_colored_polygon(chev, Color.WHITE)


## Five-pointed star centred on the platform, outer radius r.
func _star_points(r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(10):
		var ang: float = -PI * 0.5 + float(i) * PI / 5.0
		var rad: float = r if i % 2 == 0 else r * 0.45
		pts.append(Vector2(cos(ang) * rad, sin(ang) * rad))
	return pts
