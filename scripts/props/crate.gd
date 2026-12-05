extends Node2D
## Wooden crate prop — pure visuals, y-sorted with fighters so you can
## walk behind or in front of it. Drawn in 1080p units (78×78 px).

func _draw() -> void:
	draw_rect(Rect2(-36.0, -9.0, 72.0, 15.0), Color(0.0, 0.0, 0.0, 0.32))
	draw_rect(Rect2(-39.0, -78.0, 78.0, 78.0), Color(0.45, 0.32, 0.18))
	draw_rect(Rect2(-39.0, -78.0, 78.0, 78.0), Color(0.2, 0.13, 0.07), false, 6.0)
	draw_line(Vector2(-39.0, -78.0), Vector2(39.0, 0.0), Color(0.2, 0.13, 0.07), 6.0)
	draw_line(Vector2(39.0, -78.0), Vector2(-39.0, 0.0), Color(0.2, 0.13, 0.07), 6.0)
	draw_rect(Rect2(-39.0, -78.0, 78.0, 12.0), Color(0.55, 0.4, 0.24))
