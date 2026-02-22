# res://scripts/CameraControllerAdvanced.gd
extends Camera2D

## Advanced camera with smooth camp/exploration transitions and anti-flicker

# ─── Configuration ────────────────────────────────────────────────────────────
@export_group("References")
@export var player_path : NodePath

@export_group("Camp Lock")
@export var camp_position := Vector2(960, 540)  # Fixed camera position at camp
@export var lock_at_camp_start := true          # Start locked at camp on ready

@export_group("Exploration Threshold")
## X position where camera STARTS following player (moving right)
@export var exploration_threshold := 400.0
## X position where camera STOPS following (moving left) - prevents flicker
@export var return_threshold := 350.0

@export_group("Smoothing")
## How fast camera catches up to player when entering exploration mode
@export var follow_speed := 6.0
## How fast camera returns to camp when player walks back
@export var return_speed := 4.0
## How fast the blend value changes (higher = snappier mode switch)
@export var blend_speed := 5.0

@export_group("Follow Constraints")
## Lock Y-axis to camp height (classic side-scroller feel)
@export var lock_y_axis := false
## Clamp camera movement to level bounds
@export var use_bounds := false
@export var bounds_left := -1000.0
@export var bounds_right := 3000.0
@export var bounds_top := 0.0
@export var bounds_bottom := 1080.0

# ─── Runtime State ────────────────────────────────────────────────────────────
var _player : Node2D
var _blend := 0.0  # 0.0 = camp mode, 1.0 = follow mode

# ─── Initialization ───────────────────────────────────────────────────────────
func _ready() -> void:
	_player = get_node_or_null(player_path)
	
	if lock_at_camp_start:
		global_position = camp_position
		_blend = 0.0
	
	# Disable built-in smoothing (we control it manually)
	position_smoothing_enabled = false

# ─── Frame Update ─────────────────────────────────────────────────────────────
func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	
	# Update blend value based on player position (with hysteresis)
	_update_blend(delta)
	
	# Calculate where camera should be
	var target_pos := _calculate_target_position()
	
	# Apply bounds clamping if enabled
	if use_bounds:
		target_pos.x = clamp(target_pos.x, bounds_left, bounds_right)
		target_pos.y = clamp(target_pos.y, bounds_top, bounds_bottom)
	
	# Smoothly move to target
	var current_speed : float = lerp(return_speed, follow_speed, _blend)
	global_position = lerp(global_position, target_pos, delta * current_speed)

# ─── Blend Logic (Hysteresis) ─────────────────────────────────────────────────
func _update_blend(delta: float) -> void:
	var player_x := _player.global_position.x
	
	# Determine target blend based on threshold with hysteresis
	var target_blend := _blend
	
	if player_x > exploration_threshold:
		# Player moved right past exploration threshold
		target_blend = 1.0
	elif player_x < return_threshold:
		# Player moved left past return threshold
		target_blend = 0.0
	# else: in dead zone between thresholds, maintain current state
	
	# Smoothly interpolate blend
	_blend = lerp(_blend, target_blend, delta * blend_speed)

# ─── Position Calculation ─────────────────────────────────────────────────────
func _calculate_target_position() -> Vector2:
	var camp_pos := camp_position
	var follow_pos := _player.global_position
	
	# Optionally lock Y to camp height
	if lock_y_axis:
		follow_pos.y = camp_position.y
	
	# Blend between camp and follow position
	return lerp(camp_pos, follow_pos, _blend)

# ─── Debug Info ───────────────────────────────────────────────────────────────
func get_current_mode() -> String:
	return "FOLLOW" if _blend > 0.5 else "CAMP"

func get_blend_value() -> float:
	return _blend
