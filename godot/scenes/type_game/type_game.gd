extends Control

@onready var note_scene = preload("res://scenes/type_game/note/note.tscn")
@onready var violin_note_spawn = %ViolinNoteSpawn
@onready var bass_note_spawn = %BassNoteSpawn
@onready var violin_line: Control = %ViolinLine
@onready var bass_line: Control = %BassLine
@onready var note_name_label: Label = %NoteName
@onready var hud: Control = $Hud
@onready var timer_label: Label = %TimerLabel
@onready var score_label: Label = %ScoreLabel
@onready var score_panel: Control = %ScorePanel
@onready var score_caption: Label = %Caption
@onready var timer_panel: Control = %TimerPanel
@onready var end_buttons: Control = %EndButtons
@onready var in_game_back_button: Button = %InGameBackButton
@onready var highscore_panel: Control = %HighscorePanel
@onready var highscore_list: VBoxContainer = %HighscoreList
@onready var staff: Control = $VBoxContainer

const LOWEST_VIOLIN_NOTE = 57
const LOWEST_BASS_NOTE = 36;
const HIGHLIGHT_COLOR = Color(0.357, 0.753, 0.871)
# share of notes that are sharps/flats when at least one of them is enabled
const ACCIDENTAL_CHANCE = 1.0 / 3.0

# horizontal distance between the notes of one set
const NOTE_SPACING = 120
# notes of one set on the same staff are at most an octave (7 staff positions) apart
const MAX_STAFF_DISTANCE = 7

# keys of the previous set, avoided in the next one so the same key isn't asked twice in a row
var last_set_notes = []

# notes of the current set that still have to be played
var spawned_notes = []
# how many notes the current set started with
var set_size = 1
# true while the last note of a set is vanishing; key presses are ignored meanwhile
var is_vanishing = false

# --- timer & score ---
# full points when a note is hit within this time (per note of the set), then fewer and fewer ...
const FULL_POINTS_SECONDS = 0.5
# ... down to MIN_POINTS from this time on
const MIN_POINTS_SECONDS = 4.0
const MAX_POINTS = 100
const MIN_POINTS = 5

# when the current set appeared (its points depend on how fast it is completed)
var note_shown_at_msec = 0
# the game counts down from PianoManager.game_minutes
var game_started_at_msec = 0
var game_duration_msec = 0
var is_game_over = false
# "+points" popups that haven't merged into the score yet
var popups_in_flight = 0
# score including every merged "+points" popup; shown_score counts up towards it
var score = 0
var shown_score = 0.0
var score_count_tween: Tween
var score_shake_tween: Tween
var score_panel_rest_position = Vector2.ZERO
# the final score grows by using bigger fonts (scaling the panel would make the text blurry)
var score_zoom = 1.0
var score_zoom_center = Vector2.ZERO
var score_base_sizes = {}

func _ready() -> void:
	PianoManager.note_pressed.connect(_note_pressed)
	game_duration_msec = PianoManager.game_minutes * 60 * 1000
	game_started_at_msec = Time.get_ticks_msec()
	timer_label.text = _format_countdown(game_duration_msec)
	note_name_label.visible = PianoManager.show_note_name
	_spawn_note_set()

# how many notes are shown at once for the chosen difficulty
func _notes_per_set() -> int:
	match PianoManager.difficulty:
		PianoManager.Difficulty.MEDIUM:
			return 2
		PianoManager.Difficulty.ADVANCED:
			return randi_range(2, 3)
		_:
			return 1

func _random_staff_is_bass() -> bool:
	match PianoManager.note_lines:
		PianoManager.NoteLines.VIOLIN_ONLY:
			return false
		PianoManager.NoteLines.BASS_ONLY:
			return true
		_:
			return randi_range(0, 1) == 0

# shows a new set of notes side by side; they can be played in any order (or together)
func _spawn_note_set() -> void:
	for n in spawned_notes:
		n.queue_free()
	spawned_notes.clear()

	var chosen = []
	for i in _notes_per_set():
		var is_bass = _random_staff_is_bass()
		var generated = generate_note(is_bass, chosen)
		# that staff has no room left (e.g. a small note range): try the other one if it is enabled
		if generated.is_empty() and PianoManager.note_lines == PianoManager.NoteLines.VIOLIN_AND_BASS:
			is_bass = !is_bass
			generated = generate_note(is_bass, chosen)
		if generated.is_empty():
			break
		chosen.push_back(generated)

	set_size = chosen.size()
	var names = []
	for i in chosen.size():
		var generated: Dictionary = chosen[i]
		var new_note = note_scene.instantiate()
		new_note.init(generated.note, generated.is_bass, generated.accidental)
		var x = size.x / 2 + (i - (chosen.size() - 1) / 2.0) * NOTE_SPACING
		if generated.is_bass:
			new_note.move(x, bass_note_spawn.position.y)
			bass_line.add_child(new_note)
		else:
			new_note.move(x, violin_note_spawn.position.y)
			violin_line.add_child(new_note)
		spawned_notes.push_back(new_note)
		names.push_back(get_note_name(generated.note, generated.accidental))

	last_set_notes = chosen.map(func(c): return c.note)
	note_name_label.text = "   ".join(names)
	note_shown_at_msec = Time.get_ticks_msec()

