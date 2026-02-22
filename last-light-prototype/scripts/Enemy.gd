# res://scripts/Enemy.gd
extends CharacterBody2D

## Union City-style Zombie AI with TLS2 Calibrated Speeds and Fan-Out Steering

# ─── Enums ────────────────────────────────────────────────────────────────────
enum State { IDLE, WANDER, ALERTED, CHASE, SIEGE }

# ─── Exported Stats ───────────────────────────────────────────────────────────
@export var max_health    : int   = 100
@export var contact_dmg   : int   = 10
@export var attack_rate   : float = 0.9

# ─── TLS2 Calibrated Speeds ──────────────────────────────────────────────────
const DAY_SPEED    := 75.0   # Purposeful walk (TLS2 style)
const NIGHT_SPEED  := 100.0  # The "Testing Anchor" - steady pressure
const ACCEL        := 6.0    # Snappy enough to handle the higher speeds

# ─── Steering & Pack Logic ───────────────────────────────────────────────────
const SEPARATION_RADIUS := 60.0  # Distance at which zombies push apart
const SEPARATION_FORCE  := 450.0 # Strength of the "Fan Out" effect
const JOSTLE_STRENGTH   := 8.0

# ─── Detection Parameters ─────────────────────────────────────────────────────
const SIGHT_RANGE        := 320.0  
const SIGHT_ANGLE        := 110.0  
const HEARING_RANGE      := 450.0  
const SOCIAL_ALERT_RANGE := 200.0  

# ─── De-Aggro & Attack ────────────────────────────────────────────────────────
const DEAGGRO_TIME        := 20.0    
const DEAGGRO_DISTANCE    := 1100.0  

# CALIBRATED FOR FEET-ONLY COLLISIONS:
const ATTACK_DIST_X       := 45.0
const ATTACK_DIST_Y       := 35.0
const WANDER_CHANCE       := 0.005  

# ─── Runtime Variables ────────────────────────────────────────────────────────
var health            : int     = max_health
var attack_timer      : float   = 0.0
var player            : Node2D
var target_node       : Node2D  = null
var current_state     : State   = State.IDLE
var aggro_source      : Node2D  = null   
var personal_offset   := Vector2.ZERO 

var wander_direction  := Vector2.ZERO
var wander_timer      : float = 0.0
var time_since_seen   : float = 0.0   
var last_known_pos    : Vector2 = Vector2.ZERO

# ─── Ready ────────────────────────────────────────────────────────────────────
func _ready() -> void:
	add_to_group("enemies")
	player = get_tree().get_first_node_in_group("player")
	
	personal_offset = Vector2(
		randf_range(-45.0, 45.0), 
		randf_range(-70.0, 70.0)
	)
	
	if GameManager.has_signal("day_phase_changed"):
		GameManager.day_phase_changed.connect(_on_phase_changed)
	
	_update_state_for_phase(GameManager.current_phase)

# ─── Physics ──────────────────────────────────────────────────────────────────
func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		return

	z_index = int(global_position.y)

	attack_timer -= delta
	_update_ai_state(delta)
	_apply_movement(delta)
	_process_attack()

# ─── AI State Machine ─────────────────────────────────────────────────────────
func _update_ai_state(delta: float) -> void:
	_resolve_target()
	
	if is_instance_valid(target_node) and target_node.is_in_group("barricades"):
		current_state = State.SIEGE
		return

	if GameManager.is_night():
		current_state = State.CHASE
		aggro_source  = player
		return

	var can_see_player := _check_sight()
	var dist_to_player := global_position.distance_to(player.global_position)

	match current_state:
		State.IDLE, State.WANDER:
			if can_see_player:
				_trigger_aggro(player, "sight")
			elif current_state == State.IDLE and randf() < WANDER_CHANCE:
				_start_wandering()
		
		State.ALERTED:
			if can_see_player:
				_trigger_aggro(player, "sight")
			elif global_position.distance_to(last_known_pos) < 50.0:
				current_state = State.IDLE
		
		State.CHASE:
			if can_see_player:
				time_since_seen = 0.0
				last_known_pos  = player.global_position
			else:
				time_since_seen += delta
				if dist_to_player > DEAGGRO_DISTANCE:
					_deaggro("distance")
				elif time_since_seen > DEAGGRO_TIME:
					_deaggro("timeout")

func _apply_movement(delta: float) -> void:
	var target_speed = NIGHT_SPEED if GameManager.is_night() else DAY_SPEED
	var jostle: float = sin(Time.get_ticks_msec() * 0.005 + get_instance_id()) * JOSTLE_STRENGTH
	
	match current_state:
		State.IDLE:
			velocity.x = move_toward(velocity.x, 0, ACCEL)
		
		State.WANDER:
			velocity.x = move_toward(velocity.x, wander_direction.x * (target_speed * 0.5), ACCEL)
			wander_timer -= delta
			if wander_timer <= 0.0:
				current_state = State.IDLE
		
		State.ALERTED:
			var to_alert := last_known_pos - global_position
			velocity.x = move_toward(velocity.x, sign(to_alert.x) * target_speed * 0.7, ACCEL)
			velocity.y = clamp(to_alert.y * 1.5 + jostle, -100.0, 100.0)
		
		State.CHASE:
			var raw_target := aggro_source.global_position if is_instance_valid(aggro_source) else player.global_position
			var effective_target := raw_target + personal_offset
			var to_target := (effective_target - global_position).normalized()
			
			var separation_vector := Vector2.ZERO
			var neighbors = get_tree().get_nodes_in_group("enemies")
			
			for neighbor in neighbors:
				if neighbor != self and is_instance_valid(neighbor):
					var dist = global_position.distance_to(neighbor.global_position)
					if dist < SEPARATION_RADIUS:
						separation_vector -= (neighbor.global_position - global_position).normalized() * (SEPARATION_RADIUS / (dist + 1.0))
			
			var final_dir = (to_target * 1.0) + (separation_vector * 0.7)

			velocity.x = move_toward(velocity.x, final_dir.x * target_speed, ACCEL)
			velocity.y = move_toward(velocity.y, (final_dir.y * target_speed) + jostle, ACCEL)
		
		State.SIEGE:
			if is_instance_valid(target_node):
				var to_wall := target_node.global_position - global_position
				velocity.x = move_toward(velocity.x, sign(to_wall.x) * target_speed, ACCEL)
				velocity.y = jostle 

	if velocity.x != 0.0:
		$Sprite2D.flip_h = velocity.x < 0.0
	
	move_and_slide()

