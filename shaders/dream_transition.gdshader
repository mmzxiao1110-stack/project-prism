shader_type canvas_item;
// Full-screen dreamy transition: a soft, wavy tide that rises from the centre
// outwards (progress 0 -> 1 covers the screen), with drifting bubbles and
// starlight in deep ocean/space colours.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec2 rect_size = vec2(1920.0, 1080.0);
uniform vec3 deep : source_color = vec3(0.04, 0.05, 0.12);
uniform vec3 glow : source_color = vec3(0.45, 0.62, 0.85);
uniform vec3 accent : source_color = vec3(0.72, 0.64, 0.93);
uniform float pixel = 4.0;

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

void fragment() {
	// Chunky pixels, to match the art.
	vec2 px = floor(UV * rect_size / pixel) * pixel;
	vec2 uv = px / rect_size;
	vec2 c = (uv - 0.5) * vec2(rect_size.x / rect_size.y, 1.0);
	float r = length(c);
	float t = TIME;
	// Wavy edge: ripples around the circle plus slow noise.
	float ang = atan(c.y, c.x);
	float wave = 0.035 * sin(ang * 7.0 + t * 2.2) + 0.03 * sin(ang * 3.0 - t * 1.3)
		+ 0.06 * (noise(c * 6.0 + vec2(t * 0.4, -t * 0.3)) - 0.5);
	float reach = progress * 1.35;
	float edge = reach - r + wave;
	float cover = smoothstep(0.0, 0.05, edge);
	// The tide itself: deep water, lit softly from the middle.
	float depth = clamp(1.0 - r * 0.9, 0.0, 1.0);
	vec3 col = mix(deep, glow * 0.35, depth * 0.6);
	col += accent * 0.12 * noise(c * 3.0 + t * 0.2);
	// Bubbles: small rising rings.
	vec2 bp = uv * vec2(rect_size.x / rect_size.y, 1.0) * 14.0;
	bp.y += t * 0.9;
	vec2 cell = floor(bp);
	vec2 f = fract(bp) - 0.5;
	float h = hash(cell);
	float bub = step(0.86, h) * smoothstep(0.22, 0.17, length(f + vec2(0.0, (h - 0.9) * 2.0))) * (1.0 - smoothstep(0.10, 0.14, length(f + vec2(0.0, (h - 0.9) * 2.0))));
	col += glow * bub * 0.55;
	// Starlight specks.
	float star = step(0.995, hash(floor(uv * rect_size / (pixel * 2.0)) + floor(t * 3.0)));
	col += vec3(star) * 0.6;
	// A bright foam line right at the edge of the tide.
	float foam = smoothstep(0.05, 0.0, abs(edge)) * step(0.001, progress);
	col = mix(col, glow + 0.25, foam * 0.7);
	COLOR = vec4(col, max(cover, foam * 0.8));
}
