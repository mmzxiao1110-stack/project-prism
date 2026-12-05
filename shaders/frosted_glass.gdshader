shader_type canvas_item;
// Frosted glass behind the board: blurs whatever is drawn behind it (the sky)
// and lays a soft white tint over it.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float spread = 5.0;           // screen pixels between blur samples
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 0.18);

void fragment() {
	vec3 sum = vec3(0.0);
	float n = 0.0;
	for (int x = -3; x <= 3; x++) {
		for (int y = -3; y <= 3; y++) {
			vec2 off = vec2(float(x), float(y)) * spread * SCREEN_PIXEL_SIZE;
			sum += textureLod(screen_tex, SCREEN_UV + off, 2.0).rgb;
			n += 1.0;
		}
	}
	vec3 blurred = sum / n;
	COLOR = vec4(mix(blurred, tint.rgb, tint.a), 1.0);
}
