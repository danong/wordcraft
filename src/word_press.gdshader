shader_type canvas_item;

// A small corner radius leaves square shoulders on adjacent words.
float run(vec2 p, vec2 ends, vec2 inset) {
	if (ends.x < 0.5) {
		return 2.0;
	}
	vec2 q = abs(p - vec2((ends.y - ends.x) * 0.5, 0.0));
	q -= vec2((ends.x + ends.y - 1.0) * 0.5, 0.5) - inset - 0.065;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.065;
}

float relief(vec2 p, vec4 spans) {
	float d = run(p, spans.xy, vec2(0.068, 0.066));
	float e = run(p.yx, spans.zw, vec2(0.066, 0.08));
	float blend = max(0.0, 1.0 - abs(d - e) / 0.056);
	d = min(d, e) - 0.014 * blend * blend;
	return 0.67 * smoothstep(-0.038, 0.038, -d) + 0.33 * smoothstep(-0.105, 0.105, -d);
}

void fragment() {
	vec4 spans = round(texture(TEXTURE, UV) * 255.0);
	vec4 ink = vec4(0.0);
	if (spans.x + spans.z > 0.0) {
		vec2 p = fract(UV / TEXTURE_PIXEL_SIZE) - vec2(0.5, 0.502);
		vec2 light = vec2(0.024, 0.029);
		float h = relief(p, spans);
		float slope = relief(p + light, spans) - relief(p - light, spans);
		float shade = 0.58 * max(-slope, 0.0)
			+ 0.24 * max(0.0, relief(p - 2.0 * light, spans) - h);
		float stock = min(0.94, max(slope, 0.0) * 0.78 + h * 0.61);
		// Composite the shadow over the shoulder without cutting out the paper.
		ink.a = stock * (1.0 - shade) + shade;
		ink.rgb = mix(vec3(1.0, 0.966, 0.875), vec3(0.145, 0.102, 0.07),
			shade / max(ink.a, 0.001));
	}
	COLOR = ink;
}
