extends Node

var save_file_path = 'user:://save-game-0.0.0.save'

var connector_plugin_name = "PianoConnectorPlugin"
var connector_plugin

const BLUETOOTH_SCAN_STARTED = "started"
const BLUETOOTH_SCAN_LOCATION_DISABLED = "locationDisabled"
const BLUETOOTH_SCAN_BLUETOOTH_DISABLED = "bluetoothDisabled"
const BLUETOOTH_SCAN_NEW_DEVICES = "newDevices"
const BLUETOOTH_SCAN_STOPPED = "stopped"
const BLUETOOTH_SCAN_DEVICE_CONNECTED = "deviceConnected"
const BLUETOOTH_SCAN_DEVICE_DISCONNECTED = "deviceDisconnected"

const DEVICE_LIST_SEPARATOR = "<,>"

const MAIN_MENU_SCENE = "res://scenes/main_menu/main_menu.tscn"
const SETUP_MENU_SCENE = "res://scenes/piano_setup/setup_menu.tscn"
const DIFFICULTY_MENU_SCENE = "res://scenes/type_game/difficulty_menu/difficulty_menu.tscn"
const SETTINGS_MENU_SCENE = "res://scenes/type_game/settings_menu/settings_menu.tscn"
const GAME_SCENE = "res://scenes/type_game/type_game.tscn"

signal confirm_location_access()
signal confirm_bluetooth_access()
signal scan_started()
signal scan_stopped()
signal new_device_found()
signal device_connected()
signal device_disconnected()
signal note_pressed(note: int)

var is_loaded = false
var is_device_connected = false

# shown on top of every scene when the piano connection is lost
const CONFIRM_DIALOG_SCENE = preload("res://scenes/confirm_dialog.tscn")
var _disconnect_dialog: ConfirmDialog

# --- Game settings (edited in the settings menu before a game starts) ---
enum NoteLines {
	VIOLIN_AND_BASS,
	VIOLIN_ONLY,
	BASS_ONLY,
}

# how many notes are shown (and have to be played) at once
enum Difficulty {
	EASY,     # one note
	MEDIUM,   # two notes
	ADVANCED, # two or three notes
}

const SETTINGS_FILE_PATH = "user://settings.cfg"
const SETTINGS_SECTION = "game"

var include_sharps: bool = false
var include_flats: bool = false
var show_note_name: bool = true
var game_minutes: int = 3
var note_range: int = 24
var note_lines: NoteLines = NoteLines.VIOLIN_AND_BASS
var difficulty: Difficulty = Difficulty.EASY

func _ready() -> void:
	if Engine.has_singleton(connector_plugin_name):
		connector_plugin = Engine.get_singleton(connector_plugin_name)
		connector_plugin.bluetoothHandler.connect(_handle_bluetooth_event)
		connector_plugin.noteEventHandler.connect(_handle_note_event)
		is_loaded = true
	else:
		is_loaded = false
		printerr("Couldn't find plugin " + connector_plugin_name)

	load_settings()
	_create_disconnect_dialog()


func _load_save():
	var save_file = FileAccess.open(save_file_path, FileAccess.READ)
	# TODO add save file logic


func load_settings() -> void:
	var config = ConfigFile.new()
	if config.load(SETTINGS_FILE_PATH) != OK:
		return

	include_sharps = config.get_value(SETTINGS_SECTION, "include_sharps", include_sharps)
	include_flats = config.get_value(SETTINGS_SECTION, "include_flats", include_flats)
	show_note_name = config.get_value(SETTINGS_SECTION, "show_note_name", show_note_name)
	game_minutes = config.get_value(SETTINGS_SECTION, "game_minutes", game_minutes)
	note_range = config.get_value(SETTINGS_SECTION, "note_range", note_range)
	note_lines = config.get_value(SETTINGS_SECTION, "note_lines", note_lines)
	difficulty = config.get_value(SETTINGS_SECTION, "difficulty", difficulty)


func save_settings() -> void:
	var config = ConfigFile.new()
	config.set_value(SETTINGS_SECTION, "include_sharps", include_sharps)
	config.set_value(SETTINGS_SECTION, "include_flats", include_flats)
	config.set_value(SETTINGS_SECTION, "show_note_name", show_note_name)
	config.set_value(SETTINGS_SECTION, "game_minutes", game_minutes)
	config.set_value(SETTINGS_SECTION, "note_range", note_range)
	config.set_value(SETTINGS_SECTION, "note_lines", note_lines)
	config.set_value(SETTINGS_SECTION, "difficulty", difficulty)
	config.save(SETTINGS_FILE_PATH)

# --- Highscores (stored only on this device, one list per combination of game settings) ---
const HIGHSCORES_FILE_PATH = "user://highscores.cfg"
const HIGHSCORES_SECTION = "highscores"
const HIGHSCORES_PER_SETTINGS = 4

# every setting that changes how hard a game is, so scores are only compared with games played the same way
func _settings_key() -> String:
	var key = "lines%d_range%d_sharps%d_flats%d_names%d_min%d" % [
		note_lines, note_range, int(include_sharps), int(include_flats), int(show_note_name), game_minutes]
	# easy keeps the key from before difficulties existed, so its saved scores stay
	if difficulty != Difficulty.EASY:
		key += "_diff%d" % difficulty
	return key

