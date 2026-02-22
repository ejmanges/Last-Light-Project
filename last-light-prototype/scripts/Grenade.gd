# res://scripts/Grenade.gd
extends Node2D

## Grenade — thrown in a parabolic arc toward the mouse cursor.
## The target is clamped to MAX_THROW_RANGE so it never flies off-screen.
## On detonation, deals AoE damage with distance falloff.

# ─── Configuration ────────────────────────────────────────────────────────────
const MAX_THROW_RANGE := 380.0  # Max distance from throw origin (pixels)
const FLIGHT_TIME     := 0.85   # Fixed arc duration — keeps arc height consistent
const GRAVITY         := 600.0  # Must match Grenade's own gravity sim below
const FUSE_TIME       := FLIGHT_TIME + 0.05  # Explodes just after landing
const BLAST_RADIUS    := 110.0  # AoE radius in pixels

# ─── Set by Player.gd (before add_child) ─────────────────────────────────────
var throw_target : Vector2 = Vector2.ZERO
var damage       : int     = 90
var thrower      : Node2D  = null   # Who threw this grenade (for pain response)

# ─── Runtime ──────────────────────────────────────────────────────────────────
var _velocity  : Vector2 = Vector2.ZERO
var _fuse      : float   = FUSE_TIME
var _exploded  := false

# ─── Ready ────────────────────────────────────────────────────────────────────
func _ready() -> void:
	# 1. Clamp the target to max throw range
	var to_target := throw_target - global_position
	if to_target.length() > MAX_THROW_RANGE:
		to_target = to_target.normalized() * MAX_THROW_RANGE
	var clamped_target := global_position + to_target
	
	# 2. Solve launch velocity for a fixed-time arc
	_calculate_arc_velocity(clamped_target)

func _calculate_arc_velocity(target: Vector2) -> void:
	# Given a fixed flight time, solve the initial velocity so the grenade
	# lands exactly at 'target'.
	#
	# Horizontal: x = vx * t  →  vx = dx / t
	# Vertical:   y = vy*t + 0.5*g*t²  →  vy = (dy - 0.5*g*t²) / t
	var displacement := target - global_position
	var t            := FLIGHT_TIME
	
	_velocity.x = displacement.x / t
	_velocity.y = (displacement.y - 0.5 * GRAVITY * t * t) / t

# ─── Physics ──────────────────────────────────────────────────────────────────
func _process(delta: float) -> void:
	if _exploded:
		return
	
	# Apply gravity each frame
	_velocity.y += GRAVITY * delta
	global_position += _velocity * delta
	
	# Tumble sprite
	rotation += 5.5 * delta
	
	# Countdown fuse
	_fuse -= delta
	if _fuse <= 0.0:
		_explode()

# ─── Explosion ────────────────────────────────────────────────────────────────
func _explode() -> void:
	_exploded = true
	set_process(false)
	
	# Deal damage with distance falloff
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		var dist : float = global_position.distance_to(enemy.global_position)
		if dist <= BLAST_RADIUS:
			# Full damage at centre, 30% at blast edge
			var falloff : float = 1.0 - (dist / BLAST_RADIUS) * 0.7
			if enemy.has_method("take_damage"):
				enemy.take_damage(int(damage * falloff), thrower)
	
	_play_explosion_visual()

func _play_explosion_visual() -> void:
	# Placeholder expanding flash — replace with particles/AnimatedSprite2D later
	var circle := ColorRect.new()
	circle.size     = Vector2(BLAST_RADIUS * 2.0, BLAST_RADIUS * 2.0)
	circle.position = Vector2(-BLAST_RADIUS, -BLAST_RADIUS)
	circle.color    = Color(1.0, 0.55, 0.1, 0.9)
	add_child(circle)
	
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(circle, "scale",    Vector2(1.9, 1.9), 0.25)
	tween.tween_property(circle, "modulate", Color(1, 1, 1, 0), 0.25)
	await tween.finished
	queue_free()
