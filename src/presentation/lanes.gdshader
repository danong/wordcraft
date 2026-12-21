shader_type canvas_item;
render_mode unshaded;

// Measure both ruled edges from the same curved centerline as Lanes.pose.
float channel(vec2 p, vec4 links) {
	vec2 low = links.zw;
	vec2 high = links.xy;
	vec2 arms = high + low;
	if (arms.x == 1.0 && arms.y == 1.0) {
		return abs(length(p - (high - low) * 0.5) - 0.5);
	}
	vec2 q = abs(p - clamp(p, -low * 0.5, high * 0.5));
	if (arms.x == 0.0 || arms.y == 0.0 || q.x + q.y > 0.0) {
		return length(q);
	}
	return 0.5 - length(0.5 - abs(p));
}

void fragment() {
	// Derivatives of the unwrapped grid stay continuous across tile seams.
	float width = max(0.009, fwidth(UV.y / TEXTURE_PIXEL_SIZE.y) * 0.59);
	vec4 links = texture(TEXTURE, UV);
	vec4 ink = vec4(0.0);
	if (dot(links, vec4(1.0)) > 0.0) {
		vec2 p = fract(UV / TEXTURE_PIXEL_SIZE) - 0.5;
		float d = channel(p, links) - 0.355;
		float light = clamp((channel(p + 0.006, links) - channel(p - 0.006, links)) * 59.0, -1.0, 1.0);
		float rule = 0.63 * (1.0 - smoothstep(0.0, width * 1.65, abs(d)));
		rule += 0.22 * (1.0 - smoothstep(0.0, width, abs(d - 0.047)));
		float bevel = light * (1.0 - smoothstep(0.0, 0.074, abs(d)));
		float inside = 1.0 - smoothstep(-0.03, 0.03, d);
		ink = vec4(mix(vec3(0.99,0.94,0.84),vec3(0.88,0.765,0.63),inside), 0.37 * inside);
		float dark = rule + max(0.0,-bevel) * 0.21;
		float shine = max(0.0,bevel) * 0.62;
		ink.rgb = mix(ink.rgb, vec3(1.0,0.98,0.9), shine);
		ink.rgb = mix(ink.rgb, vec3(0.17,0.105,0.06), min(1.0,dark * 1.8));
		ink.a = max(ink.a, max(shine, dark));
	}
	COLOR = ink;
}
