// Fallback ground (used where Terrain3D isn't available, e.g. the web build):
// snow on flat ground, dark rock on steep slopes, with procedural sparkle and bumps.
shader_type spatial;

varying vec3 v_world;
varying vec3 v_wnormal;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return s;
}

void fragment() {
	vec2 p = v_world.xz;
	float n = fbm(p * 0.35);
	vec3 snow = mix(vec3(0.7, 0.75, 0.86), vec3(0.9, 0.93, 1.0), n);
	vec3 rock = mix(vec3(0.12, 0.12, 0.13), vec3(0.3, 0.29, 0.28), fbm(p * 0.8));
	float slope = 1.0 - v_wnormal.y;
	float rock_amt = smoothstep(0.22, 0.32, slope + (n - 0.5) * 0.15);
	ALBEDO = mix(snow, rock, rock_amt);
	ROUGHNESS = mix(0.8, 0.9, rock_amt);
	// Bumpy snow: perturb the normal with the noise gradient.
	float e = 0.15;
	float hx = fbm((p + vec2(e, 0.0)) * 0.9) - fbm((p - vec2(e, 0.0)) * 0.9);
	float hz = fbm((p + vec2(0.0, e)) * 0.9) - fbm((p - vec2(0.0, e)) * 0.9);
	vec3 bumped = normalize(v_wnormal - vec3(hx, 0.0, hz) * 1.2);
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);
	// Tiny ice-crystal glints.
	float glint = step(0.997, hash(floor(p * 40.0))) * (1.0 - rock_amt);
	EMISSION = vec3(0.6, 0.7, 1.0) * glint * 0.4;
}