func _note_pressed(note: int) -> void:
	if is_vanishing or is_game_over:
		return
	var index = spawned_notes.find_custom(func(n): return n.noteType == note)
	if index == -1:
		return
	var played_note = spawned_notes[index]
	spawned_notes.remove_at(index)
	if not spawned_notes.is_empty():
		played_note.vanish()
		return

	# last note of the set: every note of it scores, depending on how fast the whole set was played
	is_vanishing = true
	var seconds = (Time.get_ticks_msec() - note_shown_at_msec) / 1000.0
	_show_score_popup(set_size * points_for_time(seconds, set_size))
	await played_note.vanish()
	is_vanishing = false
	if not is_game_over:
		_spawn_note_set()

func _process(_delta: float) -> void:
	if is_game_over:
		return
	var remaining = max(0, game_duration_msec - (Time.get_ticks_msec() - game_started_at_msec))
	timer_label.text = _format_countdown(remaining)
	if remaining == 0:
		_end_game()

# m:ss, rounded up so it reads 3:00 at the start and 0:00 only when the time is up
func _format_countdown(msec: int) -> String:
	var seconds = int(ceil(msec / 1000.0))
	return "%d:%02d" % [seconds / 60, seconds % 60]

# time is up: hide the notes, move the score to the middle and show back/restart buttons and the best scores
func _end_game() -> void:
	is_game_over = true
	timer_label.text = _format_countdown(0)

	# let points that are still flying land first
	while popups_in_flight > 0:
		await get_tree().process_frame
	if score_shake_tween and score_shake_tween.is_running():
		score_shake_tween.kill()
		score_panel.position = score_panel_rest_position
	score_panel.scale = Vector2.ONE
	score_label.modulate = Color.WHITE

	# save the score and fill the list of best scores for these settings
	var place = PianoManager.add_highscore(score)
	_fill_highscore_list(PianoManager.get_highscores(), place)
	var final_caption = "NEW HIGHSCORE!" if place == 0 else "FINAL SCORE"

	# score, buttons and best scores are stacked and centred on the screen together
	var final_scale = 1.6
	score_base_sizes = {
		"caption": score_caption.get_theme_font_size("font_size"),
		"value": score_label.get_theme_font_size("font_size"),
		"width": score_panel.custom_minimum_size.x,
	}
	var start_center = score_panel.position + score_panel.size / 2
	# measure the panel at its final size, then go back to the start
	score_zoom = final_scale
	_apply_score_zoom()
	var score_height = score_panel.size.y
	score_zoom = 1.0
	score_zoom_center = start_center
	_apply_score_zoom()
	var buttons_gap = 28
	var highscores_gap = 16
	end_buttons.size = end_buttons.get_combined_minimum_size()
	highscore_panel.size = highscore_panel.get_combined_minimum_size()
	var total_height = score_height + buttons_gap + end_buttons.size.y + highscores_gap + highscore_panel.size.y
	var score_center = Vector2(hud.size.x / 2, (hud.size.y - total_height) / 2 + score_height / 2)

	var tween = create_tween()
	tween.set_parallel(true)
	in_game_back_button.disabled = true
	for faded in [staff, note_name_label, timer_panel, in_game_back_button]:
		tween.tween_property(faded, "modulate:a", 0.0, 0.4)
	tween.tween_method(func(center: Vector2):
		score_zoom_center = center
		_apply_score_zoom(), start_center, score_center, 0.6) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(func(zoom: float):
		score_zoom = zoom
		_apply_score_zoom(), 1.0, final_scale, 0.6) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.set_parallel(false)
	tween.tween_callback(func():
		staff.hide()
		note_name_label.hide()
		timer_panel.hide()
		in_game_back_button.hide()
		score_caption.text = final_caption
		_apply_score_zoom()
		if place == 0:
			_play_fireworks())

	# back and restart buttons fade in below the score
	var button_top = score_center.y + score_height / 2 + buttons_gap
	end_buttons.position = Vector2(score_center.x - end_buttons.size.x / 2, button_top + 16)
	end_buttons.modulate.a = 0.0
	end_buttons.show()
	tween.tween_property(end_buttons, "modulate:a", 1.0, 0.3)
	tween.parallel().tween_property(end_buttons, "position:y", button_top, 0.3) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	# best scores below the buttons
	var highscores_top = button_top + end_buttons.size.y + highscores_gap
	highscore_panel.position = Vector2(score_center.x - highscore_panel.size.x / 2, highscores_top + 16)
	highscore_panel.modulate.a = 0.0
	highscore_panel.show()
	tween.parallel().tween_property(highscore_panel, "modulate:a", 1.0, 0.3)
	tween.parallel().tween_property(highscore_panel, "position:y", highscores_top, 0.3) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

