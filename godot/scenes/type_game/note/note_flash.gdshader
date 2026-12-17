shader_type canvas_item;

// Blends the (black) note art towards flash_color.
// Tinting with modulate can't do this, because black * any color stays black.
uniform vec4 flash_color : source_color = vec4(0.357, 0.753, 0.871, 1.0);
uniform float flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 color = COLOR; // texture * modulate, so fading via modulate.a still works
	color.rgb = mix(color.rgb, flash_color.rgb, flash);
	COLOR = color;
}
