# res://scripts/HUD.gd
extends CanvasLayer

@onready var health_bar    : ProgressBar = find_child("HealthBar")
@onready var health_label  : Label       = find_child("HealthLabel")
@onready var weapon_label  : Label       = find_child("WeaponLabel")
@onready var ammo_label    : Label       = find_child("AmmoLabel")
@onready var time_label    : Label       = find_child("TimeLabel")
@onready var phase_label   : Label       = find_child("PhaseLabel")

# Node structure
@onready var structure_row   = find_child("StructureRow")
@onready var structure_label = find_child("StructureLabel") # Barricade Line
@onready var location_label  = find_child("LocationLabel")  # Location Line

var player : Node

# Adjusted range for tighter camp feedback
const CAMP_X     : float = 243.0
const CAMP_RANGE : float = 1100.0 

func _ready() -> void:
	player = get_tree().get_first_node_in_group("player")
	
	GameManager.day_phase_changed.connect(_on_phase_changed)
	GameManager.time_updated.connect(_on_time_updated)
	
	if is_instance_valid(player):
		_update_weapon_ui()
		_update_barricade_ui()
	
	_on_phase_changed(GameManager.current_phase) 

func _process(_delta: float) -> void:
	if not is_instance_valid(player): return

	_update_hp_ui()
	_update_weapon_ui()
	_update_barricade_ui()

func _update_hp_ui() -> void:
	if health_bar:
		health_bar.value = float(player.health) / float(player.max_health) * 100.0
	if health_label:
		health_label.text = "HP: %d / %d" % [player.health, player.max_health]

func _update_barricade_ui() -> void:
	if not structure_row or not is_instance_valid(player): return
	
	# Keep the row visible now so "Exploring" can be seen
	structure_row.visible = true
	
	# Determine location status
	var in_camp : bool = abs(player.global_position.x - CAMP_X) < CAMP_RANGE
	
	if in_camp:
		location_label.text = "HOME CAMP — Safe Zone"
	else:
		location_label.text = "EXPLORING — Stay Alert"

	# Barricade logic remains persistent
	var barricades = get_tree().get_nodes_in_group("barricades")
	if barricades.size() > 0:
		var b = barricades[0]
		if is_instance_valid(b):
			var hp_display = max(0, b.health)
			structure_label.text = "BARRICADE: %d / %d" % [hp_display, b.max_health]
	else:
		# Persists at 0 if the barricade is gone
		structure_label.text = "BARRICADE: 0 / 100"

func _update_weapon_ui() -> void:
	if not is_instance_valid(player) or not weapon_label: return
	weapon_label.text = "[ %s ]" % player.get_current_weapon().to_upper()
	
	if ammo_label:
		var mag = player.get_current_ammo()
		var reserve = player.get_reserve_ammo()
		ammo_label.text = "AMMO: %d / %s" % [mag, "∞" if reserve == -1 else str(reserve)]

func _on_time_updated(t: float) -> void:
	var total_minutes = int(t * 14 * 60)
	var hour = 8 + (total_minutes / 60)
	var minute = total_minutes % 60
	var suffix = "AM" if hour < 12 else "PM"
	var display_hour = hour if hour <= 12 else hour - 12
	if display_hour == 0: display_hour = 12
	
	if time_label:
		time_label.text = "%d:%02d %s" % [display_hour, minute, suffix]

func _on_phase_changed(phase) -> void:
	if phase_label:
		var names := {
			GameManager.DayPhase.DAY: " — SCAVENGING",
			GameManager.DayPhase.DUSK: " — SUNSET",
			GameManager.DayPhase.NIGHT: " — NIGHTFALL",
			GameManager.DayPhase.DAWN: " — DAWN"
		}
		phase_label.text = names.get(phase, "")
