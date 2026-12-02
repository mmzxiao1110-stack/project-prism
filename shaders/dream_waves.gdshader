shader_type canvas_item;
// Slow, dreamy "deep sea / deep space" background: a dark gradient, soft
// drifting nebula, layered glowing waves and twinkling stars, rendered in
// chunky pixels so it sits nicely behind the pixel-art board.

uniform float speed = 0.35;          // overall animation speed (lower = slower)
uniform float pixel_size = 6.0;      // size of the background "pixels"
uniform vec3 deep_top : source_color = vec3(0.020, 0.024, 0.075);
uniform vec3 deep_bottom : source_color = vec3(0.012, 0.070, 0.110);
uniform vec3 wave_a : source_color = vec3(0.25, 0.75, 0.80);   // aqua
uniform vec3 wave_b : source_color = vec3(0.55, 0.42, 0.95);   // violet
uniform vec3 wave_c : source_color = vec3(0.95, 0.55, 0.78);   // pink

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
		mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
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

float wave_band(vec2 uv, float base_y, float amp, float freq, float t, float phase, float width) {
	float y = base_y
		+ amp * sin(uv.x * freq + t + phase)
		+ amp * 0.45 * sin(uv.x * freq * 2.3 - t * 1.3 + phase * 1.7);
	float d = uv.y - y;
	// Glow above the crest, a brighter thin line at the crest.
	return exp(-d * d / width) * 0.55 + exp(-d * d / (width * 0.04)) * 0.35;
}

void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 frag = floor(FRAGCOORD.xy / pixel_size) * pixel_size;
	vec2 uv = frag / res;
	float aspect = res.x / res.y;
	vec2 p = vec2(uv.x * aspect, uv.y);
	float t = TIME * speed;

	vec3 col = mix(deep_top, deep_bottom, smoothstep(0.0, 1.0, uv.y));

	// Drifting nebula clouds.
	float n = fbm(p * 2.2 + vec2(t * 0.06, -t * 0.03));
	float n2 = fbm(p * 3.5 - vec2(t * 0.04, t * 0.05) + 7.0);
	col += wave_b * pow(n, 3.0) * 0.35;
	col += wave_a * pow(n2, 4.0) * 0.30;

	// Layered slow waves, brighter towards the bottom like a sea of light.
	col += wave_a * wave_band(p, 0.62, 0.035, 2.2, t * 0.55, 0.0, 0.0040) * 0.30;
	col += wave_b * wave_band(p, 0.72, 0.045, 1.6, t * 0.40, 2.1, 0.0060) * 0.28;
	col += wave_c * wave_band(p, 0.82, 0.030, 2.8, t * 0.65, 4.2, 0.0030) * 0.18;
	col += wave_a * wave_band(p, 0.92, 0.040, 1.9, t * 0.35, 1.3, 0.0080) * 0.25;
	col += wave_b * wave_band(p, 0.38, 0.025, 1.2, t * 0.30, 5.0, 0.0050) * 0.10;

	// Twinkling stars, mostly in the upper "sky".
	vec2 cell = floor(frag / (pixel_size * 6.0));
	float h = hash(cell);
	if (h > 0.965) {
		float tw = 0.5 + 0.5 * sin(TIME * (0.6 + h * 1.5) + h * 40.0);
		vec2 local = fract(frag / (pixel_size * 6.0)) - 0.5;
		float star = step(length(local), 0.12);
		col += vec3(0.85, 0.9, 1.0) * star * tw * (1.0 - uv.y * 0.7) * 0.7;
	}

	// Soft vignette and a whisper of film grain for that nostalgic feel.
	vec2 c = uv - 0.5;
	col *= 1.0 - dot(c, c) * 0.9;
	col += (hash(frag + floor(TIME * 8.0)) - 0.5) * 0.012;

	COLOR = vec4(col, 1.0);
}
