class_name Note
extends Sprite2D

enum Accidental {
	NONE,
	SHARP,
	FLAT,
}

@export var noteType: int
@export var isBassNote: bool
@export var accidental: Accidental = Accidental.NONE

@export var helper_line: PackedScene = preload("res://scenes/type_game/note/helper_line.tscn")

const FLASH_SHADER = preload("res://scenes/type_game/note/note_flash.gdshader")
# how far a correctly played note floats up while it fades out
const RISE_DISTANCE = 20.0

const SHARP_TEXTURE = preload("res://assets/originals/hash.png")
const FLAT_TEXTURE = preload("res://assets/originals/b.png")
# size of the sharp/flat sign relative to its texture
const ACCIDENTAL_SCALE = 0.9
# offsets that put the sign left of the note head, centered on its line
const SHARP_OFFSET = Vector2(-39.5, 46)
const FLAT_OFFSET = Vector2(-39.5, 39)

var linePosition = 0
var lineHeight = 10.5 # line height 18 px  + 3 px line it self  => 21px / 2
const zero_position_violin = 384
const zero_position_bass = 258

var helper_lines = []

# position on the staff counted in lines and spaces (7 per octave), so two notes
# are an octave apart when their positions differ by 7; sharps/flats sit on their natural's position
static func staff_position(type: int, note_accidental: Accidental) -> int:
	var natural = type
	if note_accidental == Accidental.SHARP:
		natural = type - 1
	elif note_accidental == Accidental.FLAT:
		natural = type + 1
	const STEPS = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6]
	return (natural / 12) * 7 + STEPS[natural % 12]

func init(type: int, is_bass_note: bool, note_accidental: Accidental = Accidental.NONE) -> void:
	noteType = type
	isBassNote = is_bass_note
	accidental = note_accidental
	
	# a sharp sits on the line of the natural note below it, a flat on the one above it
	var natural = type
	if accidental == Accidental.SHARP:
		natural = type - 1
	elif accidental == Accidental.FLAT:
		natural = type + 1
	
	initNoteFromeType(natural, is_bass_note)
	spawnAccidental()

func move(x: int, y: int) -> void:
	position += Vector2(x, y - linePosition * lineHeight)

func initNoteFromeType(type: int, is_bass: bool) -> void:
	# one octave is an increment of 12 ( 7 white keys and 5 black)
	var violinBase: int = type
	var octave: int = violinBase / 12
	var rest: int = violinBase - octave * 12

	if rest == 0 || rest == 1:
		linePosition = octave * 7
	if rest == 2 || rest == 3:
		linePosition = octave * 7 + 1
	if rest == 4:
		linePosition = octave * 7 + 2
	if rest == 5 || rest == 6:
		linePosition = octave * 7 + 3
	if rest ==  7 || rest == 8:
		linePosition = octave * 7 + 4
	if rest == 9 || rest == 10:
		linePosition = octave * 7 + 5
	if rest > 10:
		linePosition = octave * 7 + 6
	
	position = Vector2(0, zero_position_bass if is_bass else zero_position_violin)
	
	# spawn helper lines if needed
	if is_bass:
		if type >= 64:
			spawnHelperLine(0)
			spawnHelperLine(2)
		elif type >= 62:
			spawnHelperLine(1)
		elif type >= 60:
			spawnHelperLine(0)
		if type <= 34:
			spawnHelperLine(-4)
			spawnHelperLine(-2)
			spawnHelperLine(0)
		elif type <= 35:
			spawnHelperLine(-3)
			spawnHelperLine(-1)
		elif type <= 37:
			spawnHelperLine(-2)
			spawnHelperLine(0)
		elif type <= 39:
			spawnHelperLine(-1)
		elif type <= 40: 
			spawnHelperLine(0)
	else:
		if type >= 84:
			spawnHelperLine(0)
			spawnHelperLine(2)
		elif type >= 83:
			spawnHelperLine(1)
		elif type >= 81:
			spawnHelperLine(0)
		if type <= 54:
			spawnHelperLine(-4)
			spawnHelperLine(-2)
			spawnHelperLine(0)
		elif type <= 56:
			spawnHelperLine(-3)
			spawnHelperLine(-1)
		elif type <= 58:
			spawnHelperLine(-2)
			spawnHelperLine(0)
		elif type <= 59:
			spawnHelperLine(-1)
		elif type <= 61:
			spawnHelperLine(0)
	

func spawnAccidental() -> void:
	if accidental == Accidental.NONE:
		return
	
	var sprite = Sprite2D.new()
	sprite.texture = SHARP_TEXTURE if accidental == Accidental.SHARP else FLAT_TEXTURE
	sprite.position = SHARP_OFFSET if accidental == Accidental.SHARP else FLAT_OFFSET
	sprite.scale = Vector2(ACCIDENTAL_SCALE, ACCIDENTAL_SCALE)
	sprite.use_parent_material = true # flashes together with the note
	add_child(sprite)

func spawnHelperLine(line: int) -> void:
	var sprite: Sprite2D = helper_line.instantiate()
	sprite.use_parent_material = true # flashes together with the note
	sprite.position = Vector2(-12, 46.5 + line * lineHeight)
	helper_lines.push_back(sprite)
	add_child(sprite)
	
func clearHelperLines() -> void:
	for line in helper_lines:
		remove_child(line)
	

# Played correctly: light up, then float upwards while fading out. Frees the note when done.
func vanish() -> void:
	# the ledger lines belong to the staff, so they don't float away with the note
	for line in helper_lines:
		line.hide()

	var flash_material = ShaderMaterial.new()
	flash_material.shader = FLASH_SHADER
	material = flash_material

	var tween = create_tween()
	# (a freshly created material has no "shader_parameter/flash" property yet, so set it via a method)
	tween.tween_method(func(value: float): flash_material.set_shader_parameter("flash", value), 0.0, 1.0, 0.08)
	# fade out right after the flash ...
	tween.tween_property(self, "modulate:a", 0.0, 0.43)
	# ... while drifting up gently; the drift is slower than the fade, so the note
	# is gone before it reaches RISE_DISTANCE and is freed as soon as it has faded
	var rise = create_tween()
	rise.tween_interval(0.08)
	rise.tween_property(self, "position:y", position.y - RISE_DISTANCE, 0.45) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tween.finished
	rise.kill()
	queue_free()
