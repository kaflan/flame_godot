shader_type sky;

uniform vec3 zenith : source_color = vec3(0.005, 0.01, 0.035);
uniform vec3 horizon : source_color = vec3(0.04, 0.05, 0.11);

float hash(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

void sky() {
	vec3 d = EYEDIR;
	float up = clamp(d.y, 0.0, 1.0);
	vec3 col = mix(horizon, zenith, pow(up, 0.5));
	// Stars: hash a fine grid on the view direction.
	vec3 cell = floor(d * 220.0);
	float h = hash(cell);
	if (h > 0.9975 && d.y > 0.02) {
		vec3 c = (cell + 0.5) / 220.0;
		float dist = length(d - normalize(c)) * 220.0;
		float tw = 0.6 + 0.4 * sin(TIME * (2.0 + h * 40.0) + h * 100.0);
		col += vec3(0.9, 0.93, 1.0) * smoothstep(0.6, 0.0, dist) * tw * 1.4;
	}
	if (d.y < 0.0) {
		col = horizon * 0.3;
	}
	COLOR = col;
}
