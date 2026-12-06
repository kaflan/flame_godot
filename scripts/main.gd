extends Node3D
## Snowy Christmas night with a raymarched 3D campfire.
## The whole scene is built in code so it stays readable in one place.

const FLAME_SHADER := preload("res://shaders/flame.gdshader")
const SKY_SHADER := preload("res://shaders/night_sky.gdshader")
const EMBER_SHADER := preload("res://shaders/ember_log.gdshader")
const MUSIC := preload("res://audio/christmas.wav")
const CRACKLE := preload("res://audio/crackle.wav")
const GROUND_SHADER := preload("res://shaders/snow_ground.gdshader")
const CANDY_SHADER := preload("res://shaders/candy_stripes.gdshader")
const TRACKS_PATH := "res://audio/christmas_tracks.json"

const FIRE_CENTER := Vector3(0.0, 0.0, 0.0)

var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _time := 0.0

var _fire_light: OmniLight3D
var _fire_light_base := 7.0
var _bulb_mats: Array[StandardMaterial3D] = []
var _star_light: OmniLight3D
var _music: AudioStreamPlayer
var _terrain: Node3D  # Terrain3D when the addon is loaded
var _hills := FastNoiseLite.new()
var _drifts := FastNoiseLite.new()
var _tracks: Array = []
var _now_playing: Label
var _track_idx := -1

# Orbit camera
var _cam: Camera3D
var _yaw := 0.6
var _pitch := -0.22
var _dist := 5.2
var _dragging := false
var _idle := 0.0


func _ready() -> void:
	_rng.seed = 2026
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 2.0
	_build_environment()
	await _build_ground()
	_build_fire_pit()
	_build_flames()
	_build_particles()
	_build_christmas_tree(Vector3(-3.6, 0.0, -2.6))
	_build_forest()
	_build_snowman(Vector3(3.4, 0.0, -2.2))
	_build_candy_canes()
	_build_camera()
	_build_audio()
	_build_hud()


# ------------------------------------------------------------------ world
func _build_environment() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.35, 0.55)
	env.ambient_light_energy = 0.12
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_strength = 1.1
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.85
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = Color(0.015, 0.02, 0.045)
	env.fog_density = 0.018
	env.fog_sky_affect = 0.2

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.light_energy = 0.1
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-38.0, 150.0, 0.0)
	add_child(moon)


func _build_ground() -> void:
	# Same height field either way: a flat clearing for the camp, snowy hills around it.
	_hills.seed = 11
	_hills.frequency = 0.012
	_hills.fractal_octaves = 5
	_drifts.seed = 5
	_drifts.frequency = 0.08
	# Terrain3D (addons/terrain_3d) on desktop. The web build leaves the addon out
	# (its web support is experimental), so fall back to a mesh with a snow/rock shader.
	if ClassDB.class_exists("Terrain3D") and not OS.has_feature("web"):
		await _build_terrain3d()
	else:
		_build_mesh_terrain()


func _height_at(wx: float, wz: float) -> float:
	var r := sqrt(wx * wx + wz * wz)
	# Clearing stays flat; hills and ridges rise beyond ~14 m.
	var h := smoothstep(14.0, 60.0, r) * (_hills.get_noise_2d(wx, wz) * 0.5 + 0.55) * 34.0
	h += smoothstep(4.0, 9.0, r) * _drifts.get_noise_2d(wx, wz) * 0.35
	return h


