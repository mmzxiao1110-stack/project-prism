shader_type canvas_item;
// Frosted glass behind the board: a light blur of whatever is drawn behind it
// (the sky) with a faint white tint, and the panel itself is partly see-through.
// Samples the screen at full resolution only (no mipmaps), because the
// Compatibility renderer doesn't build screen mipmaps on every GPU.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float spread = 3.0;           // screen pixels between blur samples
uniform float whiten = 0.12;          // how much white frost to add
uniform float opacity = 0.05;         // 1 = only the blurred view, lower = more see-through

void fragment() {
	vec3 sum = vec3(0.0);
	float n = 0.0;
	for (int x = -3; x <= 3; x++) {
		for (int y = -3; y <= 3; y++) {
			vec2 off = vec2(float(x), float(y)) * spread * SCREEN_PIXEL_SIZE;
			sum += texture(screen_tex, clamp(SCREEN_UV + off, vec2(0.0), vec2(1.0))).rgb;
			n += 1.0;
		}
	}
	vec3 blurred = sum / n;
	COLOR = vec4(mix(blurred, vec3(1.0), whiten), opacity);
}
