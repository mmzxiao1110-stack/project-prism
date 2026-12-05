shader_type canvas_item;
// Clear glass behind the board: a light blur of whatever is drawn behind it
// (the sky), with its colours boosted so they look more vibrant through the
// glass, a whisper of white frost, and the panel itself partly see-through.
// Samples the screen at full resolution only (no mipmaps), because the
// Compatibility renderer doesn't build screen mipmaps on every GPU.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float spread = 3.0;           // screen pixels between blur samples
uniform float whiten = 0.03;          // how much white frost to add
uniform float saturation = 1.9;       // > 1 makes the colours behind the glass more vivid
uniform float brightness = 1.25;      // > 1 lifts them a little
uniform float opacity = 0.85;         // 1 = only the glass view, lower = more of the raw sky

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
	float grey = dot(blurred, vec3(0.299, 0.587, 0.114));
	vec3 vivid = clamp(mix(vec3(grey), blurred, saturation) * brightness, 0.0, 1.0);
	COLOR = vec4(mix(vivid, vec3(1.0), whiten), opacity);
}