func _build_terrain3d() -> void:
	# Untyped on purpose: this script must still parse where Terrain3D isn't loaded.
	var snow_gr := Gradient.new()
	snow_gr.set_color(0, Color(0.7, 0.75, 0.86))
	snow_gr.set_color(1, Color(0.9, 0.93, 1.0))
	var snow_ta = await _terrain_texture("Snow", snow_gr, 0.03, 0.85)
	snow_ta.uv_scale = 0.15
	snow_ta.detiling_rotation = 0.2
	var rock_gr := Gradient.new()
	rock_gr.set_color(0, Color(0.12, 0.12, 0.13))
	rock_gr.set_color(1, Color(0.3, 0.29, 0.28))
	var rock_ta = await _terrain_texture("Rock", rock_gr, 0.012, 0.9)
	rock_ta.uv_scale = 0.08

	_terrain = ClassDB.instantiate("Terrain3D")
	_terrain.name = "Terrain3D"
	add_child(_terrain)
	_terrain.material.world_background = 0  # Terrain3DMaterial.NONE
	_terrain.material.auto_shader = true
	_terrain.material.set_shader_param("auto_slope", 2.0)
	# auto_blend is 1 on flat ground -> overlay texture (snow) there; base (rock) on steep slopes.
	_terrain.material.set_shader_param("auto_base_texture", 1)
	_terrain.material.set_shader_param("auto_overlay_texture", 0)
	_terrain.material.set_shader_param("auto_height_reduction", 0.0)
	_terrain.material.set_shader_param("blend_sharpness", 0.9)
	_terrain.assets = ClassDB.instantiate("Terrain3DAssets")
	_terrain.assets.set_texture(0, snow_ta)
	_terrain.assets.set_texture(1, rock_ta)

	var size := 512
	var half := size / 2
	var img := Image.create_empty(size, size, false, Image.FORMAT_RF)
	for x in size:
		for z in size:
			img.set_pixel(x, z, Color(_height_at(float(x - half), float(z - half)), 0.0, 0.0, 1.0))
	_terrain.region_size = 256
	_terrain.data.import_images([img, null, null], Vector3(-half, 0, -half), 0.0, 1.0)


func _build_mesh_terrain() -> void:
	# Grid that is dense near the camp and coarser toward the hills.
	var n := 160
	var extent := 220.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coords := PackedFloat32Array()
	for i in n + 1:
		var u := float(i) / n * 2.0 - 1.0
		coords.append(signf(u) * pow(absf(u), 1.8) * extent)
	for i in n + 1:
		for j in n + 1:
			var x := coords[i]
			var z := coords[j]
			st.set_uv(Vector2(x, z) * 0.25)
			st.add_vertex(Vector3(x, _height_at(x, z), z))
	for i in n:
		for j in n:
			var a := i * (n + 1) + j
			var b := a + n + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(a + 1)
			st.add_index(b)
			st.add_index(b + 1)
			st.add_index(a + 1)
	st.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	var mi := _mesh_instance(st.commit(), mat)
	add_child(mi)


func _terrain_texture(asset_name: String, gradient: Gradient, freq: float, roughness: float) -> Resource:
	var fnl := FastNoiseLite.new()
	fnl.frequency = freq
	var alb := NoiseTexture2D.new()
	alb.width = 512
	alb.height = 512
	alb.seamless = true
	alb.noise = fnl
	alb.color_ramp = gradient
	await alb.changed
	var alb_img := alb.get_image()
	for x in alb_img.get_width():
		for y in alb_img.get_height():
			var c := alb_img.get_pixel(x, y)
			c.a = c.v  # height in alpha, used for blending
			alb_img.set_pixel(x, y, c)
	alb_img.generate_mipmaps()

	var nrm := NoiseTexture2D.new()
	nrm.width = 512
	nrm.height = 512
	nrm.seamless = true
	nrm.as_normal_map = true
	nrm.bump_strength = 6.0
	nrm.noise = fnl
	await nrm.changed
	var nrm_img := nrm.get_image()
	nrm_img.convert(Image.FORMAT_RGBA8)
	for x in nrm_img.get_width():
		for y in nrm_img.get_height():
			var c := nrm_img.get_pixel(x, y)
			c.a = roughness
			nrm_img.set_pixel(x, y, c)
	nrm_img.generate_mipmaps()

	var ta = ClassDB.instantiate("Terrain3DTextureAsset")
	ta.name = asset_name
	ta.albedo_texture = ImageTexture.create_from_image(alb_img)
	ta.normal_texture = ImageTexture.create_from_image(nrm_img)
	return ta