# ─── Target Resolution & Sight ───────────────────────────────────────────────
func _check_sight() -> bool:
	var to_player := player.global_position - global_position
	var dist      := to_player.length()
	if dist > SIGHT_RANGE: return false
	var forward := Vector2.RIGHT if not $Sprite2D.flip_h else Vector2.LEFT
	var angle   := forward.angle_to(to_player)
	return abs(rad_to_deg(angle)) < SIGHT_ANGLE / 2.0

func _trigger_aggro(source: Node2D, reason: String) -> void:
	if current_state == State.CHASE: return
	current_state = State.CHASE
	aggro_source  = source
	time_since_seen = 0.0
	last_known_pos  = source.global_position
	_alert_nearby_zombies()

func _alert_nearby_zombies() -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy == self or not is_instance_valid(enemy): continue
		if global_position.distance_to(enemy.global_position) < SOCIAL_ALERT_RANGE:
			if enemy.current_state in [State.IDLE, State.WANDER]:
				enemy._social_alert(global_position)

func _social_alert(alert_pos: Vector2) -> void:
	if current_state in [State.CHASE, State.SIEGE]: return
	current_state = State.ALERTED
	last_known_pos = alert_pos

func _deaggro(reason: String) -> void:
	current_state    = State.IDLE
	aggro_source     = null
	time_since_seen  = 0.0

func hear_noise(noise_pos: Vector2, source: Node2D) -> void:
	if current_state == State.CHASE: return
	if global_position.distance_to(noise_pos) < HEARING_RANGE:
		current_state = State.ALERTED
		last_known_pos = noise_pos

func _resolve_target() -> void:
	var dist_to_p = global_position.distance_to(player.global_position)
	if dist_to_p < 60.0:
		target_node = player
		return

	var barricades := get_tree().get_nodes_in_group("barricades")
	var closest_b  : Node2D = null
	var min_dist_b: float = 999999.0
	var dir_to_p: float = sign(player.global_position.x - global_position.x)

	for b in barricades:
		if is_instance_valid(b):
			var dist_to_b: float = global_position.distance_to(b.global_position)
			var dir_to_b: float = sign(b.global_position.x - global_position.x)
			if dir_to_b == dir_to_p:
				if abs(b.global_position.y - global_position.y) < 150.0 and dist_to_b < min_dist_b:
					min_dist_b = dist_to_b
					closest_b  = b

	target_node = closest_b if closest_b and min_dist_b < dist_to_p else player

func _start_wandering() -> void:
	current_state    = State.WANDER
	wander_direction = Vector2(randf_range(-1, 1), randf_range(-0.5, 0.5)).normalized()
	wander_timer     = randf_range(1.0, 3.0)

func _process_attack() -> void:
	if not is_instance_valid(target_node): return
	
	var dist = global_position.distance_to(target_node.global_position)
	var can_attack: bool = false
	
	if target_node.is_in_group("barricades"):
		# Barricades are wide; using a generous distance check.
		can_attack = dist < 110.0
	else:
		var diff_x: float = abs(target_node.global_position.x - global_position.x)
		var diff_y: float = abs(target_node.global_position.y - global_position.y)
		can_attack = diff_x < ATTACK_DIST_X and diff_y < ATTACK_DIST_Y
	
	if can_attack and attack_timer <= 0.0:
		_attack(target_node)

func _attack(target: Node2D) -> void:
	attack_timer = attack_rate
	
	# Check root or parent for damage method
	if target.has_method("take_damage"):
		target.take_damage(contact_dmg)
	elif is_instance_valid(target.get_parent()) and target.get_parent().has_method("take_damage"):
		target.get_parent().take_damage(contact_dmg)

func take_damage(amount: int, attacker: Node2D = null) -> void:
	health -= amount
	if is_instance_valid(attacker) and current_state != State.CHASE:
		_trigger_aggro(attacker, "pain")
	if health <= 0:
		queue_free()
	else:
		$Sprite2D.modulate = Color(2.0, 0.5, 0.5)
		await get_tree().create_timer(0.1).timeout
		if is_instance_valid(self):
			$Sprite2D.modulate = _get_phase_color()

func _get_phase_color() -> Color:
	return Color(0.4, 0.1, 0.1) if GameManager.is_night() else Color.WHITE

func _on_phase_changed(phase: GameManager.DayPhase) -> void:
	$Sprite2D.modulate = _get_phase_color()
	_update_state_for_phase(phase)

func _update_state_for_phase(phase: GameManager.DayPhase) -> void:
	if phase == GameManager.DayPhase.NIGHT:
		current_state = State.CHASE
		aggro_source  = player
	else:
		if current_state != State.CHASE: current_state = State.IDLE
