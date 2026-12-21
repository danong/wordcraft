shader_type canvas_item;
float hash(vec2 p){
 vec3 t=fract(p.xyx*vec3(.1031,.1030,.0973));
 t+=dot(t,t.yzx+33.33);
 return fract((t.x+t.y)*t.z);
}
float value_noise(vec2 p){
 vec2 i=floor(p),f=fract(p);
 f=f*f*(3.-2.*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y)-.5;
}
float fb(vec2 p){
 float s=0.,w=1.;
 for(int i=0;i<6;i++){
 s+=value_noise(p)*w;
 p=mat2(vec2(1.76,1.11),vec2(-1.11,1.76))*p+17.;
 w*=.61;
 }
 return s;
}

// Signed distance to the nearest opposite cell. Adjacent blocked cells
// share an interior, including along their common edge.
void fragment() {
	vec2 uv = UV;
	vec2 step_size = TEXTURE_PIXEL_SIZE;
	vec2 local = fract(uv / step_size) - 0.5;
	float inside = texture(TEXTURE, uv).a;
	float distance_to_edge = 1.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 offset = vec2(float(x), float(y));
			if (texture(TEXTURE, uv + offset * step_size).a != inside) {
				distance_to_edge = min(distance_to_edge, length(max(abs(local - offset) - 0.5, vec2(0.0))));
			}
		}
	}
	float d = (1.0 - 2.0 * inside) * distance_to_edge * 57.8;
	vec2 p = UV / TEXTURE_PIXEL_SIZE * 57.8;
	vec4 mark = vec4(0.0);
	if (d < 32.0) {
		float grain = value_noise(p * 1.7) + 0.5 * value_noise(p * vec2(0.6, 3.0));
		float cloud = fb(p * 0.034);
		float fuzz = fb(p * 0.26);
		float heat = -d + fb(p * 0.017 + 43.0) * 13.0 + cloud * 6.0 + fuzz * 2.0 + grain * 0.85 + fb(p * 0.061 + 55.0) * 5.0;
		float stain = smoothstep(-14.0, 9.0, heat + fuzz * 2.0);
		vec3 ash = mix(vec3(0.82, 0.775, 0.706), vec3(0.505, 0.449, 0.39) + cloud * 0.09, smoothstep(1.0, 9.0, heat));
		ash = mix(ash, vec3(0.67, 0.637, 0.596) + cloud * 0.14, smoothstep(9.0, 17.0, heat));
		ash += grain * 0.091 + fuzz * 0.056 - 0.15 * exp(-abs(heat - 9.0) * 0.7);
		mark = vec4(ash, stain * (1.0 - smoothstep(23.0, 32.0, d)));
	}
	COLOR = mark;
}
