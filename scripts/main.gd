extends Node2D
## Game director: builds the stage, spawns the player, and queues enemy
## groups from the RIGHT as the player advances. Only one enemy is active at
## a time; each next fighter enters after the previous KO. One continuous
## stage, no camera locks or wave banners. Handles the title / game-over / win flow.
##
## All spatial values are 1080p units (native 1920×1080).

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const STAGE_ART := preload("res://scripts/art/stage_art.gd")
const CAMERA_RIG := preload("res://scripts/camera_rig.gd")

const STAGE_WIDTH := 21600.0   # tripled 2026-12-06 (was 7200)
const STAGE_SEG := 7200.0      # one content segment; the pattern repeats
const STAGE_COPIES := 3        # segments in the stage
## Walkable band = the red zone the user marked on the preview (2026-12-06,
## second marking): feet stay between game y 828 (red top edge, measured
## via HUD calibration of image-4) and 1080 (screen bottom) so the
## character can never stand on top of parallax 2.
const LANE_TOP := 828.0
const LANE_BOTTOM := 1080.0
const ENEMY_ENTRY_GAP := 1.65  # let the previous KO fade before the next entrance

## Invisible pacing groups: enqueue when the player crosses `trigger`;
## one enemy at a time appears just off the RIGHT edge and walks in.
## BASE = one 7200 px segment (3 groups); GROUPS = pattern × STAGE_COPIES
## (9 groups / triggers 1260…20100 after the triple).
const BASE_GROUPS: Array = [
	{
		"trigger": 1260.0,
		"spawns": [
			{"lane": 911.0, "kind": "thug"},
			{"lane": 1029.0, "kind": "thug"},
			{"lane": 962.0, "kind": "thug"},
		],
	},
	{
		"trigger": 3600.0,
		"spawns": [
			{"lane": 899.0, "kind": "thug"},
			{"lane": 1047.0, "kind": "thug"},
			{"lane": 969.0, "kind": "bruiser"},
		],
	},
	{
		"trigger": 5700.0,
		"spawns": [
			{"lane": 906.0, "kind": "thug"},
			{"lane": 1040.0, "kind": "thug"},
			{"lane": 969.0, "kind": "bruiser"},
		],
	},
]
var GROUPS: Array = []

var player: Fighter
var camera: Camera2D
var hud: Control
var world: Node2D

var enemies_alive := 0
var enemy_spawn_queue: Array[Dictionary] = []
var enemy_spawn_delay := 0.0
var groups_spawned := 0
var respawn_pending := false
var respawn_timer := 0.0


func _ready() -> void:
	GameState.reset()

	# Repeat the 7200 px content pattern across the whole stage.
	for copy_i in range(STAGE_COPIES):
		var off := float(copy_i) * STAGE_SEG
		for g in BASE_GROUPS:
			var g2: Dictionary = (g as Dictionary).duplicate(true)
			g2["trigger"] = float(g2["trigger"]) + off
			GROUPS.append(g2)

	var stage := STAGE_ART.new()
	stage.name = "Stage"
	add_child(stage)

	world = Node2D.new()
	world.name = "World"
	world.y_sort_enabled = true
	add_child(world)

	camera = CAMERA_RIG.new()
	camera.name = "Camera"
	add_child(camera)
	# One continuous stage: camera limits never change (no wave locks).
	camera.limit_left = 0
	camera.limit_right = int(STAGE_WIDTH)
	stage.camera = camera

	hud = $HUD/Root

	player = PLAYER_SCENE.instantiate()
	player.lane_top = LANE_TOP
	player.lane_bottom = LANE_BOTTOM
	player.bounds_x = Vector2(30.0, STAGE_WIDTH - 30.0)
	player.position = Vector2(360.0, 828.0)
	player.died.connect(_on_player_died)
	world.add_child(player)

	camera.target = player
	hud.bind(self)


func _physics_process(delta: float) -> void:
	match GameState.phase:
		GameState.Phase.TITLE:
			if Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("pause"):
				GameState.set_phase(GameState.Phase.PLAYING)
				hud.banner("GO!", 1.0)
		GameState.Phase.PLAYING:
			if respawn_pending:
				respawn_timer -= delta
				if respawn_timer <= 0.0:
					respawn_pending = false
					_try_respawn()
			_check_spawn_triggers()
			_advance_enemy_spawn_queue(delta)
			_check_win()
		GameState.Phase.GAME_OVER, GameState.Phase.WIN:
			if Input.is_action_just_pressed("ui_accept"):
				get_tree().reload_current_scene()


func _check_spawn_triggers() -> void:
	if player == null or player.dead:
		return
	# `while` so a fast player can trip several groups in one frame.
	while groups_spawned < GROUPS.size() \
			and player.position.x >= float(GROUPS[groups_spawned]["trigger"]):
		_spawn_group(groups_spawned)
		groups_spawned += 1


func _spawn_group(index: int) -> void:
	var g: Dictionary = GROUPS[index]
	for spawn_data in g["spawns"]:
		enemy_spawn_queue.append((spawn_data as Dictionary).duplicate(true))


func _advance_enemy_spawn_queue(delta: float) -> void:
	if player == null or player.dead or respawn_pending:
		return
	if enemy_spawn_delay > 0.0:
		enemy_spawn_delay = maxf(enemy_spawn_delay - delta, 0.0)
	if enemies_alive > 0 or enemy_spawn_queue.is_empty() or enemy_spawn_delay > 0.0:
		return

	var spawn_data: Dictionary = enemy_spawn_queue.pop_front()
	var e := ENEMY_SCENE.instantiate() as Enemy
	e.configure(String(spawn_data.get("kind", "thug")))
	e.lane_top = LANE_TOP
	e.lane_bottom = LANE_BOTTOM
	e.bounds_x = Vector2(30.0, STAGE_WIDTH - 30.0)
	# Each queued fighter enters just beyond the right edge of the view.
	var spawn_x: float = minf(player.position.x + 1150.0, STAGE_WIDTH - 60.0)
	e.position = Vector2(spawn_x, float(spawn_data.get("lane", LANE_TOP)))
	e.died.connect(_on_enemy_died)
	world.add_child(e)
	enemies_alive += 1


func _check_win() -> void:
	if groups_spawned >= GROUPS.size() and enemies_alive == 0 and enemy_spawn_queue.is_empty():
		GameState.set_phase(GameState.Phase.WIN)
		hud.banner("", 0.0)


func _on_enemy_died(fighter: Fighter) -> void:
	enemies_alive = maxi(enemies_alive - 1, 0)
	enemy_spawn_delay = ENEMY_ENTRY_GAP
	var e := fighter as Enemy
	var value := 250 if e != null and e.kind == "bruiser" else 100
	GameState.add_score(value)


func _on_player_died(_fighter: Fighter) -> void:
	if GameState.consume_life() > 0:
		respawn_pending = true
		respawn_timer = 1.6
	else:
		GameState.set_phase(GameState.Phase.GAME_OVER)


func _try_respawn() -> void:
	if GameState.phase != GameState.Phase.PLAYING or player == null or not player.dead:
		return
	var x: float = clampf(camera.get_screen_center_position().x, 180.0, STAGE_WIDTH - 180.0)
	player.revive(Vector2(x, 828.0))
	hud.banner("BACK IN THE FIGHT!", 1.0)
