# res://scripts/Player.gd
extends CharacterBody2D

# ─── Movement ─────────────────────────────────────────────────────────────────
const MOVE_SPEED      := 220.0
const VERTICAL_SPEED  := 130.0

# ─── Dodge ────────────────────────────────────────────────────────────────────
const DODGE_SPEED     := 520.0
const DODGE_DURATION  := 0.18
const DODGE_COOLDOWN  := 1.1

# ─── Health ───────────────────────────────────────────────────────────────────
@export var max_health : int = 100
var health             : int = max_health

# ─── Weapons ──────────────────────────────────────────────────────────────────
@export var bullet_scene    : PackedScene
@export var grenade_scene   : PackedScene   

var weapons      := ["pistol", "magnum", "rifle", "bow", "uzi", "shotgun", "grenade", "chainsaw"]
var weapon_index := 0

# ── Magazine sizes ─────────────────────────────────────────────────────────────
var magazine_size := {
	"pistol":   17,
	"magnum":   6,
	"rifle":    5,
	"bow":      1,
	"uzi":      32,
	"shotgun":  6,
}

var current_mag := {
	"pistol":   17,
	"magnum":   6,
	"rifle":    5,
	"bow":      1,
	"uzi":      32,
	"shotgun":  6,
}

var reserve_ammo := {
	"pistol":   -1,   
	"magnum":   18,
	"rifle":    20,
	"bow":      -1,   
	"uzi":      128,
	"shotgun":  32,
}

# ── Fire rate (seconds between shots) ─────────────────────────────────────────
var weapon_cooldown_max := {
	"pistol":   0.25,
	"magnum":   0.70,
	"rifle":    0.85,   
	"bow":      0.10,   
	"uzi":      0.05,   
	"shotgun":  0.70,
	"grenade":  0.80,
	"chainsaw": 0.20,   
}

# ── Base (body hit) damage ─────────────────────────────────────────────────────
var weapon_damage := {
	"pistol":   10,
	"magnum":   25,
	"rifle":    50,
	"bow":      50,
	"uzi":      4,
	"shotgun":  110,
	"grenade":  150,
	"chainsaw": 10,   
}

# ── Headshot multiplier per weapon ────────────────────────────────────────────
var weapon_headshot_mult := {
	"pistol":   2.0,
	"magnum":   2.0,
	"rifle":    2.0,
	"bow":      1.0,
	"uzi":      1.0,
	"shotgun":  2.0,
	"grenade":  1.0,   
	"chainsaw": 2.0,   
}

# ── Reload timings ─────────────────────────────────────────────────────────────
var reload_time := {
	"pistol":  1.3,
	"magnum":  1.5,
	"rifle":   1.9,
	"bow":     1.2,
	"uzi":     1.6,
	"shotgun": 0.35,   
}

# ─── Chainsaw ─────────────────────────────────────────────────────────────────
const CHAINSAW_MAX_FUEL    := 100.0
const CHAINSAW_FUEL_DRAIN  := 15.0   
const CHAINSAW_REFUEL_TIME := 2.0

var chainsaw_fuel   : float = CHAINSAW_MAX_FUEL
var is_refueling    : bool  = false
var refuel_timer    : float = 0.0
@onready var chainsaw_area : Area2D = $ChainSawArea

# ─── Grenade ──────────────────────────────────────────────────────────────────
var grenade_count : int = 4
const GRENADE_MAX : int = 4

# ─── Runtime state ────────────────────────────────────────────────────────────
@onready var sprite       : Sprite2D = $Sprite2D
@onready var bullet_spawn : Marker2D = $BulletSpawn

var speed_multiplier     := 1.0
var recovery_delay       := 0.0
var facing_right         := true
var shoot_timer          := 0.0
var is_dodging           := false
var dodge_timer          := 0.0
var dodge_cooldown_timer := 0.0
var dodge_dir            := Vector2.ZERO
var is_reloading         := false
var reload_timer         := 0.0

# ─── Ready ────────────────────────────────────────────────────────────────────
func _ready() -> void:
	add_to_group("player")
	chainsaw_area.monitoring = false   

# ─── Physics ──────────────────────────────────────────────────────────────────
func _physics_process(delta: float) -> void:
	# 🟢 PERSPECTIVE FIX: Sync depth with zombies
	z_index = int(global_position.y)

	dodge_cooldown_timer = max(0.0, dodge_cooldown_timer - delta)

	if not is_dodging:
		if recovery_delay > 0:
			recovery_delay -= delta
		else:
			speed_multiplier = lerp(speed_multiplier, 1.0, delta * 0.6)

	if is_dodging:
		_process_dodge(delta)
	else:
		_process_movement(delta)
		_process_shooting(delta)
		_process_reloading(delta)
		_process_chainsaw(delta)
		_check_dodge_input()
		_check_weapon_swap()

	move_and_slide()

