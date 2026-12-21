shader_type canvas_item;

// Rounded impression along one axis, measured in cells.
float run(vec2 p, vec2 ends, vec2 inset) {
	if (ends.x < 0.5) {
		return 2.0;
	}
	vec2 q = abs(p - vec2((ends.y - ends.x) * 0.5, 0.0));
	q -= vec2((ends.x + ends.y - 1.0) * 0.5, 0.5) - inset - 0.23;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.23;
}

float relief(vec2 p, vec4 spans) {
	float d = run(p, spans.xy, vec2(0.05, 0.163));
	float e = run(p.yx, spans.zw, vec2(0.163, 0.06));
	float blend = max(0.0, 1.0 - abs(d - e) / 0.168);
	d = min(d, e) - 0.042 * blend * blend;
	return 0.67 * smoothstep(-0.038, 0.038, -d) + 0.33 * smoothstep(-0.105, 0.105, -d);
}

void fragment() {
	vec4 spans = round(texture(TEXTURE, UV) * 255.0);
	vec4 ink = vec4(0.0);
	if (spans.x + spans.z > 0.0) {
		vec2 p = fract(UV / TEXTURE_PIXEL_SIZE) - vec2(0.5, 0.443);
		vec2 light = vec2(0.018, 0.027);
		float h = relief(p, spans);
		float slope = relief(p + light, spans) - relief(p - light, spans);
		float shade = 0.78 * (max(-slope, 0.0) * 0.71 + 0.12 * max(0.0, relief(p - 2.0 * light, spans) - h));
		// A compressed outer rim keeps the lit edge legible on pale stock.
		shade += 0.11 * max(0.0, relief(p + 2.0 * light, spans) - relief(p + light, spans));
		ink = shade > 0.0 ? vec4(0.14, 0.11, 0.08, shade) : vec4(1.0, 0.99, 0.95, min(0.92, slope * 1.12 + h * 0.42));
	}
	COLOR = ink;
}
