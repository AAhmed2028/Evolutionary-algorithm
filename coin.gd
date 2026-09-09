extends Area2D
@onready var animation_player= $animationplayer
@onready var game_manager: Node = %"Game Manager"
func _on_body_entered(body: Node2D) -> void:
	game_manager.add_point()
	animation_player.play("pickup")
	
	pass # Replace with function body.
