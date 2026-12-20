extends Control

# Picking a difficulty saves it and continues to the game settings.

func _on_back_pressed() -> void:
	PianoManager.to_main_menu()

func _on_easy_pressed() -> void:
	_choose(PianoManager.Difficulty.EASY)

func _on_medium_pressed() -> void:
	_choose(PianoManager.Difficulty.MEDIUM)

func _on_advanced_pressed() -> void:
	_choose(PianoManager.Difficulty.ADVANCED)

func _choose(difficulty: PianoManager.Difficulty) -> void:
	PianoManager.difficulty = difficulty
	PianoManager.save_settings()
	PianoManager.to_settings_menu()