func _ground(pos: Vector3) -> float:
	if _terrain == null:
		return _height_at(pos.x, pos.z)
	var h: float = _terrain.data.get_height(pos)
	return 0.0 if is_nan(h) else h


func _build_fire_pit() -> void:
	# Ash bed
	var ash_mat := StandardMaterial3D.new()
	ash_mat.albedo_color = Color(0.08, 0.07, 0.065)
	ash_mat.roughness = 1.0
	var ash := CylinderMesh.new()
	ash.top_radius = 0.95
	ash.bottom_radius = 1.0
	ash.height = 0.04
	_add_mesh(ash, ash_mat, FIRE_CENTER + Vector3(0, 0.02, 0))

	# Ring of stones
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.32, 0.31, 0.3)
	stone_mat.roughness = 0.95
	var stones := 13
	for i in stones:
		var a := TAU * i / stones + _rng.randf_range(-0.08, 0.08)
		var s := SphereMesh.new()
		s.radius = _rng.randf_range(0.17, 0.24)
		s.height = s.radius * 1.4
		var mi := _add_mesh(s, stone_mat, FIRE_CENTER + Vector3(cos(a), 0.08, sin(a)) * Vector3(1.15, 1, 1.15))
		mi.rotation = Vector3(_rng.randf() * 0.5, _rng.randf() * TAU, _rng.randf() * 0.5)
		mi.scale = Vector3(1.2, 0.8, 1.0)

	# Logs: charcoal with breathing ember cracks (shaders/ember_log.gdshader).
	var log_mat := ShaderMaterial.new()
	log_mat.shader = EMBER_SHADER
	log_mat.set_shader_parameter("fire_center", FIRE_CENTER + Vector3(0, 0.4, 0))

	var log_count := 6
	for i in log_count:
		var a := TAU * i / log_count + 0.3
		var c := CylinderMesh.new()
		c.top_radius = 0.09
		c.bottom_radius = 0.11
		c.height = 1.5
		var mi := _add_mesh(c, log_mat, FIRE_CENTER)
		# Lean each log inward to form a teepee.
		var outward := Vector3(cos(a), 0, sin(a))
		var base := FIRE_CENTER + outward * 0.62 + Vector3(0, 0.08, 0)
		var top := FIRE_CENTER + Vector3(0, 0.75, 0) + outward * 0.05
		var dir := (top - base).normalized()
		mi.position = (base + top) * 0.5
		mi.basis = Basis(Quaternion(Vector3.UP, dir))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 2  # the fire light skips logs: they read as charcoal with ember cracks

	# Two crossed logs lying at the base.
	for i in 2:
		var c := CylinderMesh.new()
		c.top_radius = 0.12
		c.bottom_radius = 0.12
		c.height = 1.6
		var mi := _add_mesh(c, log_mat, FIRE_CENTER + Vector3(0, 0.13 + i * 0.12, 0))
		mi.rotation = Vector3(0, i * 1.3 + 0.4, PI / 2)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 2

	# Fire light, flickered in _process.
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.52, 0.18)
	_fire_light.light_energy = _fire_light_base
	_fire_light.omni_range = 18.0
	_fire_light.omni_attenuation = 1.8
	_fire_light.shadow_enabled = true
	_fire_light.light_cull_mask = 0xFFFFF & ~2
	_fire_light.position = FIRE_CENTER + Vector3(0, 1.4, 0)
	add_child(_fire_light)


