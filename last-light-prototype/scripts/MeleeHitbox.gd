# res://scripts/MeleeHitbox.gd
extends Area2D

## MeleeHitbox — Updated for Layer 8 Area Detection (Option A)

# ─── Configuration ────────────────────────────────────────────────────────────
const SWING_DURATION := 0.15  
const KNOCKBACK      := 180.0 

# ─── Set by Player.gd ─────────────────────────────────────────────────────────
var damage       : int  = 65
var facing_right : bool = true
var head_mult    : float = 2.0 # Allow player.gd to pass the weapon's multiplier

# ─── Tracking ─────────────────────────────────────────────────────────────────
var _already_hit_ids : Array = [] # Track IDs to prevent hitting head AND body of same enemy

# ─── Ready ────────────────────────────────────────────────────────────────────
func _ready() -> void:
	# CHANGE: Connect to area_entered for Layer 8 detection
	area_entered.connect(_on_area_entered)
	
	_play_swing_visual()
	_run_lifetime()

func _run_lifetime() -> void:
	await get_tree().physics_frame
	
	# Initial check for overlaps already inside the swing
	for area in get_overlapping_areas():
		_hit(area)
	
	await get_tree().create_timer(SWING_DURATION).timeout
	queue_free()

# ─── Hit Logic ────────────────────────────────────────────────────────────────
func _on_area_entered(area: Area2D) -> void:
	_hit(area)

func _hit(area: Area2D) -> void:
	# 1. Filter for our specific hitbox names
	if area.name != "HeadArea" and area.name != "BodyArea":
		return
		
	var enemy = area.get_parent()
	
	# 2. Prevent hitting the same zombie twice in one swing (even if we hit head and body)
	if enemy.get_instance_id() in _already_hit_ids:
		return
	
	_already_hit_ids.append(enemy.get_instance_id())
	
	# 3. Apply Damage with Headshot Multiplier logic
	if enemy.has_method("take_damage"):
		var final_damage = damage
		if area.name == "HeadArea":
			final_damage = int(damage * head_mult)
			
		enemy.take_damage(final_damage)
	
	# 4. Apply knockback
	if enemy is CharacterBody2D:
		var knockback_dir := Vector2.RIGHT if facing_right else Vector2.LEFT
		enemy.velocity += knockback_dir * KNOCKBACK

# ─── Visual (Placeholder) ─────────────────────────────────────────────────────
func _play_swing_visual() -> void:
	var slash := ColorRect.new()
	slash.size = Vector2(72, 32)
	slash.position = Vector2(0, -16)
	slash.color = Color(1.0, 1.0, 1.0, 0.55)
	add_child(slash)
	
	var tween := create_tween()
	tween.tween_property(slash, "modulate", Color(1, 1, 1, 0), SWING_DURATION)