# best scores for the current settings: [{ "score": int, "time": unix seconds }], best first
func get_highscores() -> Array:
	var config = ConfigFile.new()
	config.load(HIGHSCORES_FILE_PATH)
	var entries: Array = config.get_value(HIGHSCORES_SECTION, _settings_key(), [])
	return entries.slice(0, HIGHSCORES_PER_SETTINGS) # lists saved while 5 were kept

# adds a finished game; returns its place in get_highscores() (0 = new best) or -1 if it didn't make the list
func add_highscore(score: int) -> int:
	if score <= 0:
		return -1
	var config = ConfigFile.new()
	config.load(HIGHSCORES_FILE_PATH)
	var key = _settings_key()
	var entries: Array = config.get_value(HIGHSCORES_SECTION, key, [])
	var entry = { "score": score, "time": int(Time.get_unix_time_from_system()) }

	# a new score goes after older ones with the same points, so only beating the best counts as a new highscore
	var place = entries.size()
	for i in entries.size():
		if score > entries[i].score:
			place = i
			break
	if place >= HIGHSCORES_PER_SETTINGS:
		return -1
	entries.insert(place, entry)
	entries.resize(min(entries.size(), HIGHSCORES_PER_SETTINGS))

	config.set_value(HIGHSCORES_SECTION, key, entries)
	config.save(HIGHSCORES_FILE_PATH)
	return place


func switch_scene(path: String) -> void:
	get_tree().call_deferred("change_scene_to_file", path)

func _handle_note_event(event: String) -> void:
	print("Event: " + event);
	
	var dataParts = event.split(",")
	var eventType = dataParts.get(0)
	
	if eventType == "NoteOn":
		note_pressed.emit(int(dataParts.get(1)))
	

func _handle_bluetooth_event(event: String) -> void:
	print("Event: " + event);
		
	if(event == BLUETOOTH_SCAN_LOCATION_DISABLED):
		confirm_location_access.emit()
		return
	
	if(event == BLUETOOTH_SCAN_BLUETOOTH_DISABLED):
		confirm_bluetooth_access.emit()
		return
		
	if(event == BLUETOOTH_SCAN_STARTED):
		scan_started.emit()
		return
		
	if(event == BLUETOOTH_SCAN_NEW_DEVICES):
		new_device_found.emit()
		return
		
	if(event == BLUETOOTH_SCAN_STOPPED):
		scan_stopped.emit();
		return
		
	if(event == BLUETOOTH_SCAN_DEVICE_CONNECTED):
		is_device_connected = true
		device_connected.emit()
		return

	if(event == BLUETOOTH_SCAN_DEVICE_DISCONNECTED):
		is_device_connected = false
		device_disconnected.emit()
		_show_disconnect_dialog()
		return

	print("devices: " + connector_plugin.getScanResults())
	
func get_devices() -> PackedStringArray:
	var results: String = connector_plugin.getScanResults()
	return results.split(DEVICE_LIST_SEPARATOR)

func scan_for_devices() -> void:
	connector_plugin.scanBLEDevices()
	
func stop_scan() -> void:
	connector_plugin.stopScan()
	
func enable_location() -> void:
	connector_plugin.enableLocation()
	
func enable_bluetooth() -> void:
	connector_plugin.enableBluetooth()
	
func connect_to_device(device_name: String) -> void:
	connector_plugin.connectToScanResult(device_name)

func start_game() -> void:
	if !is_device_connected:
		switch_scene(SETUP_MENU_SCENE)
		return
	
	to_difficulty_menu()

# the phone's back button / back gesture (quit_on_go_back is off in the project settings)
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()

func go_back() -> void:
	if _disconnect_dialog.visible:
		_disconnect_dialog.confirm()
		return

	var current_scene = get_tree().current_scene
	var current = current_scene.scene_file_path if current_scene else ""
	match current:
		GAME_SCENE:
			to_settings_menu()
		SETTINGS_MENU_SCENE:
			to_difficulty_menu()
		DIFFICULTY_MENU_SCENE, SETUP_MENU_SCENE:
			to_main_menu()
		_:
			get_tree().quit()

func launch_game() -> void:
	switch_scene(GAME_SCENE)

func to_difficulty_menu() -> void:
	switch_scene(DIFFICULTY_MENU_SCENE)

func to_settings_menu() -> void:
	switch_scene(SETTINGS_MENU_SCENE)

func to_main_menu() -> void:
	switch_scene(MAIN_MENU_SCENE)

func _create_disconnect_dialog() -> void:
	var layer = CanvasLayer.new()
	layer.layer = 100 # above every scene
	add_child(layer)

	_disconnect_dialog = CONFIRM_DIALOG_SCENE.instantiate()
	layer.add_child(_disconnect_dialog)
	_disconnect_dialog.customize("Connection lost",
		"The connection to the piano was lost. Please connect it again.", "OK", "")
	_disconnect_dialog.cancel_button.hide()
	_disconnect_dialog.confirmed.connect(_on_disconnect_dialog_closed)

func _show_disconnect_dialog() -> void:
	_disconnect_dialog.show()

func _on_disconnect_dialog_closed(_is_confirmed: bool) -> void:
	to_main_menu()
