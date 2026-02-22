# res://scripts/EnemySpawnerDebug.gd
extends Node2D

## Enemy Spawner WITH DEBUG VISUALIZATION
## Re-calibrated for a steady, constant presence without the "meat wall"

@export var enemy_scene      : PackedScene
@export var base_interval    : float = 3.8  # Balanced between tactical and busy
@export var off_screen_buffer: float = 600.0 
@export var spawn_zone_depth : float = 1000.0 
@export var spawn_y_spread   : float = 60.0
@export var debug_enabled    : bool  = true

const CAMP_X     : float = 243.0
const CAMP_RANGE : float = 1700.0 

var spawn_timer : float = 0.0
var player      : Node2D
var camera      : Camera2D

func _ready() -> void:
	player = get_tree().get_first_node_in_group("player")
	camera = get_viewport().get_camera_2d()

func _process(delta: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(camera):
		return

	spawn_timer -= delta
	if spawn_timer <= 0.0:
		# Always spawn a wave (removed the day-skip roll)
		_spawn_wave()
		
		# Use GameManager multiplier to scale the interval
		var rate := GameManager.get_spawn_rate_multiplier()
		spawn_timer = base_interval / max(rate, 0.1)
	
	if debug_enabled:
		queue_redraw()

func _spawn_wave() -> void:
	# Night: 2-5 zombies | Day: 1-2 zombies
	# Keeps the player engaged without being overwhelming
	var count := randi_range(2, 5) if GameManager.is_night() else randi_range(1, 2)
	for i in range(count):
		_spawn_single()

func _spawn_single() -> void:
	if not enemy_scene:
		return

	var spawn_x : float = _calculate_spawn_x()
	var spawn_y : float = player.global_position.y + randf_range(-spawn_y_spread, spawn_y_spread)

	if debug_enabled:
		var player_x : float = player.global_position.x
		var at_camp  : bool = abs(player_x - CAMP_X) < CAMP_RANGE
		print("┌─ SPAWN EVENT (%s) ───────────" % ("NIGHT" if GameManager.is_night() else "DAY"))
		print("│ At Camp: %s | Spawn X: %.1f" % [at_camp, spawn_x])
		print("└───────────────────────────────────────")

	var enemy : Node = enemy_scene.instantiate()
	get_tree().current_scene.add_child(enemy) 
	enemy.global_position = Vector2(spawn_x, spawn_y)

func _calculate_spawn_x() -> float:
	var player_x     : float = player.global_position.x
	var at_camp      : bool  = abs(player_x - CAMP_X) < CAMP_RANGE
	
	var vp_size      : Vector2 = get_viewport_rect().size
	var cam_pos      : Vector2 = camera.global_position
	var screen_left  : float = cam_pos.x - (vp_size.x / 2.0)
	var screen_right : float = cam_pos.x + (vp_size.x / 2.0)
	
	if at_camp:
		var min_x : float = screen_right + off_screen_buffer
		var max_x : float = min_x + spawn_zone_depth
		return randf_range(min_x, max_x)
	else:
		# Weighted: 15% behind, 85% ahead
		if randf() < 0.15: 
			var min_x : float = screen_left - off_screen_buffer - spawn_zone_depth
			var max_x : float = screen_left - off_screen_buffer
			return randf_range(min_x, max_x)
		else:
			var min_x : float = screen_right + off_screen_buffer
			var max_x : float = min_x + spawn_zone_depth
			return randf_range(min_x, max_x)

# ─── Debug Visualization (unchanged) ──────────────────────────────────────────
func _draw() -> void:
	if not debug_enabled or not is_instance_valid(player) or not is_instance_valid(camera):
		return
	
	var player_x     : float = player.global_position.x
	var at_camp      : bool = abs(player_x - CAMP_X) < CAMP_RANGE
	var vp_size      : Vector2 = get_viewport_rect().size
	var cam_pos      : Vector2 = camera.global_position
	var screen_left  : float = cam_pos.x - (vp_size.x / 2.0)
	var screen_right : float = cam_pos.x + (vp_size.x / 2.0)
	
	var to_local = func(world_x: float) -> float:
		return world_x - global_position.x
	
	var camp_local  : float = to_local.call(CAMP_X)
	var range_l      : float = to_local.call(CAMP_X - CAMP_RANGE)
	var range_r      : float = to_local.call(CAMP_X + CAMP_RANGE)
	draw_line(Vector2(camp_local, -500), Vector2(camp_local, 500), Color.GREEN, 3.0)
	draw_line(Vector2(range_l, -500), Vector2(range_l, 500), Color.YELLOW, 2.0)
	draw_line(Vector2(range_r, -500), Vector2(range_r, 500), Color.YELLOW, 2.0)
	
	var scr_l : float = to_local.call(screen_left)
	var scr_r : float = to_local.call(screen_right)
	_draw_dashed_line(Vector2(scr_l, -400), Vector2(scr_l, 400), Color.WHITE, 2.0)
	_draw_dashed_line(Vector2(scr_r, -400), Vector2(scr_r, 400), Color.WHITE, 2.0)
	
	if at_camp:
		var s_min : float = to_local.call(screen_right + off_screen_buffer)
		var s_max : float = to_local.call(screen_right + off_screen_buffer + spawn_zone_depth)
		draw_rect(Rect2(s_min, -60, s_max - s_min, 120), Color(0.3, 0.5, 1.0, 0.3))
	else:
		var l_min : float = to_local.call(screen_left - off_screen_buffer - spawn_zone_depth)
		var l_max : float = to_local.call(screen_left - off_screen_buffer)
		draw_rect(Rect2(l_min, -60, l_max - l_min, 120), Color(1.0, 0.3, 0.3, 0.15))
		
		var r_min : float = to_local.call(screen_right + off_screen_buffer)
		var r_max : float = to_local.call(screen_right + off_screen_buffer + spawn_zone_depth)
		draw_rect(Rect2(r_min, -60, r_max - r_min, 120), Color(0.3, 0.5, 1.0, 0.3))

func _draw_dashed_line(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	var dir   : Vector2 = (to - from).normalized()
	var dist  : float = from.distance_to(to)
	var d_len : float = 20.0
	var g_len : float = 10.0
	var pos   : float = 0.0
	while pos < dist:
		var start : Vector2 = from + dir * pos
		var end   : Vector2 = from + dir * min(pos + d_len, dist)
		draw_line(start, end, color, width)
		pos += d_len + g_len
