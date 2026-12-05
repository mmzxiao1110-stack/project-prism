shader_type canvas_item;
// Tesella's pixel wave transition (pack: tesella-wave-transition, code/pixel-wave.js),
// ported to a shader: a wavy front of foam rolls down the screen (and a little to
// the right), deep water behind it fading from teal to lavender to dark, with
// bubbles rising through. Covers the screen, holds, then rolls on.

uniform float el = 0.0;          // ms since the wave started
uniform float in_ms = 1000.0;
uniform float hold_ms = 260.0;
uniform float out_ms = 1100.0;
uniform float pixel = 3.0;       // screen px per wave pixel
uniform vec2 rect_size = vec2(1920.0, 1080.0);
uniform vec3 foam = vec3(0.949, 0.910, 0.824);    // #F2E8D2
uniform vec3 lav = vec3(0.486, 0.780, 0.749);     // #7CC7BF (top water)
uniform vec3 sea = vec3(0.706, 0.639, 0.933);     // #B4A3EE (mid water)
uniform vec3 ground = vec3(0.106, 0.102, 0.129);  // #1B1A21
uniform vec3 panel = vec3(0.169, 0.161, 0.196);   // #2B2932

float ease(float k) { return k < 0.5 ? 2.0 * k * k : 1.0 - pow(-2.0 * k + 2.0, 2.0) / 2.0; }

float bayer(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int b[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(b[y * 4 + x]) + 0.5) / 16.0;
}

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }

vec3 stop_col(int i) {
	vec3 deep = mix(ground, vec3(0.0), 0.2);
	if (i <= 0) return lav;
	if (i == 1) return mix(lav, sea, 0.5);
	if (i == 2) return sea;
	if (i == 3) return mix(sea, panel, 0.55);
	if (i == 4) return mix(panel, deep, 0.4);
	return deep;
}

void fragment() {
	vec2 cells = ceil(rect_size / pixel);
	float W = cells.x;
	float H = cells.y;
	vec2 p = floor(UV * rect_size / pixel);   // this wave pixel
	float s = el / 1000.0;
	bool out_phase = el > in_ms + hold_ms;
	float k_in = ease(clamp(el / in_ms, 0.0, 1.0));
	float k_out = out_phase ? ease(clamp((el - in_ms - hold_ms) / out_ms, 0.0, 1.0)) : 0.0;
	float f_end = 1.25;
	float f_in = -0.2 + k_in * (f_end + 0.2);
	float f_out = -0.2 + k_out * (f_end + 0.2);
	float wave = sin(p.x * pixel * 0.012 + s * 3.2) * 0.035 + sin(p.x * pixel * 0.005 - s * 1.7) * 0.03;
	float v = (p.y / H) * 0.8 + (p.x / W) * 0.2 + wave;
	float depth = f_in - v;
	float tail = v - f_out;
	if (depth < 0.0 || (out_phase && tail < 0.0)) {
		COLOR = vec4(0.0);
	} else {
		float th = bayer(p);
		float edge = out_phase ? min(depth, tail) : depth;
		vec3 c;
		if (edge < 0.025) {
			c = th < 0.75 ? foam : lav;
		} else if (edge < 0.06 && th < 0.25) {
			c = foam;
		} else {
			float z = clamp((depth - 0.06) / 0.28, 0.0, 4.999);
			int i = int(floor(z));
			c = th < z - float(i) ? stop_col(i + 1) : stop_col(i);
		}
		// Bubbles: some columns carry a soft ring drifting up.
		for (int dx = -1; dx <= 1; dx++) {
			float bx = p.x + float(dx);
			float h = hash(bx);
			if (h < 0.22) {
				float speed = 10.0 + hash(bx + 17.0) * 18.0;
				float by = floor(H + 2.0 - mod(s * speed * 60.0 * 0.016 + hash(bx + 31.0) * (H + 4.0), H + 4.0));
				vec2 d = p - vec2(bx, by);
				float a = 0.0;
				if (d == vec2(0.0, -1.0)) a = 0.35;
				else if (d == vec2(-1.0, 0.0)) a = 0.3;
				else if (d == vec2(1.0, 0.0)) a = 0.2;
				else if (d == vec2(0.0, 1.0)) a = 0.2;
				c = mix(c, foam, a);
			}
		}
		COLOR = vec4(c, 1.0);
	}
}
