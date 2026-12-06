extends Camera2D
## Follows the player on X (with smoothing), keeps Y fixed at the lane
## centre, honours main-set limits for wave camera locks, and applies
## trauma-based screen shake fed by GameState.

var target: Node2D
var trauma := 0.0


func _ready() -> void:
	# Smoothing is done manually in _process (same 1-exp(-speed*dt) curve)
	# so the result can be pixel-snapped: the built-in smoothing leaves a
	# fractional camera transform every frame, which resamples the
	# linear-filtered player sprite and makes it shimmer while walking.
	position_smoothing_enabled = false
	position_smoothing_speed = 21.0
	limit_left = 0
	limit_right = 21600   # main overrides with STAGE_WIDTH after add_child
	limit_top = 0
	limit_bottom = 1080
	position = Vector2(960.0, 540.0)
	enabled = true


func _process(delta: float) -> void:
	if target != null and is_instance_valid(target):
		# Exact follow — NO lerp. A lerped camera gets rounded to integers
		# every frame, so it advances in uneven steps while the player
		# moves evenly: the player's screen position wobbles ±1px and the
		# character reads as blurry/ghosted the moment the camera scrolls
		# (user report: sharp with a still background, ghosted as soon as
		# the background moves). Locked to the already-integer player, the
		# character never moves in screen space while walking right.
		position.x = roundf(target.position.x)
		position.y = 540.0

	trauma = maxf(GameState.trauma, 0.0)
	GameState.trauma = maxf(GameState.trauma - delta * 1.8, 0.0)
	trauma = clampf(trauma, 0.0, 1.0)
	if trauma > 0.001:
		offset = Vector2(
			randf_range(-1.0, 1.0) * trauma * trauma * 27.0,
			randf_range(-1.0, 1.0) * trauma * trauma * 21.0
		)
	else:
		offset = Vector2.ZERO
