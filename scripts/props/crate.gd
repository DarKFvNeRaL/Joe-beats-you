extends Node2D
## Wooden crate prop — pure visuals, y-sorted with fighters so you can
## walk behind or in front of it.

func _draw() -> void:
	draw_rect(Rect2(-12.0, -3.0, 24.0, 5.0), Color(0.0, 0.0, 0.0, 0.32))
	draw_rect(Rect2(-13.0, -26.0, 26.0, 26.0), Color(0.45, 0.32, 0.18))
	draw_rect(Rect2(-13.0, -26.0, 26.0, 26.0), Color(0.2, 0.13, 0.07), false, 2.0)
	draw_line(Vector2(-13.0, -26.0), Vector2(13.0, 0.0), Color(0.2, 0.13, 0.07), 2.0)
	draw_line(Vector2(13.0, -26.0), Vector2(-13.0, 0.0), Color(0.2, 0.13, 0.07), 2.0)
	draw_rect(Rect2(-13.0, -26.0, 26.0, 4.0), Color(0.55, 0.4, 0.24))
