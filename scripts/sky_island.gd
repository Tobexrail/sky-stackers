class_name SkyIsland
extends Node2D

## Stage 4: one floating island. A flattened brown rock with a green
## grass top and either a small tree or a tiny house, generated once from
## a seed — all code-drawn, no textures. The island itself only draws;
## SkyWorld owns its position (parallax drift + recycling). Its tint
## comes from modulate, set by SkyWorld from the current sky phase.

var _variant: int = 0  # 0 = tree, 1 = house
var _rock_rx: float = 55.0
var _rock_ry: float = 24.0
var _tree_x: float = -12.0
var _tree_h: float = 26.0


## Build the island shape. `seed` fixes the variant and proportions so
## the island is stable across frames; `island_scale` sizes it.
func setup(seed: int, island_scale: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	_variant = rng.randi_range(0, 1)
	_rock_rx = rng.randf_range(46.0, 62.0) * island_scale
	_rock_ry = rng.randf_range(20.0, 26.0) * island_scale
	_tree_x = rng.randf_range(-20.0, 20.0) * island_scale
	_tree_h = rng.randf_range(22.0, 30.0) * island_scale
	queue_redraw()


func _draw() -> void:
	# Rock: a flattened ellipse (drawn as a circle under a vertical
	# squash transform), brown with a darker underside.
	draw_set_transform(Vector2(0, 6), 0.0, Vector2(1.0, _rock_ry / _rock_rx))
	draw_circle(Vector2.ZERO, _rock_rx, Color("#8A5A3B"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Grass top: a thin green cap sitting on the rock. Muted dark green
	# (#4A7C43), deliberately far from the platform palette green
	# (#4ECB71) — the browser tests identify platforms by exact palette
	# colours, and an island drifting through the mover band must never
	# read as a platform.
	draw_set_transform(Vector2(0, -_rock_ry * 0.55), 0.0, Vector2(1.0, 0.20))
	draw_circle(Vector2.ZERO, _rock_rx * 0.96, Color("#4A7C43"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _variant == 0:
		# Tree: a trunk and two canopy circles (dark greens, also off-palette).
		var trunk_top: float = -_rock_ry * 0.55 - _tree_h
		draw_rect(Rect2(_tree_x - 2.5, trunk_top, 5.0, _tree_h), Color("#6B4423"))
		draw_circle(Vector2(_tree_x, trunk_top - 4.0), 11.0, Color("#2E6B2E"))
		draw_circle(Vector2(_tree_x + 8.0, trunk_top + 2.0), 8.0, Color("#3A7D33"))
	else:
		# House: a small cream box with a red triangle roof.
		var base_y: float = -_rock_ry * 0.55
		draw_rect(Rect2(_tree_x - 13.0, base_y - 18.0, 26.0, 18.0), Color("#FFF3D6"))
		draw_colored_polygon(PackedVector2Array([
			Vector2(_tree_x - 16.0, base_y - 18.0),
			Vector2(_tree_x + 16.0, base_y - 18.0),
			Vector2(_tree_x, base_y - 30.0),
		]), Color("#D94F3D"))
