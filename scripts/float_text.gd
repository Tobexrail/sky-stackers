class_name FloatText
extends Node2D

## Floating "+250 PERFECT!" feedback in world space. Rises and fades, then
## frees itself. No collision, no interaction with gameplay.

var _label: Label = null
var _life: float = 0.0
var _life_total: float = 0.9

const RISE_SPEED: float = 45.0


func setup(text: String, col: Color, font_size: int = 30, life: float = 0.9) -> void:
	_life_total = life
	_label = Label.new()
	_label.text = text
	_label.add_theme_font_size_override("font_size", font_size)
	_label.add_theme_color_override("font_color", col)
	_label.add_theme_color_override("font_outline_color", Color(0.1, 0.2, 0.3, 0.9))
	_label.add_theme_constant_override("outline_size", 6)
	_label.position = Vector2(-160.0, -20.0)
	_label.size = Vector2(320.0, 48.0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_label)


func _process(delta: float) -> void:
	_life += delta
	position.y -= RISE_SPEED * delta
	if _label != null:
		_label.modulate.a = clampf(1.0 - _life / _life_total, 0.0, 1.0)
	if _life >= _life_total:
		queue_free()
