shader_type canvas_item;

// Scrolls the tiled background (velocity sets the direction),
// with a gentle wave and a soft diagonal light sweep on top.
// The node using it needs texture_repeat enabled.
// The values actually used are set on theme/moving_background.tres (Inspector):
// change them there, the defaults below only apply to new materials.

// direction the pattern travels in, in pixels per second (+y is down)
uniform vec2 velocity = vec2(12.0, 12.0);
// rotates the pattern (the movement direction stays on screen as set above)
uniform float rotation_degrees : hint_range(-180.0, 180.0) = -45.0;
// how far (in pixels) the wave bends the pattern
uniform float wave_strength : hint_range(0.0, 12.0) = 3.0;
// how many pixels one wave is long
uniform float wave_length = 160.0;
uniform float wave_speed = 0.6;
// strength of the light band sweeping across the screen
uniform float shimmer_strength : hint_range(0.0, 0.5) = 0.08;
uniform float shimmer_speed = 0.15;
// direction the light band travels in (0 = right, 90 = down, 135 = towards the bottom left)
uniform float shimmer_angle_degrees : hint_range(-180.0, 180.0) = 135.0;
// darkens the corners a little to keep the focus in the middle
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.25;

varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec2 tex_size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 pos = local_pos - velocity * TIME;

	// wave along both axes so the pattern gently "breathes"
	float k = TAU / wave_length;
	pos.x += sin(pos.y * k + TIME * wave_speed) * wave_strength;
	pos.y += cos(pos.x * k * 0.8 + TIME * wave_speed * 0.9) * wave_strength;

	// rotate the pattern around the top left corner
	float angle = radians(rotation_degrees);
	pos = mat2(vec2(cos(angle), -sin(angle)), vec2(sin(angle), cos(angle))) * pos;

	vec4 color = texture(TEXTURE, pos / tex_size);

	// light band sweeping across the screen in the shimmer direction
	vec2 screen_uv = SCREEN_UV;
	vec2 screen_size = 1.0 / SCREEN_PIXEL_SIZE;
	// pixel position relative to the screen center, scaled so the angle stays true on any aspect ratio
	vec2 from_center = (screen_uv * screen_size - screen_size * 0.5) / max(screen_size.x, screen_size.y);
	float shimmer_angle = radians(shimmer_angle_degrees);
	float along = dot(from_center, vec2(cos(shimmer_angle), sin(shimmer_angle)));
	float band = fract(along * 0.7071 + 0.5 - TIME * shimmer_speed);
	float shimmer = smoothstep(0.0, 0.15, band) * (1.0 - smoothstep(0.15, 0.3, band));
	color.rgb += shimmer * shimmer_strength;

	// soft vignette
	vec2 centered = screen_uv - 0.5;
	color.rgb *= 1.0 - dot(centered, centered) * vignette_strength;

	COLOR = color;
}
