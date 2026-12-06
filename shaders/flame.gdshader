// Volumetric flame (v2): raymarches advected, vertically stretched noise inside a unit
// BoxMesh (size 1,1,1). Scale the MeshInstance3D to size the flame.
// Emission-only (fire is mostly self-lit and transparent), black-body coloured, additive,
// so values above 1 bloom through the Environment glow.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform float seed = 0.0;
uniform float speed = 1.0;
uniform float intensity = 1.3;
uniform int steps = 64;
uniform float width = 0.42;      // flame radius at base, in box units
uniform float rise_speed = 2.2;  // how fast the noise field climbs
uniform float stretch = 2.6;     // vertical stretch of the noise: higher = longer tongues

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

varying vec3 v_obj_pos;
varying vec3 v_cam_obj;

void vertex() {
	v_obj_pos = VERTEX;
	v_cam_obj = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0); // quintic: no grid creases
	return mix(mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x),
	               mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
	           mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
	               mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Rotating each octave hides the axis-aligned look of value noise.
const mat3 OCT = mat3(vec3(0.00, 0.80, 0.60), vec3(-0.80, 0.36, -0.48), vec3(-0.60, -0.48, 0.64));

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 5; i++) {
		s += a * vnoise(p);
		p = OCT * p * 2.02;
		a *= 0.5;
	}
	return s / 0.96875;
}

// x = density, y = temperature (0..1)
vec2 flame(vec3 p, float t) {
	float h = clamp(p.y + 0.5, 0.0, 1.0);
	vec3 s = vec3(seed * 17.0, seed * 3.0, seed * 11.0);

	// Whole-flame sway, growing with height.
	vec2 sway = vec2(vnoise(vec3(t * 0.8, p.y * 1.2, seed)),
	                 vnoise(vec3(t * 0.8 + 5.0, p.y * 1.2, seed + 9.0))) - 0.5;
	vec3 q = p;
	q.xz -= sway * h * h * 0.7;

	// Large tongues: noise squashed in xz and stretched in y, scrolling upward.
	float n = fbm(vec3(q.x * 3.6, q.y * 3.6 / stretch - t * rise_speed, q.z * 3.6) + s);
	// Fine licks scroll faster.
	float nf = fbm(vec3(q.x * 8.0, q.y * 8.0 / stretch - t * rise_speed * 2.1, q.z * 8.0) + s * 1.7);

	// Teardrop profile, wide and rounded at the base, tapering to the tip.
	float r = width * pow(1.0 - h, 0.65) * mix(0.55, 1.0, smoothstep(0.0, 0.2, h));
	float d = length(q.xz) / max(r, 1e-3);

	float edge = d - 1.0 + (n - 0.5) * 1.8 * (0.35 + h) + (nf - 0.5) * 0.6;
	float dens = smoothstep(0.12, -0.3, edge);
	// Tongues tear off near the top.
	dens *= smoothstep(0.0, 0.22, n * 0.85 + nf * 0.35 - h * 1.05 + 0.18);

	float temp = clamp(1.05 - d * 0.75, 0.0, 1.0) * (1.0 - h * 0.8) * (0.65 + 0.7 * nf);
	return vec2(dens, clamp(temp, 0.0, 1.0));
}

vec3 blackbody(float T) {
	vec3 c = mix(vec3(0.25, 0.015, 0.0), vec3(0.95, 0.16, 0.01), smoothstep(0.0, 0.3, T));
	c = mix(c, vec3(1.0, 0.48, 0.07), smoothstep(0.25, 0.55, T));
	c = mix(c, vec3(1.0, 0.8, 0.38), smoothstep(0.5, 0.8, T));
	c = mix(c, vec3(1.0, 0.97, 0.88), smoothstep(0.82, 1.0, T));
	return c;
}

vec2 box_hit(vec3 ro, vec3 rd) {
	vec3 inv = 1.0 / rd;
	vec3 t0 = (vec3(-0.5) - ro) * inv;
	vec3 t1 = (vec3(0.5) - ro) * inv;
	vec3 tmin = min(t0, t1);
	vec3 tmax = max(t0, t1);
	return vec2(max(max(tmin.x, tmin.y), tmin.z), min(min(tmax.x, tmax.y), tmax.z));
}

void fragment() {
	vec3 ro = v_cam_obj;
	vec3 rd = normalize(v_obj_pos - v_cam_obj);
	vec2 hit = box_hit(ro, rd);
	float t_enter = max(hit.x, 0.0);
	// Stop the ray at opaque geometry (logs, stones) so the flame sits *among* them.
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, depth) * 2.0 - 1.0, 1.0);
	view.xyz /= view.w;
	vec3 scene_obj = (inverse(MODEL_MATRIX) * (INV_VIEW_MATRIX * vec4(view.xyz, 1.0))).xyz;
	float t_scene = length(scene_obj - ro);
	float t_exit = min(hit.y, t_scene);
	float len = max(t_exit - t_enter, 0.0);
	float dt = len / float(steps);
	float t = TIME * speed;
	float jitter = hash(vec3(FRAGCOORD.xy, fract(TIME * 7.0) * 61.0));

	vec3 acc = vec3(0.0);
	float trans = 1.0;
	for (int i = 0; i < steps; i++) {
		vec3 p = ro + rd * (t_enter + (float(i) + jitter) * dt);
		vec2 f = flame(p, t);
		if (f.x > 0.002) {
			float h = p.y + 0.5;
			float T = f.y;
			// Emitted energy rises steeply with temperature (Stefan-Boltzmann flavour).
			vec3 e = blackbody(T) * (0.12 + 3.6 * T * T * T);
			// Faint blue combustion at the very base.
			e += vec3(0.1, 0.22, 0.9) * smoothstep(0.1, 0.0, h) * 0.8;
			float a = f.x * dt * 5.5;
			acc += e * a * trans;
			trans *= exp(-a * 0.25);
			if (trans < 0.02) {
				break;
			}
		}
	}
	ALBEDO = acc * intensity;
	ALPHA = 1.0;
}
