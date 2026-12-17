extends Control
	

func _ready():
	if !PianoManager.is_loaded:
		%Play.disabled = true
		%ErrorLabel.text = "Error: Could not load piano plugin :/"
		%ErrorLabel.show()

func _on_play_pressed() -> void:
	PianoManager.start_game();

func _on_close_pressed() -> void:
	get_tree().quit()