func _build_flames() -> void:
	# Several overlapping flame volumes read as one living fire.
	var specs := [
		# offset, scale, seed, width, speed
		[Vector3(0.0, 0.0, 0.0), Vector3(1.3, 2.7, 1.3), 0.0, 0.42, 1.0],
		[Vector3(0.22, -0.2, 0.1), Vector3(0.8, 1.6, 0.8), 3.1, 0.40, 1.25],
		[Vector3(-0.2, -0.25, -0.12), Vector3(0.75, 1.45, 0.75), 7.7, 0.40, 1.15],
		[Vector3(0.05, -0.3, -0.25), Vector3(0.6, 1.2, 0.6), 11.3, 0.38, 1.4],
	]
	for s in specs:
		var mat := ShaderMaterial.new()
		mat.shader = FLAME_SHADER
		mat.set_shader_parameter("seed", s[2])
		mat.set_shader_parameter("width", s[3])
		mat.set_shader_parameter("speed", s[4])
		var box := BoxMesh.new()
		box.size = Vector3.ONE
		var scl: Vector3 = s[1]
		var mi := _add_mesh(box, mat, FIRE_CENTER + Vector3(0, 0.25 + scl.y * 0.5, 0) + s[0])
		mi.scale = scl
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_particles() -> void:
	var soft := _soft_dot_texture()

	# Embers / sparks rising from the fire.
	var embers := GPUParticles3D.new()
	embers.amount = 90
	embers.lifetime = 2.8
	embers.preprocess = 3.0
	embers.local_coords = false
	embers.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 10, 8))
	var em := ParticleProcessMaterial.new()
	em.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	em.emission_sphere_radius = 0.35
	em.direction = Vector3.UP
	em.spread = 22.0
	em.initial_velocity_min = 1.2
	em.initial_velocity_max = 2.8
	em.gravity = Vector3(0, 0.4, 0)
	em.damping_min = 0.4
	em.damping_max = 1.0
	em.turbulence_enabled = true
	em.turbulence_noise_strength = 1.6
	em.turbulence_noise_scale = 1.6
	em.turbulence_noise_speed = Vector3(0, 0.6, 0)
	em.scale_min = 0.5
	em.scale_max = 1.3
	em.color_ramp = _gradient_tex([
		[0.0, Color(1.0, 0.9, 0.55, 1.0)],
		[0.4, Color(1.0, 0.45, 0.08, 1.0)],
		[1.0, Color(0.6, 0.08, 0.0, 0.0)],
	])
	embers.process_material = em
	embers.draw_pass_1 = _billboard_quad(0.045, soft, true)
	embers.position = FIRE_CENTER + Vector3(0, 0.6, 0)
	add_child(embers)

	# Soft smoke column, lit by the fire from below.
	var smoke := GPUParticles3D.new()
	smoke.amount = 40
	smoke.lifetime = 6.0
	smoke.preprocess = 6.0
	smoke.local_coords = false
	smoke.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	smoke.visibility_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 14, 12))
	var sm := ParticleProcessMaterial.new()
	sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sm.emission_sphere_radius = 0.3
	sm.direction = Vector3.UP
	sm.spread = 10.0
	sm.initial_velocity_min = 0.6
	sm.initial_velocity_max = 1.0
	sm.gravity = Vector3(0.15, 0.1, 0.0)
	sm.turbulence_enabled = true
	sm.turbulence_noise_strength = 0.6
	sm.turbulence_noise_scale = 3.0
	sm.angle_min = 0.0
	sm.angle_max = 360.0
	sm.angular_velocity_min = -20.0
	sm.angular_velocity_max = 20.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.4))
	sc.add_point(Vector2(1, 2.4))
	var sct := CurveTexture.new()
	sct.curve = sc
	sm.scale_curve = sct
	sm.color_ramp = _gradient_tex([
		[0.0, Color(0.35, 0.33, 0.32, 0.0)],
		[0.2, Color(0.35, 0.33, 0.32, 0.16)],
		[1.0, Color(0.25, 0.25, 0.28, 0.0)],
	])
	smoke.process_material = sm
	smoke.draw_pass_1 = _billboard_quad(1.0, soft, false)
	smoke.position = FIRE_CENTER + Vector3(0, 2.2, 0)
	add_child(smoke)

	# Falling snow over the whole clearing.
	var snow := GPUParticles3D.new()
	snow.amount = 3000
	snow.lifetime = 14.0
	snow.preprocess = 14.0
	snow.local_coords = false
	snow.visibility_aabb = AABB(Vector3(-25, -14, -25), Vector3(50, 18, 50))
	var sn := ParticleProcessMaterial.new()
	sn.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sn.emission_box_extents = Vector3(20, 0.5, 20)
	sn.direction = Vector3.DOWN
	sn.spread = 15.0
	sn.initial_velocity_min = 0.4
	sn.initial_velocity_max = 0.8
	sn.gravity = Vector3(0.1, -0.35, 0.0)
	sn.turbulence_enabled = true
	sn.turbulence_noise_strength = 0.4
	sn.turbulence_noise_scale = 4.0
	sn.scale_min = 0.6
	sn.scale_max = 1.4
	snow.process_material = sn
	var flake := _billboard_quad(0.05, soft, false)
	var flake_mat: StandardMaterial3D = flake.material
	flake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake_mat.albedo_color = Color(0.9, 0.93, 1.0, 0.85)
	snow.draw_pass_1 = flake
	snow.position = Vector3(0, 12, 0)
	add_child(snow)


