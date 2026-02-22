# res://scripts/DarknessSystem.gd
extends CanvasLayer

# The shader code is embedded as a string so no external .gdshader file is needed
const DARKNESS_SHADER := """
shader_type canvas_item;

uniform vec2  player_light_pos  = vec2(0.5, 0.5);
uniform float player_light_radius : hint_range(0.0, 0.6) = 0.28;
uniform float player_edge_softness : hint_range(0.01, 0.2) = 0.08;

uniform vec2  camp_light_pos    = vec2(0.5, 0.5);
uniform float camp_light_radius : hint_range(0.0, 1.0) = 0.45;
uniform float camp_edge_softness : hint_range(0.01, 0.3) = 0.15;
uniform float camp_light_active : hint_range(0.0, 1.0) = 0.0;

uniform float darkness_alpha : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// Player light circle (tight, follows player)
	float player_dist = distance(UV, player_light_pos);
	float player_mask = smoothstep(player_light_radius, player_light_radius - player_edge_softness, player_dist);
	
	// Camp floodlight (larger, softer edges, static position)
	float camp_dist = distance(UV, camp_light_pos);
	float camp_mask = smoothstep(camp_light_radius, camp_light_radius - camp_edge_softness, camp_dist);
	camp_mask *= camp_light_active;  // Fade in/out based on night phase
	
	// Combine both lights (additive blending)
	float combined_light = clamp(player_mask + camp_mask, 0.0, 1.0);
	
	COLOR = vec4(0.0, 0.0, 0.0, darkness_alpha * (1.0 - combined_light));
}
"""

var overlay       : ColorRect
var current_alpha : float = 0.0

@export var player_path : NodePath
@export var camp_path   : NodePath

var _player : Node2D
var _camp   : Node2D

func _ready() -> void:
	_player = get_node_or_null(player_path)
	_camp   = get_node_or_null(camp_path)

	# Build the overlay programmatically
	overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)

	var mat    := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = DARKNESS_SHADER
	mat.shader  = shader
	overlay.material = mat

	GameManager.time_updated.connect(_on_time_updated)

func _process(delta: float) -> void:
	var target := GameManager.get_darkness_target()
	current_alpha = lerp(current_alpha, target, delta * 1.8)

	var mat := overlay.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("darkness_alpha", current_alpha)
		_update_player_light(mat)
		_update_camp_light(mat)

func _update_player_light(mat: ShaderMaterial) -> void:
	if not is_instance_valid(_player):
		return

	# This updated math ensures the yellow light is centered on you
	var vp_size    := get_viewport().get_visible_rect().size
	var screen_pos := _player.get_global_transform_with_canvas().origin
	mat.set_shader_parameter("player_light_pos", screen_pos / vp_size)

	var radius : float = lerp(0.40, 0.18, current_alpha / 0.88)
	mat.set_shader_parameter("player_light_radius", radius)

func _update_camp_light(mat: ShaderMaterial) -> void:
	if not is_instance_valid(_camp):
		return

	# This math moves the red light from the top-left corner to the actual Camp
	var vp_size    := get_viewport().get_visible_rect().size
	var screen_pos := _camp.get_global_transform_with_canvas().origin
	mat.set_shader_parameter("camp_light_pos", screen_pos / vp_size)

	# Bumping the radius to 0.65 makes it a real floodlight
	mat.set_shader_parameter("camp_light_radius", 1.2)
	mat.set_shader_parameter("camp_edge_softness", 0.6)
	
	var camp_active : float = 0.0
	match GameManager.current_phase:
		GameManager.DayPhase.DAY: camp_active = 0.0
		GameManager.DayPhase.DUSK:
			var t := (GameManager.current_time - GameManager.DUSK_START) / (GameManager.NIGHT_START - GameManager.DUSK_START)
			camp_active = t
		GameManager.DayPhase.NIGHT: camp_active = 1.0
		GameManager.DayPhase.DAWN:
			var t := (GameManager.current_time - GameManager.DAWN_START) / (1.0 - GameManager.DAWN_START)
			camp_active = 1.0 - t
	
	mat.set_shader_parameter("camp_light_active", camp_active)

func _on_time_updated(_t: float) -> void:
	pass  # Driving via get_darkness_target() in _process is sufficient
