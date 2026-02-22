# res://scripts/Bullet.gd
extends Area2D

## Bullet — kinematic projectile with headshot detection and attacker tracking.
## Passes the player reference to enemies so they know who shot them (pain response).

var direction      : Vector2 = Vector2.RIGHT
var speed          : float   = 3000.0  # Restored to your original fast speed
var damage         : int     = 20
var headshot_mult  : float   = 2.0
var lifetime       : float   = 1.8
var shooter        : Node2D  = null    # Track who fired this bullet

var _hit_enemy_ids : Array = []

func _ready() -> void:
	rotation = direction.angle()
	area_entered.connect(_on_area_entered)

func _process(delta: float) -> void:
	position += direction * speed * delta
	lifetime  -= delta
	if lifetime <= 0.0:
		queue_free()

func _on_area_entered(area: Area2D) -> void:
	var enemy : Node = area.get_parent()

	# Check for Hitbox areas
	if not is_instance_valid(enemy) or not (area.name == "HeadArea" or area.name == "BodyArea"):
		return

	var enemy_id := enemy.get_instance_id()
	if enemy_id in _hit_enemy_ids:
		return
	_hit_enemy_ids.append(enemy_id)

	# Explicitly typed to avoid Variant errors
	var final_damage : int = 0
	if area.name == "HeadArea":
		final_damage = int(damage * headshot_mult)
	else:
		final_damage = damage

	if enemy.has_method("take_damage"):
		# Pass shooter reference for pain response (Union City style aggro)
		enemy.take_damage(final_damage, shooter)

	queue_free()
