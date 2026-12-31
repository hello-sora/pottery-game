extends Control


func _input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventKey) and event.is_pressed():
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file("res://scenes/studio/clay_prep.tscn")
