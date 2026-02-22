# res://scripts/GameManager.gd
extends Node

# ─── Signals ──────────────────────────────────────────────────────────────────
signal day_phase_changed(phase: DayPhase)
signal time_updated(normalized_time: float)

# ─── Enums ────────────────────────────────────────────────────────────────────
enum DayPhase { DAY, DUSK, NIGHT, DAWN }

# ─── Constants ────────────────────────────────────────────────────────────────
const DAY_DURATION   := 90.0   # seconds for one full cycle
const DUSK_START     := 0.60   # 60% of day = dusk begins
const NIGHT_START    := 0.72   # 72% of day = full night
const DAWN_START     := 0.90   # 90% of day = dawn / new day approaching

# Night modifiers
const NIGHT_SPEED_MULT  := 1.6
const NIGHT_SPAWN_MULT  := 2.8

# ─── State ────────────────────────────────────────────────────────────────────
var current_time   : float    = 0.0          # 0.0 → 1.0
var current_phase  : DayPhase = DayPhase.DAY
var player_at_camp : bool     = false
var is_paused      : bool     = false

# ─── Process ──────────────────────────────────────────────────────────────────
func _process(delta: float) -> void:
	if is_paused:
		return

	current_time += delta / DAY_DURATION
	if current_time >= 1.0:
		current_time = 0.0  # New day starts

	_update_phase()
	time_updated.emit(current_time)

func _update_phase() -> void:
	var new_phase: DayPhase

	if current_time >= DAWN_START:
		new_phase = DayPhase.DAWN
	elif current_time >= NIGHT_START:
		new_phase = DayPhase.NIGHT
	elif current_time >= DUSK_START:
		new_phase = DayPhase.DUSK
	else:
		new_phase = DayPhase.DAY

	if new_phase != current_phase:
		current_phase = new_phase
		day_phase_changed.emit(current_phase)

# ─── Helpers (polled by other scripts) ────────────────────────────────────────
func is_night() -> bool:
	return current_phase == DayPhase.NIGHT

func get_enemy_speed_multiplier() -> float:
	return NIGHT_SPEED_MULT if is_night() else 1.0

func get_spawn_rate_multiplier() -> float:
	return NIGHT_SPAWN_MULT if is_night() else 1.0

## Returns 0..1 darkness intensity for the DarknessSystem to lerp toward
func get_darkness_target() -> float:
	match current_phase:
		DayPhase.DAY:   return 0.0
		DayPhase.DUSK:
			# Smooth gradient across the dusk window
			var t := (current_time - DUSK_START) / (NIGHT_START - DUSK_START)
			return lerp(0.0, 0.88, t)
		DayPhase.NIGHT: return 0.88
		DayPhase.DAWN:
			var t := (current_time - DAWN_START) / (1.0 - DAWN_START)
			return lerp(0.88, 0.0, t)
	return 0.0