# celebrates a new highscore until the screen is left or the game restarted (both replace this scene);
# drawn behind the HUD so the score and buttons stay readable
func _play_fireworks() -> void:
	var fireworks = Fireworks.new()
	add_child(fireworks)
	move_child(fireworks, hud.get_index())
	fireworks.play(hud.size)

# sizes the score panel by score_zoom (with real font sizes, so the text stays sharp) around score_zoom_center
func _apply_score_zoom() -> void:
	score_caption.add_theme_font_size_override("font_size", roundi(score_base_sizes.caption * score_zoom))
	score_label.add_theme_font_size_override("font_size", roundi(score_base_sizes.value * score_zoom))
	score_panel.custom_minimum_size.x = score_base_sizes.width * score_zoom
	score_panel.size = score_panel.get_combined_minimum_size()
	score_panel.position = score_zoom_center - score_panel.size / 2

# one row per best score: place, points and date; the score of this game is highlighted
func _fill_highscore_list(entries: Array, new_place: int) -> void:
	for child in highscore_list.get_children():
		child.queue_free()
	if entries.is_empty():
		highscore_list.add_child(_highscore_label("No scores yet", HORIZONTAL_ALIGNMENT_CENTER))
		return
	for i in entries.size():
		var row = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var place_label = _highscore_label("%d." % (i + 1), HORIZONTAL_ALIGNMENT_LEFT)
		place_label.custom_minimum_size.x = 28
		var score_text = _highscore_label(str(entries[i].score), HORIZONTAL_ALIGNMENT_LEFT)
		score_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var date_label = _highscore_label(_format_date(entries[i].time), HORIZONTAL_ALIGNMENT_RIGHT)
		for label in [place_label, score_text, date_label]:
			if i == new_place:
				label.add_theme_color_override("font_color", HIGHLIGHT_COLOR)
			row.add_child(label)
		highscore_list.add_child(row)

func _highscore_label(text: String, alignment: HorizontalAlignment) -> Label:
	var label = Label.new()
	label.theme_type_variation = &"MutedLabel"
	label.text = text
	label.horizontal_alignment = alignment
	return label

# dd.mm.yyyy in the phone's time zone
func _format_date(unix_time: int) -> String:
	var local_time = unix_time + Time.get_time_zone_from_system().bias * 60
	var date = Time.get_datetime_dict_from_unix_time(local_time)
	return "%02d.%02d.%d" % [date.day, date.month, date.year]

func _on_back_pressed() -> void:
	PianoManager.to_settings_menu()

func _on_restart_pressed() -> void:
	PianoManager.launch_game()

# points for each note of a set: 100 if the set took at most half a second per note, then linearly
# fewer (in steps of 5) down to 5 points at 4 seconds per note
static func points_for_time(seconds: float, notes_in_set: int = 1) -> int:
	var full_points_seconds = FULL_POINTS_SECONDS * notes_in_set
	var min_points_seconds = MIN_POINTS_SECONDS * notes_in_set
	if seconds <= full_points_seconds:
		return MAX_POINTS
	if seconds >= min_points_seconds:
		return MIN_POINTS
	var t = (seconds - full_points_seconds) / (min_points_seconds - full_points_seconds)
	var points = lerpf(MAX_POINTS, MIN_POINTS, t)
	return int(round(points / 5.0) * 5)

