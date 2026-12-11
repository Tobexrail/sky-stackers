class_name SkyWorld
extends Node2D

## Stage 4: the Living Sky World. Owns the background gradient (sun /
## moon / stars), the drifting clouds, the floating islands and the
## distant birds, and drives the four-phase day -> sunset -> twilight ->
## night progression from the tower height.
##
## View-only: nothing here touches scoring, combo, power-ups or placement
## math. The phase is a pure function of tower height (phase_for_height),
## so it is fully testable headlessly.
##
## PARALLAX ("worldness", see GameConfig): an element's world y is
##   base_y + (1 - parallax) * cam_y
## so on screen it drifts down at `parallax` times the camera rate —
## clouds (0.35) crawl, islands (0.6) drift, birds (0.85) nearly keep
## up with the world. Elements are created ONCE in _ready and recycled
## when they scroll off-screen (never spawned/freed during play), and
## horizontal drift wraps around the screen edges.

var height: int = 0

var _background: SkyBackground = null
var _clouds: Array[Dictionary] = []
var _islands: Array[Dictionary] = []
var _birds: Array[SkyBird] = []
var _time: float = 0.0
var _bird_timer: float = 4.0
var _rng := RandomNumberGenerator.new()
var _phase: float = 0.0


## Phase of the sky for a tower height: 0.0 day, 1.0 sunset, 2.0
## twilight, 3.0 night, fractional mid-blend. Bands (GameConfig):
## day 0-9, blend 10-14, sunset 14-21, blend 22-26, twilight 26-33,
## blend 34-38, night 38+.
static func phase_for_height(h: int) -> float:
	var p: float = 0.0
	for c in GameConfig.SKY_BLEND_CENTRES:
		p += clampf(
			(float(h) - (float(c) - GameConfig.SKY_BLEND_WIDTH * 0.5)) / GameConfig.SKY_BLEND_WIDTH,
			0.0, 1.0
		)
	return p


## Lerp a 4-entry palette (one colour per phase) by a fractional phase.
## Exact endpoints: lerp(t=1.0) is a + (b - a), which is not bit-exact
## to b in floating point — and the headless tests pin the endpoints.
static func lerp_palette(colors: Array[Color], phase: float) -> Color:
	if phase <= 0.0:
		return colors[0]
	if phase >= 3.0:
		return colors[3]
	var i: int = clampi(int(phase), 0, 2)
	var f: float = clampf(phase - float(i), 0.0, 1.0)
	return colors[i].lerp(colors[i + 1], f)


## Lerp a 4-entry float array (e.g. alphas) by a fractional phase.
static func lerp_values(values: Array[float], phase: float) -> float:
	var i: int = clampi(int(phase), 0, 2)
	var f: float = clampf(phase - float(i), 0.0, 1.0)
	return lerpf(values[i], values[i + 1], f)


static func phase_top_color(phase: float) -> Color:
	return lerp_palette(GameConfig.SKY_PHASE_TOP, phase)


static func phase_bottom_color(phase: float) -> Color:
	return lerp_palette(GameConfig.SKY_PHASE_BOTTOM, phase)


static func cloud_tint(phase: float) -> Color:
	var c: Color = lerp_palette(GameConfig.SKY_CLOUD_TINT, phase)
	c.a = lerp_values(GameConfig.SKY_CLOUD_ALPHA, phase)
	return c


static func island_tint(phase: float) -> Color:
	return lerp_palette(GameConfig.SKY_ISLAND_TINT, phase)


## Main calls this every frame with the tower height (controller.height).
func set_height(h: int) -> void:
	height = h


