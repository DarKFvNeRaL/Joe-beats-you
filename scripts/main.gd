extends Node2D
## Game director: builds the stage, spawns the player, runs the wave
## script (spawn → camera lock → clear → unlock), and handles the
## title / game-over / win flow.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const STAGE_ART := preload("res://scripts/art/stage_art.gd")
const CAMERA_RIG := preload("res://scripts/camera_rig.gd")
const CRATE := preload("res://scripts/props/crate.gd")

const STAGE_WIDTH := 2400.0
const LANE_TOP := 215.0
const LANE_BOTTOM := 322.0

var WAVES: Array = [
	{
		"trigger": 420.0,
		"lock": [0.0, 1000.0],
		"spawns": [
			{"x": 680.0, "lane": 250.0, "kind": "thug"},
			{"x": 760.0, "lane": 300.0, "kind": "thug"},
			{"x": 845.0, "lane": 272.0, "kind": "thug"},
		],
	},
	{
		"trigger": 1200.0,
		"lock": [1000.0, 1750.0],
		"spawns": [
			{"x": 1440.0, "lane": 245.0, "kind": "thug"},
			{"x": 1545.0, "lane": 308.0, "kind": "thug"},
			{"x": 1650.0, "lane": 275.0, "kind": "bruiser"},
		],
	},
	{
		"trigger": 1900.0,
		"lock": [1750.0, 2400.0],
		"spawns": [
			{"x": 2040.0, "lane": 248.0, "kind": "thug"},
			{"x": 2230.0, "lane": 305.0, "kind": "thug"},
			{"x": 2140.0, "lane": 275.0, "kind": "bruiser"},
		],
	},
]

var crate_positions: Array = [
	Vector2(360.0, 306.0),
	Vector2(1080.0, 238.0),
	Vector2(1560.0, 314.0),
	Vector2(2050.0, 250.0),
]

var player: Fighter
var camera: Camera2D
var hud: Control
var world: Node2D

var enemies_alive := 0
var wave_active := false
var wave_index := -1
var lock_bounds: Array = [0.0, STAGE_WIDTH]
var respawn_pending := false
var respawn_timer := 0.0


func _ready() -> void:
	GameState.reset()

	var stage := STAGE_ART.new()
	stage.name = "Stage"
	stage.lane_top = LANE_TOP
	stage.lane_bottom = LANE_BOTTOM
	stage.stage_width = int(STAGE_WIDTH)
	add_child(stage)

	world = Node2D.new()
	world.name = "World"
	world.y_sort_enabled = true
	add_child(world)

	for pos in crate_positions:
		var c := CRATE.new()
		c.position = pos
		world.add_child(c)

	camera = CAMERA_RIG.new()
	camera.name = "Camera"
	add_child(camera)
	stage.camera = camera

	hud = $HUD/Root

	player = PLAYER_SCENE.instantiate()
	player.lane_top = LANE_TOP
	player.lane_bottom = LANE_BOTTOM
	player.bounds_x = Vector2(10.0, STAGE_WIDTH - 10.0)
	player.position = Vector2(120.0, 275.0)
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
			_check_wave_trigger()
			_check_wave_clear()
		GameState.Phase.GAME_OVER, GameState.Phase.WIN:
			if Input.is_action_just_pressed("ui_accept"):
				get_tree().reload_current_scene()


func _check_wave_trigger() -> void:
	if player == null or player.dead:
		return
	var next := wave_index + 1
	if next >= WAVES.size():
		return
	var wave: Dictionary = WAVES[next]
	if player.position.x >= float(wave["trigger"]):
		_spawn_wave(next)


func _spawn_wave(index: int) -> void:
	wave_index = index
	var wave: Dictionary = WAVES[index]
	var lock: Array = wave["lock"]
	lock_bounds = [float(lock[0]), float(lock[1])]
	camera.limit_left = int(lock_bounds[0])
	camera.limit_right = int(lock_bounds[1])
	player.bounds_x = Vector2(lock_bounds[0] + 16.0, lock_bounds[1] - 16.0)

	for s in wave["spawns"]:
		var e := ENEMY_SCENE.instantiate() as Enemy
		e.configure(String(s["kind"]))
		e.lane_top = LANE_TOP
		e.lane_bottom = LANE_BOTTOM
		e.bounds_x = Vector2(lock_bounds[0] + 10.0, lock_bounds[1] - 10.0)
		e.position = Vector2(float(s["x"]), float(s["lane"]))
		e.died.connect(_on_enemy_died)
		world.add_child(e)
		enemies_alive += 1

	wave_active = true
	hud.banner("WAVE %d - FIGHT!" % (index + 1), 1.5)


func _check_wave_clear() -> void:
	if not wave_active or enemies_alive > 0:
		return
	wave_active = false
	camera.limit_left = 0
	camera.limit_right = int(STAGE_WIDTH)
	player.bounds_x = Vector2(10.0, STAGE_WIDTH - 10.0)

	if wave_index >= WAVES.size() - 1:
		GameState.set_phase(GameState.Phase.WIN)
		hud.banner("", 0.0)
	else:
		hud.banner("GO! >", 1.2)


func _on_enemy_died(fighter: Fighter) -> void:
	enemies_alive = maxi(enemies_alive - 1, 0)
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
	var x: float = clampf(camera.get_screen_center_position().x, 60.0, STAGE_WIDTH - 60.0)
	if wave_active:
		x = clampf(x, lock_bounds[0] + 40.0, lock_bounds[1] - 40.0)
	player.revive(Vector2(x, 275.0))
	hud.banner("BACK IN THE FIGHT!", 1.0)
