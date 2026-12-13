shader_type canvas_item;
// The level previews' edges: whatever is drawn behind (the sky and the
// neighbouring levels) blurs more and more towards the edges of the screen
// (so the corners most).
// Full-resolution samples only (no screen mipmaps in the Compatibility renderer).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float reach = 36.0;    // blur radius in screen pixels, right in a corner
uniform float band = 0.34;     // how far in from each edge it fades out, in screen heights
uniform float strength = 1.0;  // 0..1, for fading it in and out
uniform vec4 keep = vec4(0.0); // a rect (x0, y0, x1, y1 in screen UV) left sharp: the stats
uniform vec4 tint = vec4(0.0); // the level's status colour (rgb) and how much it shows (a)
uniform float glow_band = 0.36; // how far in the mist reaches, in screen heights


void fragment() {
	// distance to the nearest edge, in screen heights (the same band on every side)
	vec2 px = min(SCREEN_UV, 1.0 - SCREEN_UV) / SCREEN_PIXEL_SIZE;
	float e = min(px.x, px.y) * SCREEN_PIXEL_SIZE.y;
	float m = (1.0 - smoothstep(0.0, band, e)) * strength;
	// fade the blur out over a few pixels into the kept rect
	if (keep.z > keep.x) {
		vec2 out_k = max(keep.xy - SCREEN_UV, SCREEN_UV - keep.zw) / SCREEN_PIXEL_SIZE;
		m *= smoothstep(0.0, 24.0, max(out_k.x, out_k.y));
	}
	// The status glow: a soft mist of the level's colour, rising from the edges.
	float ga = 0.0;
	if (tint.a > 0.001) {
		float g = 1.0 - smoothstep(0.0, glow_band, e);
		ga = tint.a * g * g * strength;
	}
	if (m < 0.01 && ga < 0.01) {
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
	COLOR = vec4(mix(sum / n, tint.rgb, ga / max(m, ga)), max(m, ga));
}
