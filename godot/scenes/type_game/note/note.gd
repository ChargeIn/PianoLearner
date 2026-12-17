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
# where the note head sits relative to the sprite's center: the vanish animation grows around it
const HEAD_OFFSET = Vector2(-14, 46.5)

const SHARP_TEXTURE = preload("res://assets/originals/hash.png")
const FLAT_TEXTURE = preload("res://assets/originals/b.png")
# offsets that put the sign left of the note head, centered on its line
const SHARP_OFFSET = Vector2(-42, 46)
const FLAT_OFFSET = Vector2(-42, 38)

var linePosition = 0
var lineHeight = 10.5 # line height 18 px  + 3 px line it self  => 21px / 2
const zero_position_violin = 384
const zero_position_bass = 258

var helper_lines = []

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
	

# Played correctly: light up, then grow a little and fade out. Frees the note when done.
func vanish() -> void:
	var flash_material = ShaderMaterial.new()
	flash_material.shader = FLASH_SHADER
	material = flash_material

	var start_position = position
	var tween = create_tween()
	# (a freshly created material has no "shader_parameter/flash" property yet, so set it via a method)
	tween.tween_method(func(value: float): flash_material.set_shader_parameter("flash", value), 0.0, 1.0, 0.08)
	tween.tween_interval(0.06)
	# grow and fade at the same time
	tween.tween_method(_grow_around_head.bind(start_position), 1.0, 1.35, 0.26) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(self, "modulate:a", 0.0, 0.26).set_ease(Tween.EASE_IN)
	await tween.finished
	queue_free()

func _grow_around_head(grow: float, start_position: Vector2) -> void:
	scale = Vector2(grow, grow)
	# keep the note head in place while the sprite scales around its own center
	position = start_position - HEAD_OFFSET * (grow - 1.0)