func _build_christmas_tree(at: Vector3) -> void:
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.22, 0.13, 0.07)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.12
	trunk.bottom_radius = 0.16
	trunk.height = 0.6
	_add_mesh(trunk, bark, at + Vector3(0, 0.3, 0))

	var needles := StandardMaterial3D.new()
	needles.albedo_color = Color(0.05, 0.22, 0.1)
	needles.roughness = 0.8
	var snowcap := StandardMaterial3D.new()
	snowcap.albedo_color = Color(0.8, 0.85, 0.95)

	var tiers := [[1.25, 1.3, 0.5], [1.0, 1.2, 1.15], [0.75, 1.05, 1.75], [0.48, 0.9, 2.3]]
	for t in tiers:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = t[0]
		cone.height = t[1]
		cone.radial_segments = 24
		_add_mesh(cone, needles, at + Vector3(0, t[2] + t[1] * 0.5, 0))
		# A thin rim of snow on each tier.
		var rim := CylinderMesh.new()
		rim.top_radius = t[0] * 0.55
		rim.bottom_radius = t[0] * 0.98
		rim.height = t[1] * 0.18
		rim.radial_segments = 24
		_add_mesh(rim, snowcap, at + Vector3(0, t[2] + t[1] * 0.45, 0)).scale = Vector3(1.02, 1, 1.02)

	# Fairy lights spiralling around the tree, in four blinking colour groups.
	var colors := [Color(1, 0.15, 0.1), Color(1, 0.75, 0.2), Color(0.2, 0.45, 1), Color(0.2, 1, 0.35)]
	for c in colors:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 3.0
		_bulb_mats.append(m)
	var bulb := SphereMesh.new()
	bulb.radius = 0.05
	bulb.height = 0.1
	var count := 70
	for i in count:
		var f := float(i) / count
		var y := 0.55 + f * 2.35
		var r := lerpf(1.2, 0.08, f) * 0.92
		var a := f * TAU * 6.5
		_add_mesh(bulb, _bulb_mats[i % 4], at + Vector3(cos(a) * r, y, sin(a) * r))

	# Ornaments (shiny baubles)
	for i in 14:
		var f := _rng.randf_range(0.05, 0.8)
		var y := 0.6 + f * 2.1
		var r := lerpf(1.15, 0.2, f) * 0.95
		var a := _rng.randf() * TAU
		var m := StandardMaterial3D.new()
		m.albedo_color = [Color(0.7, 0.05, 0.05), Color(0.8, 0.6, 0.1), Color(0.6, 0.6, 0.7)][i % 3]
		m.metallic = 0.9
		m.roughness = 0.15
		var s := SphereMesh.new()
		s.radius = 0.07
		s.height = 0.14
		_add_mesh(s, m, at + Vector3(cos(a) * r, y - 0.05, sin(a) * r))

	# Star on top with its own glow.
	var star_mat := StandardMaterial3D.new()
	star_mat.albedo_color = Color(1, 0.85, 0.3)
	star_mat.emission_enabled = true
	star_mat.emission = Color(1, 0.8, 0.3)
	star_mat.emission_energy_multiplier = 6.0
	for k in 2:
		var p := PrismMesh.new()
		p.size = Vector3(0.3, 0.26, 0.06)
		var mi := _add_mesh(p, star_mat, at + Vector3(0, 3.33 - k * 0.07, 0))
		mi.rotation = Vector3(0, 0, PI * k)
	_star_light = OmniLight3D.new()
	_star_light.light_color = Color(1, 0.8, 0.4)
	_star_light.light_energy = 0.8
	_star_light.omni_range = 3.0
	_star_light.position = at + Vector3(0, 3.3, 0)
	add_child(_star_light)

	# Presents
	var gift_colors := [Color(0.7, 0.05, 0.08), Color(0.1, 0.25, 0.6), Color(0.85, 0.75, 0.2)]
	var ribbon := StandardMaterial3D.new()
	ribbon.albedo_color = Color(0.95, 0.9, 0.8)
	for i in 3:
		var size := Vector3.ONE * _rng.randf_range(0.28, 0.42)
		var pos := at + Vector3(0.9 + i * 0.35 - 0.3, size.y * 0.5, 0.7 - i * 0.25)
		var gm := StandardMaterial3D.new()
		gm.albedo_color = gift_colors[i]
		var b := BoxMesh.new()
		b.size = size
		var g := _add_mesh(b, gm, pos)
		g.rotation.y = _rng.randf() * 1.2
		var rb := BoxMesh.new()
		rb.size = Vector3(size.x * 1.02, size.y * 1.02, 0.05)
		g.add_child(_mesh_instance(rb, ribbon))
		var rb2 := BoxMesh.new()
		rb2.size = Vector3(0.05, size.y * 1.02, size.z * 1.02)
		g.add_child(_mesh_instance(rb2, ribbon))