func _ready() -> void:
	_rng.randomize()
	_background = SkyBackground.new()
	add_child(_background)
	var seed_base: int = 1000
	for i in range(GameConfig.SKY_MAX_CLOUDS):
		var cloud := SkyCloud.new()
		cloud.setup(seed_base + i * 17, _rng.randf_range(0.7, 1.4))
		add_child(cloud)
		_clouds.append({
			"node": cloud,
			"parallax": GameConfig.SKY_CLOUD_PARALLAX,
			"base_y": 0.0,
			"drift": _rng.randf_range(GameConfig.SKY_CLOUD_DRIFT_MIN, GameConfig.SKY_CLOUD_DRIFT_MAX) * (1.0 if _rng.randf() < 0.5 else -1.0),
		})
	for i in range(GameConfig.SKY_MAX_ISLANDS):
		var island := SkyIsland.new()
		island.setup(seed_base + 500 + i * 31, _rng.randf_range(0.8, 1.2))
		add_child(island)
		_islands.append({
			"node": island,
			"parallax": GameConfig.SKY_ISLAND_PARALLAX,
			"base_y": 0.0,
			"drift": _rng.randf_range(GameConfig.SKY_ISLAND_DRIFT_MIN, GameConfig.SKY_ISLAND_DRIFT_MAX) * (1.0 if _rng.randf() < 0.5 else -1.0),
		})
	for i in range(GameConfig.SKY_MAX_BIRDS):
		var bird := SkyBird.new()
		bird.park()
		add_child(bird)
		_birds.append(bird)
	# Initial placement needs a camera; _place_initial runs on the first
	# _process frame once the camera exists (and never again).
	_placed = false


var _placed: bool = false


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_2d() as Camera2D
	if cam == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var zoom: float = cam.zoom.x
	if zoom <= 0.0:
		zoom = 1.0
	if not _placed:
		_place_initial(cam, vp, zoom)
		_placed = true
	_time += delta
	_phase = phase_for_height(height)
	# Background: pinned to the camera, full visible area, current phase.
	_background.position = cam.position
	_background.set_sky(_phase, _time, vp / zoom)
	# Tints follow the phase (clouds/islands darken toward night).
	var ct: Color = cloud_tint(_phase)
	var it: Color = island_tint(_phase)
	for c in _clouds:
		(c["node"] as SkyCloud).modulate = ct
		_update_element(c, cam, vp, zoom, delta, 140.0)
	for isl in _islands:
		(isl["node"] as SkyIsland).modulate = it
		_update_element(isl, cam, vp, zoom, delta, 180.0)
	_update_birds(delta, cam, vp, zoom)


## First-frame placement: spread the clouds and islands across the
## visible screen (plus a margin) so the sky is alive from the first
## frame instead of empty until elements drift in.
func _place_initial(cam: Camera2D, vp: Vector2, zoom: float) -> void:
	# _set_screen_pos takes ABSOLUTE screen coordinates (0..vp), so the
	# ranges below cover the whole screen plus a margin on every side —
	# no empty band at the bottom or right, no clouds stranded above.
	for i in range(_clouds.size()):
		var c: Dictionary = _clouds[i]
		var sy: float = _rng.randf_range(-120.0, vp.y + 120.0)
		var sx: float = _rng.randf_range(-100.0, vp.x + 100.0)
		_set_screen_pos(c, cam, vp, zoom, sx, sy)
	for i in range(_islands.size()):
		var isl: Dictionary = _islands[i]
		var sy2: float = _rng.randf_range(-200.0, vp.y + 200.0)
		var sx2: float = _rng.randf_range(-120.0, vp.x + 120.0)
		_set_screen_pos(isl, cam, vp, zoom, sx2, sy2)


## Place an element at a screen position (relative to the screen centre).
## Stores base_y so the parallax formula reproduces that screen spot.
func _set_screen_pos(e: Dictionary, cam: Camera2D, vp: Vector2, zoom: float, sx: float, sy: float) -> void:
	var node: Node2D = e["node"]
	var p: float = float(e["parallax"])
	e["base_y"] = (sy - vp.y * 0.5) / zoom + p * cam.position.y
	node.position = Vector2(
		cam.position.x + (sx - vp.x * 0.5) / zoom,
		float(e["base_y"]) + (1.0 - p) * cam.position.y
	)


## Screen position of an element (relative to the screen centre).
func _screen_pos(e: Dictionary, cam: Camera2D, vp: Vector2, zoom: float) -> Vector2:
	var node: Node2D = e["node"]
	return Vector2(
		(node.position.x - cam.position.x) * zoom + vp.x * 0.5,
		(node.position.y - cam.position.y) * zoom + vp.y * 0.5
	)


