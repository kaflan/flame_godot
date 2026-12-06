// Charred log: dark bark with glowing ember cracks that slowly breathe.
// Glow is stronger near the fire's centre (world origin) and lower down.
shader_type spatial;

uniform vec3 fire_center = vec3(0.0, 0.4, 0.0);
uniform float ember_energy = 6.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
	               mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
	           mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
	               mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p *= 2.1;
		a *= 0.5;
	}
	return s;
}

void fragment() {
	vec3 p = v_world;
	// Cracks: thin bands where the noise crosses 0.5 (ridges of |n - 0.5|).
	float n = fbm(p * 7.0);
	float crack = 1.0 - smoothstep(0.0, 0.045, abs(n - 0.5));
	// Charcoal scales: slight variation in the bark.
	float bark = fbm(p * 22.0);
	ALBEDO = mix(vec3(0.035, 0.025, 0.02), vec3(0.09, 0.06, 0.04), bark);
	ROUGHNESS = 0.95;

	float near = smoothstep(1.1, 0.2, length(p - fire_center));
	float pulse = 0.65 + 0.35 * sin(TIME * 1.7 + fbm(p * 3.0) * 12.0);
	float heat = crack * near * pulse;
	// Hot cracks go from deep red to orange-yellow.
	vec3 hot = mix(vec3(0.8, 0.08, 0.0), vec3(1.0, 0.55, 0.12), heat);
	// A soft overall smoulder near the core.
	EMISSION = hot * heat * ember_energy + vec3(0.5, 0.06, 0.0) * near * near * 0.35;
}
