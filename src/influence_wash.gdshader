shader_type canvas_item;

uniform sampler2D previous : filter_linear, hint_default_transparent;
uniform float spread = 1.0;

float hash(vec2 p) {
	vec3 t = fract(p.xyx * vec3(.1031, .1030, .0973));
	t += dot(t, t.yzx + 33.33);
	return fract((t.x + t.y) * t.z);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1,0)), f.x),
		mix(hash(i + vec2(0,1)), hash(i + 1.0), f.x), f.y) - 0.5;
}

float cloud(vec2 p) {
	float sum = 0.0;
	float weight = 1.0;
	for (int i = 0; i < 5; i++) {
		sum += weight * grain(p);
		p = mat2(vec2(1.76,1.11),vec2(-1.11,1.76)) * p + 17.0;
		weight *= 0.59;
	}
	return sum;
}

void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	float a = cloud(p * 0.19);
	float b = cloud(p * 0.083 + 27.0);
	float fiber = grain(p * 7.0);
	vec2 warp = vec2(a, b) * 2.7 + fiber * 0.42;
	vec4 pigment = texture(TEXTURE, UV + warp * TEXTURE_PIXEL_SIZE);
	if (spread < 1.0) {
		vec4 old = texture(previous, UV + warp * TEXTURE_PIXEL_SIZE);
		float phase = smoothstep(0.0, 1.0, spread + (pigment.a - 0.5 + a * 0.35) * spread * (1.0 - spread) * 3.0);
		pigment = mix(old, pigment, phase);
	}
	// The CPU plate contains mixed color and pooled edges for each source.
	// Displace it in world coordinates so the paper stays still while panning.
	float eddy = cloud(p * 0.39 + warp * 0.34);
	float granulation = 0.94 + a * 0.39 + eddy * 0.49 + fiber * 0.16;
	COLOR = vec4(pigment.rgb, clamp(pigment.a * granulation, 0.0, 0.81));
}