func _build_forest() -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.03, 0.1, 0.06)
	var snow := StandardMaterial3D.new()
	snow.albedo_color = Color(0.75, 0.8, 0.9)
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.15, 0.1, 0.06)
	for i in 220:
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(9.0, 90.0)
		var pos := Vector3(cos(a) * d, 0, sin(a) * d)
		pos.y = _ground(pos) - 0.2
		var h := _rng.randf_range(3.5, 7.5)
		var w := h * _rng.randf_range(0.26, 0.34)
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.1
		trunk.bottom_radius = 0.18
		trunk.height = h * 0.2
		_add_mesh(trunk, bark, pos + Vector3(0, h * 0.1, 0))
		for k in 3:
			var cone := CylinderMesh.new()
			var f := float(k) / 3.0
			cone.top_radius = 0.0
			cone.bottom_radius = w * (1.0 - f * 0.3)
			cone.height = h * 0.45
			cone.radial_segments = 10
			var y := h * 0.15 + f * h * 0.4 + cone.height * 0.5
			_add_mesh(cone, dark if k < 2 else snow, pos + Vector3(0, y, 0))


# ------------------------------------------------------------------ camera / audio / hud
func _build_camera() -> void:
	_cam = Camera3D.new()
	_cam.fov = 55.0
	add_child(_cam)
	_update_camera()


func _build_audio() -> void:
	_music = AudioStreamPlayer.new()
	_music.stream = MUSIC
	_music.volume_db = -5.0
	_music.finished.connect(_music.play)
	add_child(_music)
	_music.play()

	var crackle := AudioStreamPlayer3D.new()
	crackle.stream = CRACKLE
	crackle.volume_db = -4.0
	crackle.unit_size = 4.0
	crackle.position = FIRE_CENTER + Vector3(0, 0.5, 0)
	crackle.finished.connect(crackle.play)
	add_child(crackle)
	crackle.play()


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	var label := Label.new()
	label.text = "Drag: orbit   Wheel: zoom   M: music on/off   F: fullscreen"
	label.position = Vector2(16, 12)
	label.modulate = Color(1, 1, 1, 0.55)
	layer.add_child(label)

	# "Now playing" carol title, bottom-left; fades in on each new song.
	_now_playing = Label.new()
	_now_playing.add_theme_font_size_override("font_size", 26)
	_now_playing.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55))
	_now_playing.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	_now_playing.add_theme_constant_override("shadow_offset_x", 2)
	_now_playing.add_theme_constant_override("shadow_offset_y", 2)
	_now_playing.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_now_playing.position += Vector2(24, -56)
	layer.add_child(_now_playing)
	add_child(layer)

	if FileAccess.file_exists(TRACKS_PATH):
		_tracks = JSON.parse_string(FileAccess.get_file_as_string(TRACKS_PATH))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_dist = maxf(2.5, _dist * 0.92)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_dist = minf(16.0, _dist * 1.08)
		_idle = 0.0
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.006
		_pitch = clampf(_pitch - mm.relative.y * 0.004, -1.2, 0.05)
		_idle = 0.0
	elif event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key == KEY_M:
			_music.stream_paused = not _music.stream_paused
		elif key == KEY_F:
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif key == KEY_ESCAPE:
			get_tree().quit()


