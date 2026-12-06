// Glossy red/white candy-cane stripes, spiralling in world space so stripes stay
// continuous across the cane's stick and hook.
shader_type spatial;

uniform vec3 stripe_color : source_color = vec3(0.8, 0.02, 0.04);
uniform float stripes = 9.0;

varying vec3 v_local;

void vertex() {
	v_local = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - MODEL_MATRIX[3].xyz;
}

void fragment() {
	float ang = atan(v_local.z, v_local.x) / 6.2831853;
	float band = fract(v_local.y * stripes + ang * 2.0 + v_local.x * 4.0);
	float s = smoothstep(0.45, 0.5, band) - smoothstep(0.95, 1.0, band);
	ALBEDO = mix(vec3(0.95, 0.94, 0.92), stripe_color, s);
	ROUGHNESS = 0.18;
	SPECULAR = 0.7;
}