# ─── Movement ─────────────────────────────────────────────────────────────────
func _process_movement(_delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_action_pressed("move_right"): dir.x =  1.0
	elif Input.is_action_pressed("move_left"): dir.x = -1.0
	if Input.is_action_pressed("move_up"):   dir.y = -1.0
	elif Input.is_action_pressed("move_down"): dir.y =  1.0

	var mouse_pos := get_global_mouse_position()
	sprite.flip_h = mouse_pos.x < global_position.x
	facing_right  = !sprite.flip_h

	chainsaw_area.position.x = 55.0 if facing_right else -55.0

	velocity.x = dir.x * MOVE_SPEED * speed_multiplier
	velocity.y = dir.y * VERTICAL_SPEED * speed_multiplier

# ─── Shooting ─────────────────────────────────────────────────────────────────
func _process_shooting(delta: float) -> void:
	shoot_timer -= delta

	if weapons[weapon_index] == "chainsaw":
		return

	if Input.is_action_pressed("shoot") and shoot_timer <= 0.0:
		if is_reloading and weapons[weapon_index] == "shotgun":
			is_reloading = false
			reload_timer = 0.0
		if not is_reloading:
			_fire()

func _fire() -> void:
	var weapon : String = weapons[weapon_index]

	if weapon == "grenade":
		_throw_grenade()
		return

	if current_mag[weapon] <= 0:
		_try_reload()
		return

	current_mag[weapon] -= 1
	shoot_timer = weapon_cooldown_max[weapon]

	if not bullet_scene:
		return

	var mouse_pos   := get_global_mouse_position()
	var base_dir    := (mouse_pos - bullet_spawn.global_position).normalized()
	var head_mult  : float = weapon_headshot_mult[weapon]

	if weapon == "shotgun":
		for i in range(5):
			var angle := randf_range(-0.28, 0.28)
			_spawn_bullet(base_dir.rotated(angle), weapon_damage[weapon] / 5, head_mult)
	else:
		_spawn_bullet(base_dir, weapon_damage[weapon], head_mult)

func _spawn_bullet(dir: Vector2, dmg: int, head_mult: float = 2.0) -> void:
	var b : Node = bullet_scene.instantiate()
	
	# ✅ FIX 1: Use root so bullets don't inherit the background's position offset
	get_tree().root.add_child(b) 
	
	# ✅ FIX 2: Use global_position to ensure it spawns at the barrel, regardless of background movement
	b.global_position = bullet_spawn.global_position 
	
	b.direction       = dir
	b.damage          = dmg
	b.headshot_mult   = head_mult
	b.shooter         = self   
	
	_broadcast_gunshot_noise()

# ─── Chainsaw ─────────────────────────────────────────────────────────────────
func _process_chainsaw(delta: float) -> void:
	var is_chainsaw : bool = weapons[weapon_index] == "chainsaw"

	if is_refueling:
		refuel_timer -= delta
		if refuel_timer <= 0.0:
			chainsaw_fuel = CHAINSAW_MAX_FUEL
			is_refueling  = false
		chainsaw_area.monitoring = false
		return

	if is_chainsaw and Input.is_action_just_pressed("reload") and not is_refueling:
		if chainsaw_fuel < CHAINSAW_MAX_FUEL:
			_start_refuel()
			return

	var held : bool = is_chainsaw and Input.is_action_pressed("shoot") and chainsaw_fuel > 0.0
	chainsaw_area.monitoring = held

	if not held:
		return

	chainsaw_fuel -= CHAINSAW_FUEL_DRAIN * delta
	if chainsaw_fuel <= 0.0:
		chainsaw_fuel = 0.0
		_start_refuel()
		return

	if shoot_timer <= 0.0:
		shoot_timer = weapon_cooldown_max["chainsaw"]
		_chainsaw_damage_tick()

func _start_refuel() -> void:
	is_refueling             = true
	refuel_timer             = CHAINSAW_REFUEL_TIME
	chainsaw_area.monitoring = false

func _chainsaw_damage_tick() -> void:
	var head_mult : float = weapon_headshot_mult["chainsaw"]

	for area in chainsaw_area.get_overlapping_areas():
		var enemy : Node = area.get_parent()
		if not is_instance_valid(enemy) or not enemy.is_in_group("enemies"):
			continue

		var dmg : int = weapon_damage["chainsaw"]
		if area.name == "HeadArea":
			dmg = int(dmg * head_mult)

		if enemy.has_method("take_damage"):
			enemy.take_damage(dmg, self)   

# ─── Grenade ──────────────────────────────────────────────────────────────────
func _throw_grenade() -> void:
	if grenade_count <= 0 or not grenade_scene:
		return

	grenade_count -= 1
	shoot_timer    = weapon_cooldown_max["grenade"]

	var g : Node = grenade_scene.instantiate()
	
	# ✅ FIX 3: Same logic for grenades
	get_tree().root.add_child(g)
	g.global_position = bullet_spawn.global_position
	
	g.throw_target    = get_global_mouse_position()
	g.damage          = weapon_damage["grenade"]
	g.thrower         = self
	
	_broadcast_gunshot_noise()

# ─── Reloading ────────────────────────────────────────────────────────────────
func _process_reloading(delta: float) -> void:
	var weapon : String = weapons[weapon_index]

	if weapon == "grenade" or weapon == "chainsaw":
		is_reloading = false
		return

	if Input.is_action_just_pressed("reload") and not is_reloading:
		_try_reload()

	if not is_reloading:
		return

	reload_timer -= delta
	if weapon == "shotgun":
		if reload_timer <= 0.0: _load_shotgun_shell()
	else:
		if reload_timer <= 0.0: _finish_reload()

func _try_reload() -> void:
	var weapon : String = weapons[weapon_index]
	if weapon == "grenade" or weapon == "chainsaw":
		return
	if current_mag[weapon] >= magazine_size[weapon] or reserve_ammo[weapon] == 0:
		return
	is_reloading = true
	reload_timer = reload_time[weapon]

func _load_shotgun_shell() -> void:
	var weapon : String = weapons[weapon_index]
	if reserve_ammo[weapon] > 0:
		reserve_ammo[weapon] -= 1
		current_mag[weapon]  += 1
	if current_mag[weapon] >= magazine_size[weapon] or reserve_ammo[weapon] <= 0:
		is_reloading = false
		reload_timer = 0.0
	else:
		reload_timer = reload_time[weapon]

func _finish_reload() -> void:
	var weapon   : String = weapons[weapon_index]
	var needed   : int    = magazine_size[weapon] - current_mag[weapon]
	if reserve_ammo[weapon] == -1:
		current_mag[weapon] = magazine_size[weapon]
	else:
		var available : int = min(needed, reserve_ammo[weapon])
		current_mag[weapon]    += available
		reserve_ammo[weapon]   -= available
	is_reloading = false
	reload_timer = 0.0

# ─── Dodge ────────────────────────────────────────────────────────────────────
func _check_dodge_input() -> void:
	if Input.is_action_just_pressed("dodge") and dodge_cooldown_timer <= 0.0:
		_start_dodge()

func _start_dodge() -> void:
	is_dodging           = true
	dodge_timer          = DODGE_DURATION
	dodge_cooldown_timer = DODGE_COOLDOWN
	var input := Vector2(Input.get_axis("move_left","move_right"), Input.get_axis("move_up","move_down"))
	dodge_dir = input.normalized() if input.length() > 0.1 else (get_global_mouse_position() - global_position).normalized()
	set_collision_layer_value(2, false)

func _process_dodge(delta: float) -> void:
	dodge_timer -= delta
	velocity = dodge_dir * DODGE_SPEED
	if dodge_timer <= 0.0:
		is_dodging = false
		set_collision_layer_value(2, true)
		speed_multiplier = 0.02
		recovery_delay   = 0.8

# ─── Weapon swap ──────────────────────────────────────────────────────────────
func _check_weapon_swap() -> void:
	if Input.is_action_just_pressed("weapon_next"):
		weapon_index = (weapon_index + 1) % weapons.size()
	elif Input.is_action_just_pressed("weapon_prev"):
		weapon_index = (weapon_index - 1 + weapons.size()) % weapons.size()

# ─── Damage / Death ───────────────────────────────────────────────────────────
func take_damage(amount: int) -> void:
	if is_dodging: return
	health = max(health - amount, 0)
	if health == 0: _die()

func _die() -> void:
	set_physics_process(false)
	await get_tree().create_timer(1.0).timeout
	get_tree().reload_current_scene()

# ─── Noise Broadcasting ───────────────────────────────────────────────────────
func _broadcast_gunshot_noise() -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.has_method("hear_noise"):
			enemy.hear_noise(global_position, self)

# ─── HUD Accessors ────────────────────────────────────────────────────────────
func get_current_weapon() -> String:
	return weapons[weapon_index]

func get_current_ammo() -> int:
	match weapons[weapon_index]:
		"grenade":  return grenade_count
		"chainsaw": return int(chainsaw_fuel)
		_:          return current_mag[weapons[weapon_index]]

func get_reserve_ammo() -> int:
	match weapons[weapon_index]:
		"grenade":  return GRENADE_MAX
		"chainsaw": return int(CHAINSAW_MAX_FUEL)
		_:          return reserve_ammo[weapons[weapon_index]]

func get_magazine_size() -> int:
	match weapons[weapon_index]:
		"grenade":  return GRENADE_MAX
		"chainsaw": return int(CHAINSAW_MAX_FUEL)
		_:          return magazine_size[weapons[weapon_index]]

func is_currently_reloading() -> bool:
	if weapons[weapon_index] == "chainsaw": return is_refueling
	return is_reloading
