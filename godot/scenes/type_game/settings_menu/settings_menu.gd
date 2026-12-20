extends Control

@onready var note_range_slider: HSlider = %NoteRange
@onready var range_value_label: Label = %RangeValueLabel
@onready var note_lines_selector: OptionButton = %NoteLineTypeSelector
@onready var sharps_toggle: CheckButton = %IncludeSharps
@onready var flats_toggle: CheckButton = %IncludeFlats
@onready var note_name_toggle: CheckButton = %ShowNoteName
@onready var game_time_selector: OptionButton = %GameTimeSelector

func _ready() -> void:
	$CenterContainer/Card/VBoxContainer/Title.text = "Game settings (%s)" % \
		["Easy", "Medium", "Advanced"][PianoManager.difficulty]
	note_range_slider.value = PianoManager.note_range
	range_value_label.text = str(PianoManager.note_range)
	note_lines_selector.select(note_lines_selector.get_item_index(PianoManager.note_lines))
	sharps_toggle.button_pressed = PianoManager.include_sharps
	flats_toggle.button_pressed = PianoManager.include_flats
	note_name_toggle.button_pressed = PianoManager.show_note_name
	# the item ids are the minutes; fall back to 3 minutes for unknown values
	var time_index = game_time_selector.get_item_index(PianoManager.game_minutes)
	game_time_selector.select(time_index if time_index >= 0 else game_time_selector.get_item_index(3))

func _on_note_range_value_changed(value: float) -> void:
	range_value_label.text = str(int(value))

func _on_back_pressed() -> void:
	PianoManager.to_difficulty_menu()

func _on_start_pressed() -> void:
	PianoManager.note_range = int(note_range_slider.value)
	PianoManager.note_lines = note_lines_selector.get_selected_id() as PianoManager.NoteLines
	PianoManager.include_sharps = sharps_toggle.button_pressed
	PianoManager.include_flats = flats_toggle.button_pressed
	PianoManager.show_note_name = note_name_toggle.button_pressed
	PianoManager.game_minutes = game_time_selector.get_selected_id()
	PianoManager.save_settings()
	PianoManager.launch_game()
