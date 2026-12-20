class_name Fireworks
extends Node2D

# A fireworks show: rockets rise with a glowing trail and burst into sparks.
# It keeps going until the node is removed (e.g. when the scene changes).
# Everything is built in code with CPUParticles2D, so it works with every renderer.

# colourful enough to stand out on the light background without being harsh
const COLORS = [
	Color(1.0, 0.55, 0.08),  # orange
	Color(0.25, 0.62, 0.92), # blue
	Color(0.97, 0.3, 0.5),   # pink
	Color(1.0, 0.78, 0.2),   # gold
	Color(0.3, 0.75, 0.45),  # green
]
# average time between two rockets (varies by +-30%)
const ROCKET_INTERVAL = 0.45
const TRAIL_GRAVITY = Vector2(0, 40)
const SPARK_GRAVITY = Vector2(0, 150)

var _spark_texture: Texture2D
var _area: Vector2
var _color_index = 0
# a child timer, so launching stops by itself as soon as the fireworks are freed
var _rocket_timer: Timer

func _init() -> void:
	_spark_texture = _make_spark_texture()

# starts launching rockets until this node is freed; bursts land inside `area` (local coordinates, top left at 0,0)
func play(area: Vector2) -> void:
	_area = area
	_rocket_timer = Timer.new()
	_rocket_timer.one_shot = true
	_rocket_timer.timeout.connect(_on_rocket_timer)
	add_child(_rocket_timer)
	_on_rocket_timer()

func _on_rocket_timer() -> void:
	_launch_rocket(_area, COLORS[_color_index % COLORS.size()])
	_color_index += 1
	_rocket_timer.start(ROCKET_INTERVAL * randf_range(0.7, 1.3))

func _launch_rocket(area: Vector2, color: Color) -> void:
	var target = Vector2(randf_range(0.12, 0.88) * area.x, randf_range(0.12, 0.45) * area.y)
	var start = Vector2(target.x + randf_range(-40, 40), area.y + 10)

	var trail = _make_trail(color)
	trail.position = start
	add_child(trail)
	trail.emitting = true

	var flight_time = randf_range(0.7, 1.0)
	var tween = create_tween()
	tween.tween_property(trail, "position", target, flight_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func():
		trail.emitting = false
		_burst(target, color)
		# let the last trail sparks fade before removing it
		create_tween().tween_callback(trail.queue_free).set_delay(trail.lifetime))

func _burst(at: Vector2, color: Color) -> void:
	# coloured sparks flying outwards
	var sparks = _make_burst(color, 90, 1.45, 105, 210, 0.55, 1.0)
	sparks.position = at
	add_child(sparks)
	sparks.emitting = true
	# a few fast white glitter sparks on top
	var glitter = _make_burst(color.lerp(Color.WHITE, 0.7), 26, 0.75, 140, 250, 0.4, 0.65)
	glitter.position = at
	add_child(glitter)
	glitter.emitting = true

func _make_burst(color: Color, amount: int, lifetime: float, speed_min: float, speed_max: float,
		scale_min: float, scale_max: float) -> CPUParticles2D:
	var p = CPUParticles2D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = lifetime
	p.explosiveness = 1.0
	p.texture = _spark_texture
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = speed_min
	p.initial_velocity_max = speed_max
	p.damping_min = 50.0
	p.damping_max = 80.0
	p.gravity = SPARK_GRAVITY
	p.scale_amount_min = scale_min
	p.scale_amount_max = scale_max
	p.scale_amount_curve = _fade_out_curve()
	p.color_ramp = _fade_out_gradient(color)
	p.finished.connect(p.queue_free)
	return p

func _make_trail(color: Color) -> CPUParticles2D:
	var p = CPUParticles2D.new()
	p.emitting = false
	p.local_coords = false # sparks stay behind while the rocket moves on
	p.amount = 40
	p.lifetime = 0.45
	p.texture = _spark_texture
	p.direction = Vector2.DOWN
	p.spread = 15.0
	p.initial_velocity_min = 10.0
	p.initial_velocity_max = 30.0
	p.gravity = TRAIL_GRAVITY
	p.scale_amount_min = 0.45
	p.scale_amount_max = 0.75
	p.scale_amount_curve = _fade_out_curve()
	p.color_ramp = _fade_out_gradient(color.lerp(Color(1, 0.85, 0.4), 0.4))
	return p

# bright at the start, then fading to transparent
func _fade_out_gradient(color: Color) -> Gradient:
	var g = Gradient.new()
	g.set_color(0, color.lerp(Color.WHITE, 0.35))
	g.set_color(1, Color(color, 0.0))
	g.add_point(0.12, color)
	g.add_point(0.7, Color(color, 0.8))
	return g

func _fade_out_curve() -> Curve:
	var c = Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0.3))
	return c

# soft round dot (white, so the particle colours tint it)
func _make_spark_texture() -> Texture2D:
	var g = Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.9))
	var t = GradientTexture2D.new()
	t.gradient = g
	t.width = 16
	t.height = 16
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t
