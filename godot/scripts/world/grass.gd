class_name Grass
extends MultiMeshInstance3D
## Dense, wind-animated GPU grass that follows the player. A single MultiMesh of
## shader-displaced blades lives in a square patch that recentres around the
## follow target: every blade keeps its world position and wraps to the far edge
## when it leaves the patch. Terrain height and grass density come from the
## World's baked height/biome grids via an RG half-float texture, so the blades
## and the ground always agree.

const PATCH := 110.0              ## patch edge length in world units
const BLADE_SEGMENTS := 5         ## vertical segments per blade (plus apex)
const BASE_WIDTH := 0.12          ## blade width at the ground
const EDGE_FADE_START := 40.0     ## distance where blades start shrinking
const EDGE_FADE_END := 55.0       ## distance where blades are fully gone
const PLAYER_PUSH_RADIUS := 1.6
const SEED := 0x6a55

const SHADER_CODE := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;

uniform vec2 center;
uniform vec3 player_pos;
uniform float patch;
uniform float half_size;
uniform float grid_step;
uniform float grid_size;
uniform sampler2D height_map : filter_linear, repeat_disable;
// Axis-aligned ground rectangles with no grass (fields, floors): x0, z0, x1, z1.
uniform vec4 clear_rects[64];
uniform int clear_count = 0;

uniform vec3 base_color : source_color;
uniform vec3 tip_color : source_color;
uniform vec3 pal_a_low : source_color;
uniform vec3 pal_a_high : source_color;
uniform vec3 pal_b_low : source_color;
uniform vec3 pal_b_high : source_color;

varying float v_t;
varying float v_rand;
varying float v_variation;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	// Keep blades at fixed world positions while the patch follows the player.
	// A blade that leaves the patch wraps to the opposite edge.
	vec2 offset = MODEL_MATRIX[3].xz;
	vec2 world = center + mod(offset - center + patch * 0.5, patch) - patch * 0.5;

	vec2 hm_uv = ((world + vec2(half_size)) / grid_step + 0.5) / grid_size;
	vec4 hm = textureLod(height_map, hm_uv, 0.0);
	float ground_y = hm.r;
	float density = hm.g;

	float rand01 = INSTANCE_CUSTOM.x;
	float blade_height = INSTANCE_CUSTOM.y;
	float yaw = INSTANCE_CUSTOM.z;

	float edge_fade = 1.0 - smoothstep(40.0, 55.0, distance(world, center));
	float alive = step(rand01, density) * step(0.0001, edge_fade);
	for (int i = 0; i < clear_count; i++) {
		vec4 r = clear_rects[i];
		if (world.x > r.x && world.x < r.z && world.y > r.y && world.y < r.w) {
			alive = 0.0;
		}
	}

	// Interactive push: blades bend away from the player and squash down.
	vec2 to_blade = world - player_pos.xz;
	float player_dist = length(to_blade);
	vec2 push_dir = player_dist > 0.0001 ? to_blade / player_dist : vec2(0.0, 1.0);
	float push = 1.0 - smoothstep(0.0, 1.6, player_dist);
	push *= push;

	float c = cos(yaw);
	float s = sin(yaw);
	vec2 local_xz = vec2(c * VERTEX.x + s * VERTEX.z, -s * VERTEX.x + c * VERTEX.z);
	NORMAL = normalize(vec3(-s * 0.9, 0.45, c * 0.9));

	float t = UV.y;
	float blade_h = blade_height * density * edge_fade;

	// Wind: a low rolling wave plus a faster flutter, mostly blowing +x.
	float phase = TIME * 1.7 + world.x * 0.15 + world.y * 0.1;
	float gust = sin(phase) * 0.25 + sin(phase * 2.3 + rand01 * 6.2831) * 0.08;
	gust *= 0.75 + rand01 * 0.6;
	vec2 wind_dir = normalize(vec2(1.0, 0.35));
	vec2 sway = wind_dir * gust * (t * t) * blade_h;

	// Player push and squash, weighted toward the tip so the root stays planted.
	sway += push_dir * push * (t * t) * blade_h * 1.1;
	float squash = 1.0 - push * 0.55 * t;

	vec3 wp;
	wp.x = world.x + local_xz.x + sway.x;
	wp.z = world.y + local_xz.y + sway.y;
	wp.y = ground_y + 0.02 + t * blade_h * squash;

	// Collapsed blades become zero-area triangles at the ground point.
	vec3 hidden = vec3(world.x, ground_y, world.y);
	wp = mix(hidden, wp, alive);

	// The instance transform is a pure translation, so subtract its origin to
	// express the world position in model space.
	VERTEX = wp - MODEL_MATRIX[3].xyz;

	v_t = t;
	v_rand = rand01;
	v_variation = clamp(
		0.5 + 0.32 * sin(world.x * 0.021 + world.y * 0.017)
			+ 0.18 * hash11(rand01 * 91.7 + world.x * 0.37),
		0.0, 1.0
	);
}

