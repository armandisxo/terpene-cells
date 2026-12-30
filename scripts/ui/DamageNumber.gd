extends Node2D
## Floating damage and combat status numbers with crit pop animation.

var text_value: String = "0"
var color: Color = Color.WHITE
var is_crit: bool = false
var _vel: Vector2 = Vector2(0.0, -48.0)
var _life: float = 0.65
var _max_life: float = 0.65


func setup(pos: Vector2, txt: String, col: Color, crit: bool) -> void:
	global_position = pos
	text_value = txt
	color = col
	is_crit = crit
	_vel = Vector2(randf_range(-16.0, 16.0), -64.0 if crit else -46.0)
	_life = 0.80 if crit else 0.60
	_max_life = _life


func _process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	global_position += _vel * delta
	_vel.y += 95.0 * delta
	queue_redraw()


func _draw() -> void:
	var alpha: float = clampf(_life / _max_life, 0.0, 1.0)
	var font: Font = ThemeDB.fallback_font
	var fsize: int = 13 if is_crit else 10
	var col: Color = Color(color.r, color.g, color.b, alpha)
	var outline: Color = Color(0.02, 0.02, 0.04, alpha * 0.95)
	draw_string_outline(font, Vector2(-40, 0), text_value, HORIZONTAL_ALIGNMENT_CENTER, 80, fsize, 3, outline)
	draw_string(font, Vector2(-40, 0), text_value, HORIZONTAL_ALIGNMENT_CENTER, 80, fsize, col)
