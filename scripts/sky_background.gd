class_name SkyBackground
extends Node2D

## Stage 4: the sky itself. Draws a vertical gradient that fills the
## whole visible screen, lerped between the four phase palettes, plus the
## sun (sets during sunset), the moon (rises through twilight) and
## twinkling stars (night only). Pure backdrop: it sits behind the tower
## and never interacts with gameplay.
##
## The node is positioned at the camera centre by SkyWorld every frame
## and draws in a rect centred on its own position, sized to the visible
## area in world units — so the gradient always covers the screen at any
## camera height and zoom. The gradient is a single quad with
## per-vertex colours (smoothly interpolated; the first version used 18
## horizontal strips and the strip boundaries showed as banding).

var _phase: float = 0.0
var _time: float = 0.0
var _view_size: Vector2 = Vector2(1280.0, 720.0)
var _stars: Array[Dictionary] = []


func _ready() -> void:
	# Fixed star field (seeded, so the night sky is stable run to run):
	# screen-relative positions in [-0.5, 0.5] of the view, sizes and
	# twinkle phases. Positions are fractions so the field works at any
	# viewport size or zoom.
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for i in range(GameConfig.SKY_STAR_COUNT):
		_stars.append({
			"u": rng.randf_range(-0.48, 0.48),
			"v": rng.randf_range(-0.48, 0.30),
			"r": rng.randf_range(1.0, 2.5),
			"tw": rng.randf_range(0.0, TAU),
			"sp": rng.randf_range(1.0, 2.5),
		})


## Called by SkyWorld every frame: the current phase (0.0 day .. 3.0
## night), the running time (for the star twinkle) and the visible area
## in world units (viewport size / camera zoom).
func set_sky(phase: float, time: float, view_size: Vector2) -> void:
	_phase = phase
	_time = time
	_view_size = view_size
	queue_redraw()


func _draw() -> void:
	var top_col: Color = SkyWorld.phase_top_color(_phase)
	var bot_col: Color = SkyWorld.phase_bottom_color(_phase)
	# Sky gradient: ONE quad with per-vertex colours, interpolated by
	# the renderer — perfectly smooth. (The first version drew 18
	# horizontal strips; the strip boundaries showed as banding in the
	# screenshots, which reads as a defect on a "smooth gradient" brief.)
	var half: Vector2 = _view_size * 0.5
	var pts := PackedVector2Array([
		Vector2(-half.x, -half.y), Vector2(half.x, -half.y),
		Vector2(half.x, half.y), Vector2(-half.x, half.y),
	])
	var cols := PackedColorArray([top_col, top_col, bot_col, bot_col])
	draw_polygon(pts, cols)
	_draw_sun(top_col)
	_draw_moon()
	_draw_stars()


## The sun hangs upper-right by day and sinks toward the horizon as the
## phase moves into sunset, warming in colour; it is gone by twilight
## (alpha 1 -> 0 over phase 1.0 -> 1.6). A soft glow ring sells the
## cartoon sun without any extra effects.
func _draw_sun(_top_col: Color) -> void:
	var set_t: float = clampf(_phase, 0.0, 1.0)
	var pos: Vector2 = GameConfig.SKY_SUN_DAY_POS.lerp(GameConfig.SKY_SUN_SET_POS, set_t)
	var alpha: float = 1.0 - clampf((_phase - 1.0) / 0.6, 0.0, 1.0)
	if alpha <= 0.01:
		return
	var col: Color = Color("#FFD94D").lerp(Color("#FF7A3D"), set_t)
	col.a = alpha
	var glow: Color = col
	glow.a = alpha * 0.18
	draw_circle(pos, GameConfig.SKY_SUN_RADIUS * 1.7, glow)
	draw_circle(pos, GameConfig.SKY_SUN_RADIUS, col)


## The moon hangs upper-left, fading in through twilight (alpha 0 -> 1
## over phase 1.4 -> 2.0) and staying full through the night. Two small
## craters keep it cartoon, not a flat disc.
func _draw_moon() -> void:
	var alpha: float = clampf((_phase - 1.4) / 0.6, 0.0, 1.0)
	if alpha <= 0.01:
		return
	var pos: Vector2 = GameConfig.SKY_MOON_POS
	var col: Color = Color("#F4F1DE")
	col.a = alpha
	draw_circle(pos, GameConfig.SKY_MOON_RADIUS, col)
	var crater: Color = Color("#D8D2B8")
	crater.a = alpha * 0.8
	draw_circle(pos + Vector2(-10.0, -6.0), 7.0, crater)
	draw_circle(pos + Vector2(9.0, 8.0), 5.0, crater)
	draw_circle(pos + Vector2(12.0, -12.0), 4.0, crater)


## Stars fade in with the night (alpha 0 -> 1 over phase 1.5 -> 2.5) and
## twinkle gently. They are drawn in view-relative positions so the
## field stays put on screen while the camera climbs.
func _draw_stars() -> void:
	var night_t: float = clampf((_phase - 1.5) / 1.0, 0.0, 1.0)
	if night_t <= 0.01:
		return
	for s in _stars:
		var tw: float = 0.45 + 0.55 * absf(sin(_time * float(s["sp"]) + float(s["tw"])))
		var col: Color = Color(1.0, 1.0, 1.0, night_t * tw)
		draw_circle(
			Vector2(float(s["u"]) * _view_size.x, float(s["v"]) * _view_size.y),
			float(s["r"]),
			col
		)