void fragment() {
	float t = clamp(v_t, 0.0, 1.0);
	float sel = smoothstep(0.2, 0.85, v_variation);

	// Two palettes blended by the large-scale variation, each with its own
	// dark base and bright tip.
	vec3 low = mix(pal_a_low, pal_b_low, sel);
	vec3 high = mix(pal_a_high, pal_b_high, sel);
	vec3 col = mix(low, high, smoothstep(0.05, 0.95, pow(t, 0.8)));

	// Rooted shadow at the base, sun-kissed tip.
	col = mix(base_color, col, smoothstep(0.0, 0.3, t));
	col = mix(col, tip_color, smoothstep(0.55, 1.0, t) * (0.3 + 0.25 * v_rand));

	// Godot lights and tonemaps the albedo (three.js used a custom unlit
	// shader), so pull it toward the terrain greens to avoid a neon look.
	ALBEDO = mix(col, col * vec3(0.78, 0.82, 0.62), 0.45);
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
	BACKLIGHT = tip_color * 0.12 * t;
}
"""

## Blade count for a draw-distance setting (350 = low, 700 = high).
static func count_for(draw_distance: float) -> int:
	return 50000 if draw_distance < 500.0 else 110000


var _material: ShaderMaterial = null
var _blade_mesh: ArrayMesh = null
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_apply_static_settings()


## Builds the grass field for `world` with `blade_count` instances.
func setup(world: World, blade_count: int = 100000) -> void:
	_apply_static_settings()
	position = Vector3.ZERO

	var shader := Shader.new()
	shader.code = SHADER_CODE

	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("center", Vector2.ZERO)
	_material.set_shader_parameter("player_pos", Vector3(0.0, -1000.0, 0.0))
	_material.set_shader_parameter("patch", PATCH)
	_material.set_shader_parameter("half_size", world.half)
	_material.set_shader_parameter("grid_step", world.step)
	_material.set_shader_parameter("grid_size", float(world.size))
	_material.set_shader_parameter("height_map", _build_height_map(world))
	_material.set_shader_parameter("base_color", Color("#2f6d22"))
	_material.set_shader_parameter("tip_color", Color("#b6e86a"))
	_material.set_shader_parameter("pal_a_low", Color("#5aa63a"))
	_material.set_shader_parameter("pal_a_high", Color("#c9ee7a"))
	_material.set_shader_parameter("pal_b_low", Color("#3f8f2e"))
	_material.set_shader_parameter("pal_b_high", Color("#9fdc5a"))
	material_override = _material

	if _blade_mesh == null:
		_blade_mesh = _make_blade_mesh()
	set_blade_count(blade_count)


## Rebuilds the MultiMesh with a new instance count, re-seeding the blade layout.
func set_blade_count(count: int) -> void:
	if _blade_mesh == null:
		_blade_mesh = _make_blade_mesh()

	var total: int = maxi(count, 0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _blade_mesh
	mm.instance_count = total

	# One buffer write instead of 2 x count setter calls (slow in web builds).
	# Layout per instance: 12 floats of row-major 3x4 transform + 4 custom.
	_rng.seed = SEED
	var patch_half: float = PATCH * 0.5
	var buf := PackedFloat32Array()
	buf.resize(total * 16)
	for k in total:
		var o: int = k * 16
		buf[o] = 1.0
		buf[o + 3] = _rng.randf_range(-patch_half, patch_half)
		buf[o + 5] = 1.0
		buf[o + 10] = 1.0
		buf[o + 11] = _rng.randf_range(-patch_half, patch_half)
		buf[o + 12] = _rng.randf()
		buf[o + 13] = _rng.randf_range(0.35, 0.8)
		buf[o + 14] = _rng.randf_range(0.0, TAU)
	if total > 0:
		mm.buffer = buf

	multimesh = mm


func _process(_delta: float) -> void:
	if _material == null:
		return

	var target: Node3D = null
	if Game.player != null and is_instance_valid(Game.player):
		target = Game.player
	else:
		var camera: Camera3D = get_viewport().get_camera_3d()
		if camera != null:
			target = camera

	if target != null:
		var p: Vector3 = target.global_position
		_material.set_shader_parameter("center", Vector2(roundf(p.x), roundf(p.z)))

	if Game.player != null and is_instance_valid(Game.player):
		_material.set_shader_parameter("player_pos", Game.player.global_position)
	else:
		_material.set_shader_parameter("player_pos", Vector3(0.0, -1000.0, 0.0))


## Ground rectangles (Rect2 in x/z) where no grass grows: tilled fields etc.
## At most MAX_CLEAR are used; called by views when the sim's areas change.
const MAX_CLEAR := 64

## Each caller (fields, buildings, ...) owns its own list; they are merged.
var _clear_sources: Dictionary = {}

func set_clear_rects(rects: Array, source := "fields") -> void:
	if _material == null:
		return
	_clear_sources[source] = rects.duplicate()
	var all: Array = []
	for key in _clear_sources:
		all.append_array(_clear_sources[key])
	var packed: Array[Vector4] = []
	for r in all:
		if packed.size() >= MAX_CLEAR:
			break
		var rect: Rect2 = r
		packed.append(Vector4(rect.position.x, rect.position.y, rect.end.x, rect.end.y))
	var count := packed.size()
	while packed.size() < MAX_CLEAR:
		packed.append(Vector4.ZERO)
	_material.set_shader_parameter("clear_rects", packed)
	_material.set_shader_parameter("clear_count", count)


func _apply_static_settings() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-2000.0, -200.0, -2000.0), Vector3(4000.0, 600.0, 4000.0))


## Blade geometry: five quad segments and a zero-width apex, gently curved in
## +z. UV.y runs 0 (root) to 1 (tip).
func _make_blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in BLADE_SEGMENTS:
		var t: float = float(i) / float(BLADE_SEGMENTS)
		var half_w: float = 0.5 * BASE_WIDTH * pow(1.0 - t, 0.7)
		var z: float = 0.2 * t * t

		st.set_normal(Vector3(0.0, 0.0, 1.0))
		st.set_uv(Vector2(0.0, t))
		st.add_vertex(Vector3(-half_w, t, z))
		st.set_normal(Vector3(0.0, 0.0, 1.0))
		st.set_uv(Vector2(1.0, t))
		st.add_vertex(Vector3(half_w, t, z))

	st.set_normal(Vector3(0.0, 0.0, 1.0))
	st.set_uv(Vector2(0.5, 1.0))
	st.add_vertex(Vector3(0.0, 1.0, 0.2))

	for i in BLADE_SEGMENTS - 1:
		var a: int = i * 2
		var b: int = a + 1
		var c: int = a + 2
		var d: int = a + 3
		st.add_index(a)
		st.add_index(b)
		st.add_index(c)
		st.add_index(b)
		st.add_index(d)
		st.add_index(c)

	var apex: int = BLADE_SEGMENTS * 2
	st.add_index(apex - 2)
	st.add_index(apex - 1)
	st.add_index(apex)

	return st.commit()


## Bakes the terrain height and grass density into an RG half-float texture.
## R = height, G = density (1.0 grass, 0.7 forest, 0.0 otherwise) and 0.0
## density below the shoreline cut-off.
func _build_height_map(world: World) -> ImageTexture:
	var s: int = world.size
	var heights: PackedFloat32Array = world.heights
	var biomes: PackedByteArray = world.biome_data
	var water_cut: float = world.water_level + 1.2

	var data := PackedByteArray()
	data.resize(s * s * 4)

	for j in s:
		for i in s:
			var idx: int = j * s + i
			var off: int = idx * 4
			var h: float = heights[idx]
			var density: float = 0.0

			if h >= water_cut:
				var biome: int = biomes[idx]
				if biome == 2:
					density = 1.0
				elif biome == 3:
					density = 0.7

			data.encode_half(off, h)
			data.encode_half(off + 2, density)

	var image: Image = Image.create_from_data(s, s, false, Image.FORMAT_RGH, data)
	return ImageTexture.create_from_image(image)
