# res://scripts/Camp.gd
extends Area2D

@export var camp_label : Label  # optional UI feedback node

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		GameManager.player_at_camp = true
		print("Returned to camp!")
		if camp_label:
			camp_label.text = "CAMP — Safe Zone"
			camp_label.visible = true

func _on_body_exited(body: Node) -> void:
	if body.is_in_group("player"):
		GameManager.player_at_camp = false
		if camp_label:
			camp_label.visible = false