## Per-frame update for a drifting element: horizontal drift (wrapped
## around the screen edges) and vertical recycling (when it scrolls off
## the bottom, it re-enters from the top with a new random x).
func _update_element(e: Dictionary, cam: Camera2D, vp: Vector2, zoom: float, delta: float, margin: float) -> void:
	var node: Node2D = e["node"]
	# Horizontal drift, in world units so the screen speed is the same
	# at any zoom.
	node.position.x += float(e["drift"]) * delta / zoom
	var sp: Vector2 = _screen_pos(e, cam, vp, zoom)
	# Wrap around the left/right edges.
	if sp.x > vp.x + margin:
		node.position.x -= (vp.x + margin * 2.0) / zoom
	elif sp.x < -margin:
		node.position.x += (vp.x + margin * 2.0) / zoom
	# Recycle from the bottom to the top once fully off-screen. Moving
	# base_y moves the screen position 1:1 (times zoom), so subtract the
	# overshoot plus the margin to land just above the top edge. The same
	# formula also rescues an element that drifted off the TOP (e.g. the
	# camera dropped back down on restart): it re-enters from the top
	# and scrolls back down into view as the tower climbs again.
	sp = _screen_pos(e, cam, vp, zoom)
	if sp.y > vp.y + margin or sp.y < -margin:
		e["base_y"] = float(e["base_y"]) - (sp.y + margin) / zoom
		node.position.y = float(e["base_y"]) + (1.0 - float(e["parallax"])) * cam.position.y
		node.position.x = cam.position.x + (_rng.randf_range(0.0, vp.x) - vp.x * 0.5) / zoom
	# Recompute the world y from the parallax formula (the camera may
	# have moved since the last frame).
	node.position.y = float(e["base_y"]) + (1.0 - float(e["parallax"])) * cam.position.y


## Bird traffic: a pooled bird launches every few seconds while the sky
## is light enough (phase < 2.5), crosses the screen and parks itself.
func _update_birds(delta: float, cam: Camera2D, vp: Vector2, zoom: float) -> void:
	_bird_timer -= delta
	if _bird_timer <= 0.0:
		_bird_timer = _rng.randf_range(GameConfig.SKY_BIRD_SPAWN_MIN_S, GameConfig.SKY_BIRD_SPAWN_MAX_S)
		if _phase < GameConfig.SKY_BIRD_MAX_PHASE:
			for bird in _birds:
				if not bird.active:
					_launch_bird(bird, cam, vp, zoom)
					break
	for bird in _birds:
		if not bird.active:
			continue
		var dir_sign: float = 1.0 if float(bird.get_meta("dir", 1.0)) > 0.0 else -1.0
		var speed: float = float(bird.get_meta("speed", 60.0))
		bird.position.x += dir_sign * speed * delta / zoom
		bird.position.y = float(bird.get_meta("base_y", 0.0)) + (1.0 - GameConfig.SKY_BIRD_PARALLAX) * cam.position.y
		var spx: float = (bird.position.x - cam.position.x) * zoom + vp.x * 0.5
		if spx > vp.x + 80.0 or spx < -80.0:
			bird.park()


func _launch_bird(bird: SkyBird, cam: Camera2D, vp: Vector2, zoom: float) -> void:
	var dir_sign: float = 1.0 if _rng.randf() < 0.5 else -1.0
	var speed: float = _rng.randf_range(GameConfig.SKY_BIRD_SPEED_MIN, GameConfig.SKY_BIRD_SPEED_MAX)
	var offset_y: float = _rng.randf_range(-320.0, -80.0)
	# Start just off-screen on the side the bird flies in from.
	var start_sx: float = -60.0 if dir_sign > 0.0 else vp.x + 60.0
	var p: float = GameConfig.SKY_BIRD_PARALLAX
	bird.set_meta("dir", dir_sign)
	bird.set_meta("speed", speed)
	# base_y chosen so the bird's screen y is `offset_y` above centre.
	bird.set_meta("base_y", p * cam.position.y + offset_y / zoom)
	bird.position = Vector2(
		cam.position.x + (start_sx - vp.x * 0.5) / zoom,
		float(bird.get_meta("base_y")) + (1.0 - p) * cam.position.y
	)
	bird.launch()
