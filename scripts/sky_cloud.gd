class_name SkyCloud
extends Node2D

## Stage 4: one drifting cartoon cloud. A cluster of overlapping white
## circles (3-5 puffs) generated once from a seed — no textures, no
## external art. The cloud itself only draws; SkyWorld owns its position
## (parallax drift + recycling). Its tint comes from modulate, set by
## SkyWorld from the current sky phase.

var _puffs: Array[Dictionary] = []


## Build the puff cluster. `seed` fixes the shape so the cloud is stable
## across frames; `scale` sizes the whole cloud (0.7 small .. 1.4 large).
func setup(seed: int, cloud_scale: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var count: int = rng.randi_range(3, 5)
	var x: float = 0.0
	for i in range(count):
		var r: float = rng.randf_range(16.0, 30.0) * cloud_scale
		_puffs.append({"x": x, "y": rng.randf_range(-6.0, 6.0), "r": r})
		x += r * rng.randf_range(0.9, 1.3)
	# Centre the cluster on the node origin.
	var total: float = x
	for p in _puffs:
		p["x"] = float(p["x"]) - total * 0.5
	queue_redraw()


func _draw() -> void:
	for p in _puffs:
		draw_circle(Vector2(float(p["x"]), float(p["y"])), float(p["r"]), Color.WHITE)
