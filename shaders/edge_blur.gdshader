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
uniform float glow_fall = 0.11; // the status light's falloff from the edges, in screen heights

// Value noise and a few octaves of it: the mist the light drifts through.
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}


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
	// The status light: it shines in from the screen's edges (a rounded
	// frame, so the corners round off), falling off like light does, through
	// a slowly drifting mist, and lights up what's underneath (screen blend).
	float ga = 0.0;
	if (tint.a > 0.001) {
		float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
		vec2 p = (SCREEN_UV - 0.5) * vec2(aspect, 1.0);
		vec2 half_size = vec2(0.5 * aspect, 0.5);
		float rad = 0.22;
		vec2 q = abs(p) - (half_size - rad);
		float inside = -(length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rad);   // distance in from the frame
		float light = max(0.0, exp(-max(inside, 0.0) / glow_fall) - 0.03) / 0.97;   // reaches 0 inside
		vec2 mp = p * 2.6;
		float mist = fbm(mp + vec2(TIME * 0.035, -TIME * 0.02)) * 0.7 + fbm(mp * 1.7 - vec2(TIME * 0.025, TIME * 0.03)) * 0.6;
		ga = tint.a * light * clamp(0.45 + 0.55 * mist, 0.0, 1.0) * strength;   // never above tint.a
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
	vec3 sharp = texture(screen_tex, SCREEN_UV).rgb;
	vec3 base = mix(sharp, sum / n, m);
	vec3 lit = mix(base, tint.rgb, ga);   // the light, at most tint.a opaque
	// drawn over the screen with an opacity that goes to 0 where the effect
	// ends, so there's no seam
	float A = clamp(max(m, ga), 0.001, 1.0);
	COLOR = vec4(clamp((lit - sharp * (1.0 - A)) / A, 0.0, 1.0), A);
}