func _process(delta: float) -> void:
	if _cam == null:
		return
	_time += delta
	_idle += delta

	# Fire light flicker: layered noise for slow breathing + fast flutter.
	var slow := _noise.get_noise_1d(_time * 0.6)
	var fast := _noise.get_noise_1d(_time * 4.0 + 100.0)
	_fire_light.light_energy = _fire_light_base * (0.85 + slow * 0.25 + fast * 0.2)
	_fire_light.position = FIRE_CENTER + Vector3(fast * 0.08, 1.4 + slow * 0.1, slow * 0.08)

	# Fairy lights blink in turn; the star gently pulses.
	for i in _bulb_mats.size():
		var phase := _time * 1.3 + i * PI * 0.5
		_bulb_mats[i].emission_energy_multiplier = 0.6 + 3.0 * clampf(sin(phase) * 1.5 + 0.5, 0.0, 1.0)
	_star_light.light_energy = 0.7 + 0.25 * sin(_time * 2.0)
	_update_now_playing()

	# Slow auto-orbit when the user isn't interacting.
	if _idle > 4.0:
		_yaw += delta * 0.06
	_update_camera()


func _update_camera() -> void:
	var target := FIRE_CENTER + Vector3(0, 0.9, 0)
	var offset := Vector3(0, 0, _dist).rotated(Vector3.RIGHT, _pitch).rotated(Vector3.UP, _yaw)
	_cam.position = target + offset
	_cam.look_at(target, Vector3.UP)


