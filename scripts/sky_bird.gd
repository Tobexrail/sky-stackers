class_name SkyBird
extends Node2D

## Stage 4: one distant bird. A simple two-line "v" silhouette whose
## wings flap with a sine — cheap, readable at a glance, and clearly a
## bird rather than a platform or a cloud. The bird itself only draws
## and flaps; SkyWorld owns its position, direction and lifetime.
## `active` is false while the bird waits in the pool.

var active: bool = false
var _flap_t: float = 0.0
var _flap_seed: float = 0.0


func _ready() -> void:
	_flap_seed = randf() * TAU


func _process(delta: float) -> void:
	if not active:
		return
	_flap_t += delta
	queue_redraw()


## Arm the bird for a flight: it becomes visible and starts flapping.
func launch() -> void:
	active = true
	_flap_t = 0.0
	visible = true


## Park the bird back in the pool: hidden, no drawing, no flapping.
func park() -> void:
	active = false
	visible = false


func _draw() -> void:
	if not active:
		return
	# Wings: two lines from the body centre, tips rising and falling
	# with the flap. Wingspan ~28 px, dark silhouette.
	var flap: float = sin(_flap_t * 7.0 + _flap_seed) * 6.0
	var col: Color = Color("#3A3A3A")
	draw_line(Vector2(0, 0), Vector2(-14.0, -4.0 - flap), col, 2.0, true)
	draw_line(Vector2(0, 0), Vector2(14.0, -4.0 - flap), col, 2.0, true)
