class_name CameraController
extends Camera2D

## Smooth upward camera tracking. View-only: all placement math happens in
## world coordinates in StackController, so the camera can never disturb it.
## x is pinned to the world centre; y eases toward target_y. No zoom-out —
## the gameplay scale stays constant as the tower grows.

var target_y: float = 360.0


func _ready() -> void:
	position = Vector2(GameConfig.WORLD_CENTER_X, 360.0)
	target_y = 360.0


func _process(delta: float) -> void:
	var t: float = 1.0 - exp(-GameConfig.CAMERA_SMOOTHING * delta)
	position.y = lerpf(position.y, target_y, t)
	position.x = GameConfig.WORLD_CENTER_X


## Jump straight to the target (used on restart so the camera does not
## swoop down from the top of a tall tower).
func snap_to_target() -> void:
	position.y = target_y
	position.x = GameConfig.WORLD_CENTER_X