# "+points" pops up below the score, flies up into it and merges
func _show_score_popup(points: int) -> void:
	popups_in_flight += 1
	var popup = Label.new()
	popup.theme_type_variation = &"ScorePopup"
	popup.text = "+%d" % points
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(popup)
	popup.size = popup.get_combined_minimum_size()
	popup.pivot_offset = popup.size / 2

	var panel_rect = Rect2(_score_panel_resting_position(), score_panel.size)
	var x = panel_rect.get_center().x - popup.size.x / 2
	var below_score = Vector2(x, panel_rect.end.y + 4)
	var into_score = Vector2(x, panel_rect.get_center().y - popup.size.y / 2)

	popup.position = below_score + Vector2(0, 12)
	popup.modulate.a = 0.0
	popup.scale = Vector2(0.6, 0.6)

	var tween = popup.create_tween()
	# pop in
	tween.tween_property(popup, "position", below_score, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(popup, "modulate:a", 1.0, 0.12)
	tween.parallel().tween_property(popup, "scale", Vector2(1.15, 1.15), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(popup, "scale", Vector2.ONE, 0.08)
	tween.tween_interval(0.3)
	# fly up into the score
	tween.tween_property(popup, "position", into_score, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(popup, "scale", Vector2(0.5, 0.5), 0.22).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(popup, "modulate:a", 0.0, 0.22).set_ease(Tween.EASE_IN)
	tween.tween_callback(_merge_score.bind(points))
	tween.tween_callback(popup.queue_free)

func _merge_score(points: int) -> void:
	popups_in_flight -= 1
	score += points

	# count the total up to the new score
	if score_count_tween:
		score_count_tween.kill()
	score_count_tween = create_tween()
	score_count_tween.tween_method(_set_shown_score, shown_score, float(score), 0.35).set_ease(Tween.EASE_OUT)

	# a subtle shake + pulse of the score panel
	var rest = _score_panel_resting_position()
	if score_shake_tween:
		score_shake_tween.kill()
	score_panel.position = rest
	score_panel.pivot_offset = score_panel.size / 2
	score_shake_tween = create_tween()
	score_shake_tween.tween_property(score_panel, "scale", Vector2(1.02, 1.02), 0.06)
	for offset in [-2.5, 2.0, -1.0, 0.0]:
		score_shake_tween.tween_property(score_panel, "position", rest + Vector2(offset, 0), 0.035)
	score_shake_tween.parallel().tween_property(score_panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	score_label.modulate = Color(0.357, 0.753, 0.871)
	score_shake_tween.parallel().tween_property(score_label, "modulate", Color.WHITE, 0.3)

func _set_shown_score(value: float) -> void:
	shown_score = value
	score_label.text = str(int(round(value)))

# where the score panel sits when it isn't shaking
func _score_panel_resting_position() -> Vector2:
	if score_shake_tween and score_shake_tween.is_running():
		return score_panel_rest_position
	score_panel_rest_position = score_panel.position
	return score_panel_rest_position

# Picks one more note for the current set on the given staff.
# Returns { note: midi note number, accidental: Note.Accidental, is_bass: bool, position: staff position },
# or {} if no allowed note is left on that staff.
func generate_note(bass_note: bool, chosen: Array = []) -> Dictionary:
	var start = LOWEST_BASS_NOTE if bass_note else LOWEST_VIOLIN_NOTE
	
	# collect every note the current settings allow
	var candidates = []
	for note in range(start, start + PianoManager.note_range + 1):
		if !is_black_note(note):
			candidates.push_back({ "note": note, "accidental": Note.Accidental.NONE })
			continue
		if PianoManager.include_sharps:
			candidates.push_back({ "note": note, "accidental": Note.Accidental.SHARP })
		if PianoManager.include_flats:
			candidates.push_back({ "note": note, "accidental": Note.Accidental.FLAT })
	
	# no key twice in one set, and notes on the same staff at most an octave apart (one hand can reach them)
	for c in candidates:
		c.position = Note.staff_position(c.note, c.accidental)
	candidates = candidates.filter(func(c):
		for other in chosen:
			if c.note == other.note:
				return false
			if other.is_bass == bass_note and abs(c.position - other.position) > MAX_STAFF_DISTANCE:
				return false
		return true)
	if candidates.is_empty():
		return {}

	# avoid asking for keys of the previous set again
	var filtered = candidates.filter(func(c): return not last_set_notes.has(c.note))
	if !filtered.is_empty():
		candidates = filtered

	# roughly every third note is a sharp/flat, no matter if one or both are enabled
	var naturals = candidates.filter(func(c): return c.accidental == Note.Accidental.NONE)
	var accidentals = candidates.filter(func(c): return c.accidental != Note.Accidental.NONE)
	if !naturals.is_empty() && !accidentals.is_empty():
		candidates = accidentals if randf() < ACCIDENTAL_CHANCE else naturals

	var picked: Dictionary = candidates.pick_random()
	picked.is_bass = bass_note
	return picked

func is_black_note(note: int) -> bool:
	var base = note % 12
	return base == 1 || base == 3 || base == 6 || base == 8 || base == 10

func get_note_name(note: int, accidental: Note.Accidental) -> String:
	# black notes are stored as "C#⁴ / Db⁴": pick the spelling that matches the displayed sign
	var names = note_names[note].split(" / ")
	if accidental == Note.Accidental.FLAT && names.size() > 1:
		return names[1]
	return names[0]



# list of all midi notes and their names
const note_names = {
	127:"G⁹",
	126:"F#⁹ / Gb⁹",
	125:"F⁹",
	124:"E⁹",
	123:"D#⁹ / Eb⁹",
	122:"D⁹",
	121:"C#⁹ / Db⁹",
	120:"C⁹",
	119:"B⁸",
	118:"A#⁸ / Bb⁸",
	117:"A⁸",
	116:"G#⁸ / Ab⁸",
	115:"G⁸",
	114:"F#⁸ / Gb⁸",	
	113:"F⁸",
	112:"E⁸",
	111:"D#⁸ / Eb⁸",
	110:"D⁸",	
	109:"C#⁸ / Db⁸",
	108:"C⁸",
	107:"B⁷",
	106:"A#⁷ / Bb⁷",
	105:"A⁷",
	104:"G#⁷ / Ab⁷",
	103:"G⁷",
	102:"F#⁷ / Gb⁷",
	101:"F⁷",
	100:"E⁷",
	99:"D#⁷ / Eb⁷",
	98:"D⁷",
	97:"C#⁷ / Db⁷",
	96:"C⁷",
	95:"B⁶",
	94:"A#⁶ / Bb⁶",
	93:"A⁶",
	92:"G#⁶ / Ab⁶",
	91:"G⁶",
	90:"F#⁶ / Gb⁶",
	89:"F⁶",
	88:"E⁶",
	87:"D#⁶ / Eb⁶",
	86:"D⁶",
	85:"C#⁶ / Db⁶",
	84:"C⁶",
	83:"B⁵",
	82:"A#⁵ / Bb⁵",
	81:"A⁵",
	80:"G#⁵ / Ab⁵",
	79:"G⁵",
	78:"F#⁵ / Gb⁵",
	77:"F⁵",
	76:"E⁵",
	75:"D#⁵ / Eb⁵",
	74:"D⁵",
	73:"C#⁵ / Db⁵",
	72:"C⁵",
	71:"B⁴",
	70:"A#⁴ / Bb⁴",
	69:"A⁴",
	68:"G#⁴ / Ab⁴",
	67:"G⁴",
	66:"F#⁴ / Gb⁴",
	65:"F⁴",
	64:"E⁴",
	63:"D#⁴ / Eb⁴",
	62:"D⁴",
	61:"C#⁴ / Db⁴",
	60:"C⁴ (middle C)",
	59:"B³",
	58:"A#³ / Bb³",
	57:"A³",
	56:"G#³ / Ab³",
	55:"G³",
	54:"F#³ / Gb³",
	53:"F³",
	52:"E³",
	51:"D#³ / Eb³",
	50:"D³",
	49:"C#³ / Db³",
	48:"C³",
	47:"B²",
	46:"A#² / Bb²",
	45:"A²",
	44:"G#² / Ab²",
	43:"G²",
	42:"F#² / Gb²",
	41:"F²",
	40:"E²",
	39:"D#² / Eb²",
	38:"D²",
	37:"C#² / Db²",
	36:"C²",
	35:"B¹",
	34:"A#¹ / Bb¹",
	33:"A¹",
	32:"G#¹ / Ab¹",
	31:"G¹",
	30:"F#¹ / Gb¹",
	29:"F¹",
	28:"E¹",
	27:"D#¹ / Eb¹",
	26:"D¹",
	25:"C#¹ / Db¹",
	24:"C¹",
	23:"B0",
	22:"A#0 / Bb0",
	21:"A0",
	20:"G#",
	19:"G",
	18:"F#",
	17:"F",
	16:"E",
	15:"D#",
	14:"D",
	13:"C#",
	12:"C0",
	11:"B",
	10:"A#",
	9:"A",
	8:"G#",
	7:"G",
	6:"F#",
	5:"F",
	4:"E",
	3:"D#",
	2:"D",
	1:"C#",
	0:"C-¹"
}