# ------------------------------------------------------------------ helpers
func _mesh_instance(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	return mi


func _add_mesh(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := _mesh_instance(mesh, mat)
	mi.position = pos
	add_child(mi)
	return mi


func _soft_dot_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


func _gradient_tex(stops: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array()
	g.colors = PackedColorArray()
	for s in stops:
		g.add_point(s[0], s[1])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


func _billboard_quad(size: float, tex: Texture2D, additive: bool) -> QuadMesh:
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = m
	return q


func _build_snowman(at: Vector3) -> void:
	var snow := StandardMaterial3D.new()
	snow.albedo_color = Color(0.92, 0.94, 1.0)
	snow.roughness = 0.9
	var y := 0.0
	for r in [0.55, 0.4, 0.28]:
		var s := SphereMesh.new()
		s.radius = r
		s.height = r * 2.0
		y += r
		_add_mesh(s, snow, at + Vector3(0, y, 0))
		y += r * 0.8
	var head := at + Vector3(0, y - 0.28 * 0.8, 0)
	var face := Vector3(-0.6, 0, 0.8).normalized()  # looks toward the fire
	var side := face.cross(Vector3.UP)
	# Coal eyes and buttons
	var coal := StandardMaterial3D.new()
	coal.albedo_color = Color(0.03, 0.03, 0.03)
	var dot := SphereMesh.new()
	dot.radius = 0.035
	dot.height = 0.07
	for k in [-1, 1]:
		_add_mesh(dot, coal, head + face * 0.25 + side * 0.09 * k + Vector3(0, 0.07, 0))
	for k in 3:
		_add_mesh(dot, coal, at + Vector3(0, 0.75 + k * 0.17, 0) + face * (0.38 - absf(k - 1) * 0.02))
	# Carrot nose
	var carrot := StandardMaterial3D.new()
	carrot.albedo_color = Color(1.0, 0.45, 0.05)
	var nose := CylinderMesh.new()
	nose.top_radius = 0.0
	nose.bottom_radius = 0.04
	nose.height = 0.25
	var n := _add_mesh(nose, carrot, head + face * 0.34)
	n.basis = Basis(Quaternion(Vector3.UP, face))
	# Top hat
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.05, 0.05, 0.06)
	var brim := CylinderMesh.new()
	brim.top_radius = 0.3
	brim.bottom_radius = 0.3
	brim.height = 0.03
	_add_mesh(brim, black, head + Vector3(0, 0.22, 0))
	var crown := CylinderMesh.new()
	crown.top_radius = 0.19
	crown.bottom_radius = 0.19
	crown.height = 0.3
	_add_mesh(crown, black, head + Vector3(0, 0.38, 0))
	# Red scarf
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.75, 0.05, 0.06)
	var scarf := TorusMesh.new()
	scarf.inner_radius = 0.24
	scarf.outer_radius = 0.33
	_add_mesh(scarf, red, at + Vector3(0, 1.32, 0))
	# Stick arms
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.2, 0.12, 0.06)
	for k in [-1, 1]:
		var arm := CylinderMesh.new()
		arm.top_radius = 0.015
		arm.bottom_radius = 0.025
		arm.height = 0.7
		var dir: Vector3 = (side * float(k) + Vector3(0, 0.6, 0)).normalized()
		var mi := _add_mesh(arm, wood, at + Vector3(0, 1.05, 0) + dir * 0.6)
		mi.basis = Basis(Quaternion(Vector3.UP, dir))


func _build_candy_canes() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = CANDY_SHADER
	var count := 10
	for i in count:
		var a := TAU * (i + 0.5) / count
		var pos := Vector3(cos(a), 0, sin(a)) * 6.5
		pos.y = _ground(pos)
		var cane := Node3D.new()
		cane.position = pos
		cane.rotation.y = -a + PI * 0.5
		add_child(cane)
		var stick := CylinderMesh.new()
		stick.top_radius = 0.05
		stick.bottom_radius = 0.05
		stick.height = 1.1
		var s := _mesh_instance(stick, mat)
		s.position = Vector3(0, 0.55, 0)
		cane.add_child(s)
		# The hook: short segments along a half circle, ending in a rounded tip.
		var seg := CylinderMesh.new()
		seg.top_radius = 0.05
		seg.bottom_radius = 0.05
		seg.height = 0.1
		var r := 0.16
		var n := 8
		for k in n:
			var t0 := PI * k / n
			var t1 := PI * (k + 1) / n
			var p0 := Vector3(r - r * cos(t0), 1.1 + r * sin(t0), 0)
			var p1 := Vector3(r - r * cos(t1), 1.1 + r * sin(t1), 0)
			var piece := _mesh_instance(seg, mat)
			piece.position = (p0 + p1) * 0.5
			piece.basis = Basis(Quaternion(Vector3.UP, (p1 - p0).normalized()))
			cane.add_child(piece)
		var tip := SphereMesh.new()
		tip.radius = 0.05
		tip.height = 0.1
		var tip_mi := _mesh_instance(tip, mat)
		tip_mi.position = Vector3(r * 2.0, 1.1, 0)
		cane.add_child(tip_mi)


func _update_now_playing() -> void:
	if _tracks.is_empty() or _music == null:
		return
	var pos := _music.get_playback_position()
	var idx := 0
	for i in _tracks.size():
		if pos >= float(_tracks[i]["start"]) - 0.2:
			idx = i
	if idx != _track_idx:
		_track_idx = idx
		_now_playing.text = "\u266A  " + str(_tracks[idx]["title"])
		_now_playing.modulate.a = 0.0
		create_tween().tween_property(_now_playing, "modulate:a", 0.9, 1.5)
