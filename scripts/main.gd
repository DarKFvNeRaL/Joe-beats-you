extends Node2D
## Game director: builds the stage, spawns the player, and streams enemy
## groups in from the RIGHT as the player advances — one continuous
## stage, no camera locks, no wave banners (groups are invisible
## pacing). Handles the title / game-over / win flow.
##
## All spatial values are 1080p units (native 1920×1080).

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const STAGE_ART := preload("res://scripts/art/stage_art.gd")
const CAMERA_RIG := preload("res://scripts/camera_rig.gd")
const CRATE := preload("res://scripts/props/crate.gd")

const STAGE_WIDTH := 21600.0   # tripled 2026-12-06 (was 7200)
const STAGE_SEG := 7200.0      # one content segment; the pattern repeats
const STAGE_COPIES := 3        # segments in the stage
## Walkable band = the red zone the user marked on the preview (2026-12-06):
## feet stay between game y 791 (red top edge) and 1080 (screen bottom) so
## the character can never stand on top of parallax 2.
const LANE_TOP := 791.0
const LANE_BOTTOM := 1080.0

## Invisible pacing groups: spawn when the player crosses `trigger`;
## members appear just off the RIGHT edge of the view and walk in.
## BASE = one 7200 px segment (3 groups); GROUPS = pattern × STAGE_COPIES
## (9 groups / triggers 1260…20100 after the triple).
const BASE_GROUPS: Array = [
	{
		"trigger": 1260.0,
		"spawns": [
			{"lane": 886.0, "kind": "thug"},
			{"lane": 1021.0, "kind": "thug"},
			{"lane": 945.0, "kind": "thug"},
		],
	},
	{
		"trigger": 3600.0,
		"spawns": [
			{"lane": 872.0, "kind": "thug"},
			{"lane": 1042.0, "kind": "thug"},
			{"lane": 953.0, "kind": "bruiser"},
		],
	},
	{
		"trigger": 5700.0,
		"spawns": [
			{"lane": 880.0, "kind": "thug"},
			{"lane": 1034.0, "kind": "thug"},
			{"lane": 953.0, "kind": "bruiser"},
		],
	},
]
var GROUPS: Array = []

const BASE_CRATES: Array = [
	Vector2(1080.0, 918.0),
	Vector2(3240.0, 853.0),   # was 714 — above the red walkable band
	Vector2(4680.0, 942.0),
	Vector2(6150.0, 886.0),   # was 750 — above the red walkable band
]
var crate_positions: Array = []

var player: Fighter
var camera: Camera2D
var hud: Control
var world: Node2D

var enemies_alive := 0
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
		for pos in BASE_CRATES:
			crate_positions.append((pos as Vector2) + Vector2(off, 0.0))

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
	# One continuous stage: camera limits never change (no wave locks).
	camera.limit_left = 0
	camera.limit_right = int(STAGE_WIDTH)
	stage.camera = camera

	hud = $HUD/Root

	player = PLAYER_SCENE.instantiate()
	player.lane_top = LANE_TOP
	player.lane_bottom = LANE_BOTTOM
	player.bounds_x = Vector2(30.0, STAGE_WIDTH - 30.0)
	player.position = Vector2(360.0, 825.0)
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
	var i := 0
	for s in g["spawns"]:
		var e := ENEMY_SCENE.instantiate() as Enemy
		e.configure(String(s["kind"]))
		e.lane_top = LANE_TOP
		e.lane_bottom = LANE_BOTTOM
		e.bounds_x = Vector2(30.0, STAGE_WIDTH - 30.0)
		# Appear from the right: just beyond the view edge (camera ≈
		# player, view edge ≈ player.x + 960), staggered per member.
		var spawn_x: float = minf(
			player.position.x + 1150.0 + float(i) * 150.0,
			STAGE_WIDTH - 60.0)
		e.position = Vector2(spawn_x, float(s["lane"]))
		e.died.connect(_on_enemy_died)
		world.add_child(e)
		enemies_alive += 1
		i += 1


func _check_win() -> void:
	if groups_spawned >= GROUPS.size() and enemies_alive == 0:
		GameState.set_phase(GameState.Phase.WIN)
		hud.banner("", 0.0)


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
	var x: float = clampf(camera.get_screen_center_position().x, 180.0, STAGE_WIDTH - 180.0)
	player.revive(Vector2(x, 825.0))
	hud.banner("BACK IN THE FIGHT!", 1.0)
