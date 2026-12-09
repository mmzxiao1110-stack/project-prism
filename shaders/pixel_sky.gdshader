shader_type canvas_item;
// Pixel Sky: a Godot port of the Tesella background pack (code/pixel-sky.js).
// Dithered colour bands that ripple like water, two slow glows drifting
// through, and a few pixel bubbles rising. Drawn at low resolution (one sky
// pixel = `pixel` screen pixels) and stepped at `fps` frames per second.
// Colours come from the presets in scripts/pixel_sky.gd.

uniform vec3 ground : source_color = vec3(0.106, 0.102, 0.129);
uniform vec3 panel : source_color = vec3(0.169, 0.161, 0.196);
uniform vec3 you : source_color = vec3(0.486, 0.780, 0.749);
uniform vec3 special : source_color = vec3(0.706, 0.639, 0.933);
uniform vec2 rect_size = vec2(1920.0, 1080.0);  // size of the ColorRect, set by pixel_sky.gd
uniform float pixel = 8.0;  // each sky pixel is 8x8 screen pixels
uniform float fps = 12.0;
uniform float seed = 7.0;
uniform bool solid = false;  // one flat colour (ground): no bands, glow or bubbles
// The screen transition draws a second sky over everything: `cover` (0 to 1)
// is how much of the screen it has flooded, in wavy dithered pools (the UI
// sinks under the sky and comes back up). 2.0 (the default) draws it all.
uniform float cover = 2.0;

const float BANDS = 9.0;
const vec3 CREAM = vec3(0.949, 0.910, 0.824);  // #F2E8D2

float bayer(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int i = y * 4 + x;
	float b[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (b[i] + 0.5) / 16.0;
}

float hash(float n) {
	return fract(sin(n * 127.1 + seed * 311.7) * 43758.5453);
}

vec3 band_color(float i) {
	float t = i / (BANDS - 1.0);
	vec3 deep = mix(ground, vec3(0.0), 0.3);
	if (t < 0.55) {
		return mix(deep, panel, t / 0.55);
	}
	return mix(panel, mix(panel, you, 0.45), (t - 0.55) / 0.45);
}

// Bounce between lo and hi, like the glows in pixel-sky.js.
float pingpong(float start, float v, float t, float lo, float hi) {
	float span = hi - lo;
	float u = (start - lo) / span + v * t / span;
	return lo + span * abs(mod(u + 1.0, 2.0) - 1.0);
}

vec3 apply_glow(vec3 c, vec2 g, float r, vec3 gc, vec2 sky, vec2 dims, float th) {
	float m = max(dims.x, dims.y);
	float dx = (sky.x / dims.x - g.x) * (dims.x / m);
	float dy = (sky.y / dims.y - g.y) * (dims.y / m);
	float v = 1.0 - sqrt(dx * dx + dy * dy) / r;
	if (v <= 0.0) {
		return c;
	}
	float lvl = floor(v * 3.0 + th);
	if (lvl > 0.0) {
		c = mix(c, gc, min(3.0, lvl) * 0.1);
	}
	return c;
}

void fragment() {
	vec2 dims = ceil(rect_size / pixel);
	vec2 sky = floor(UV * rect_size / pixel);
	float s = floor(TIME * fps) / fps;  // step the animation at a low frame rate
	float th = bayer(sky);
	if (cover < 1.5) {
		// Slow overlapping swells: where the sea is high it floods first.
		// The flood's edge steps in half-size pixels (fine), smoother than
		// the sky's; q is in swell units: a few big pools across the screen.
		float t = TIME;
		vec2 fine = floor(UV * rect_size / (pixel * 0.5));
		vec2 q = fine / 6.0;
		float f = 0.5
			+ 0.22 * sin(q.x * 0.11 + q.y * 0.07 + t * 2.1)
			+ 0.16 * sin(q.y * 0.19 - q.x * 0.05 - t * 1.7)
			+ 0.10 * sin((q.x + q.y) * 0.31 + t * 3.3);
		if (cover * 1.3 - 0.15 + (bayer(fine) - 0.5) * 0.18 < f) {
			discard;
		}
	}

	// Band edges ride a wave, with a dithered step between neighbours.
	float wave = sin(sky.x * 0.16 + s * 1.3) * 0.32 + sin(sky.x * 0.05 - s * 0.7) * 0.28;
	float fy0 = (sky.y / max(1.0, dims.y - 1.0)) * (BANDS - 1.0);
	float bi = clamp(floor(fy0 + wave + th), 0.0, BANDS - 1.0);
	vec3 c = band_color(bi);

	// Two soft glows drifting and bouncing slowly.
	vec2 g1 = vec2(pingpong(0.28, 0.004, s, 0.1, 0.9), pingpong(0.35, 0.002, s, 0.15, 0.85));
	vec2 g2 = vec2(pingpong(0.72, -0.003, s, 0.1, 0.9), pingpong(0.65, -0.0025, s, 0.15, 0.85));
	c = apply_glow(c, g1, 0.42, you, sky, dims, th);
	c = apply_glow(c, g2, 0.38, special, sky, dims, th);

	// Nine pixel bubbles rising, wrapping back to the bottom at a new x.
	for (int i = 0; i < 9; i++) {
		float fi = float(i);
		float y0 = hash(fi * 3.1 + 1.0);
		float v = 0.012 + hash(fi * 5.7 + 2.0) * 0.02;
		float p = hash(fi * 7.3 + 3.0) * 6.28;
		bool big = hash(fi * 9.9 + 4.0) < 0.4;
		float travel = (1.02 - y0) + v * s;
		float cycle = floor(travel / 1.04);
		float by = floor((1.02 - mod(travel, 1.04)) * dims.y);
		float bx0 = cycle < 0.5 ? hash(fi * 2.3 + 5.0) : hash(fi * 13.0 + cycle * 17.0);
		float bx = floor(bx0 * dims.x + sin(p + s * 1.6) * 1.5);
		vec2 d = sky - vec2(bx, by);
		if (big) {
			if (d == vec2(0.0, -1.0) || d == vec2(-1.0, 0.0)) { c = mix(c, CREAM, 0.22); }
			else if (d == vec2(1.0, 0.0) || d == vec2(0.0, 1.0)) { c = mix(c, CREAM, 0.16); }
			else if (d == vec2(-1.0, -1.0)) { c = mix(c, CREAM, 0.1); }
		} else if (d == vec2(0.0)) {
			c = mix(c, CREAM, 0.2);
		}
	}

	COLOR = solid ? vec4(ground, 1.0) : vec4(c, 1.0);
}
