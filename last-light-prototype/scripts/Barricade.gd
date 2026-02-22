# res://scripts/Barricade.gd
extends StaticBody2D

## Barricade — blocks enemies but not the player.

@export var max_health : int = 150
var health             : int = max_health

func _ready() -> void:
	add_to_group("barricades")
	# Ensure the sprite starts with normal modulation
	$Sprite2D.modulate = Color.WHITE

# ─── Damage ───────────────────────────────────────────────────────────────────
func take_damage(amount: int) -> void:
	health -= amount
	
	# DEBUG: This will confirm the Enemy is successfully calling this function
	print("BARRIER HIT! HP REMAINING: ", health) 
	
	_show_damage_tint()
	if health <= 0:
		_break()

func _show_damage_tint() -> void:
	# Feedback flash
	$Sprite2D.modulate = Color(1.4, 0.8, 0.5) 
	await get_tree().create_timer(0.1).timeout
	
	if is_instance_valid(self) and health > 0:
		# Visual indicator of durability: gets "bloodier/darker" as it breaks
		var ratio : float = float(health) / float(max_health)
		$Sprite2D.modulate = Color(1.0, 0.4 + (ratio * 0.6), 0.4 + (ratio * 0.6))

func _break() -> void:
	# The queue_free() will remove it from the "barricades" group automatically
	queue_free()

# ─── HUD helper ───────────────────────────────────────────────────────────────
func get_health_ratio() -> float:
	return float(health) / float(max_health)
