shader_type canvas_item;
// The level previews' corners: whatever is drawn behind (the sky and the
// neighbouring levels) blurs more and more towards each of the 4 corners.
// Full-resolution samples only (no screen mipmaps in the Compatibility renderer).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float reach = 36.0;    // blur radius in screen pixels, right in a corner
uniform float start = 0.12;    // where the gradient begins (0 = the middle cross, 1 = a corner)
uniform float strength = 1.0;  // 0..1, for fading it in and out

void fragment() {
	vec2 d = abs(SCREEN_UV - 0.5) * 2.0;   // 0 in the middle, 1 at the edges
	// strongest in the corners, nothing along the middle of each side
	float m = smoothstep(start, 0.85, d.x * d.y) * strength;
	if (m < 0.01) {
		discard;
	}
	// a spiral of samples (golden angle) over a disc of radius m * reach
	vec3 sum = vec3(0.0);
	float n = 0.0;
	float r = m * reach;
	for (int i = 0; i < 40; i++) {
		float fi = float(i) + 0.5;
		float a = fi * 2.39996;
		vec2 off = vec2(cos(a), sin(a)) * sqrt(fi / 40.0) * r * SCREEN_PIXEL_SIZE;
		sum += texture(screen_tex, clamp(SCREEN_UV + off, vec2(0.0), vec2(1.0))).rgb;
		n += 1.0;
	}
	COLOR = vec4(sum / n, smoothstep(0.0, 0.35, m));
}
