extends Camera2D
## Follows the player exactly on X in physics time, keeps Y fixed at the
## lane centre, and honours the stage limits. No camera smoothing or hit shake.

var target: Node2D


func _init() -> void:
	# Set before entering the tree so interpolation never observes the default
	# idle callback during camera registration.
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS


func _ready() -> void:
	# Follow on the same fixed tick as Fighter movement. With project physics
	# interpolation enabled, camera and world render between those ticks.
	position_smoothing_enabled = false
	position_smoothing_speed = 21.0
	limit_left = 0
	limit_right = 21600   # main overrides with STAGE_WIDTH after add_child
	limit_top = 0
	limit_bottom = 1080
	position = Vector2(960.0, 540.0)
	enabled = true


func _physics_process(_delta: float) -> void:
	if target != null and is_instance_valid(target):
		position.x = target.position.x
		position.y = 540.0
