class_name Look
## Materials and simple shapes. Everything on screen is built from here, out of the colours of the current theme.

const STYLES: Array[String] = ["planks", "plaster", "stone", "shingles", "grass", "cobble", "tiles", "panels", "concrete", "asphalt", "windows"]
const SURFACE := preload("res://shaders/surface.gdshader")
const FLAME := preload("res://shaders/flame.gdshader")

static var theme := {}
static var _cache := {}
static var _noise: Texture2D
static var _paint: StandardMaterial3D


static func use(new_theme: Dictionary) -> void:
	theme = new_theme
	_cache.clear()


## Gives everything back before the program stops: Godot complains about what static variables still hold.
static func forget() -> void:
	theme = {}
	_cache.clear()
	_noise = null
	_paint = null


static func noise() -> Texture2D:
	if _noise == null:
		var source := FastNoiseLite.new()
		source.seed = 7
		source.frequency = 0.012
		source.fractal_octaves = 5
		var image := source.get_seamless_image(512, 512)
		image.generate_mipmaps()
		_noise = ImageTexture.create_from_image(image)
	return _noise


static func color(key: String) -> Color:
	return Color(str(theme.get(key, "#ff00ff")))


## The main colour of a surface, for the objects that are too small for its pattern.
static func color_of(surface_key: String) -> Color:
	return Color(str((theme.get(surface_key, {}) as Dictionary).get("color", "#888888")))


## One colour of a list, always the same for the same number.
static func pick(key: String, number: int) -> Color:
	var list: Array = theme.get(key, [])
	return Color(str(list[absi(number) % list.size()])) if not list.is_empty() else Color.WHITE


## A large surface of the theme: "floor", "wall", "roof"...
static func surface(key: String, turned := false) -> Material:
	var id := "%s/%s" % [key, turned]
	if not _cache.has(id):
		var s: Dictionary = theme.get(key, {})
		_cache[id] = patterned(s.get("style", "plaster"), Color(str(s.get("color", "#888888"))), Color(str(s.get("color2", "#444444"))), s.get("rough", 0.8), turned)
	return _cache[id]


static func patterned(style: String, a: Color, b: Color, rough: float, turned := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SURFACE
	m.set_shader_parameter("style", maxi(0, STYLES.find(style)))
	m.set_shader_parameter("color", a)
	m.set_shader_parameter("color2", b)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("turned", turned)
	m.set_shader_parameter("noise", noise())
	return m


static func flat(c: Color, rough := 0.8, metal := 0.0) -> Material:
	var id := "flat/%s/%s/%s" % [c.to_html(), rough, metal]
	if not _cache.has(id):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic = metal
		if c.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_cache[id] = m
	return _cache[id]


static func metal(rough := 0.35) -> Material:
	return flat(color("metal"), rough, 0.85)


static func glowing(c: Color, energy := 2.0) -> Material:
	var id := "glow/%s/%s" % [c.to_html(), energy]
	if not _cache.has(id):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy
		m.roughness = 0.6
		_cache[id] = m
	return _cache[id]


# ---- Shapes -----------------------------------------------------------------------------------------------------

static func add(parent: Node3D, mesh: Mesh, at: Vector3, material: Material, turn := Vector3.ZERO, stretch := Vector3.ONE) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.rotation_degrees = turn
	node.scale = stretch
	parent.add_child(node)
	return node


static func box(parent: Node3D, size: Vector3, at: Vector3, material: Material, turn := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return add(parent, mesh, at, material, turn)


## A cylinder, or a cone when both radii differ.
static func tube(parent: Node3D, bottom: float, top: float, height: float, at: Vector3, material: Material, turn := Vector3.ZERO, sides := 16) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return add(parent, mesh, at, material, turn)


static func ball(parent: Node3D, radius: float, at: Vector3, material: Material, stretch := Vector3.ONE, half := false) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius if half else radius * 2.0
	mesh.is_hemisphere = half
	mesh.radial_segments = 20
	mesh.rings = 10
	return add(parent, mesh, at, material, Vector3.ZERO, stretch)


static func pill(parent: Node3D, radius: float, height: float, at: Vector3, material: Material, turn := Vector3.ZERO, stretch := Vector3.ONE) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = maxf(height, radius * 2.0)
	mesh.radial_segments = 14
	mesh.rings = 5
	return add(parent, mesh, at, material, turn, stretch)


static func ring(parent: Node3D, inner: float, outer: float, at: Vector3, material: Material, turn := Vector3.ZERO) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 24
	mesh.ring_segments = 8
	return add(parent, mesh, at, material, turn)


static func flame(parent: Node3D, size: float, at: Vector3, energy := 2.2) -> MeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size * 1.5)
	var m := ShaderMaterial.new()
	m.shader = FLAME
	m.set_shader_parameter("color", color("fire"))
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("offset", fposmod(at.x * 3.7 + at.z * 1.3, 10.0))
	m.set_shader_parameter("flicker", Config.num("comfort.flicker"))
	m.set_shader_parameter("noise", noise())
	var node := add(parent, mesh, at + Vector3(0, size * 0.7, 0), m)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func label(parent: Node3D, text: String, at: Vector3, size := 40, c := Color.WHITE) -> Label3D:
	var node := Label3D.new()
	node.text = text
	node.position = at
	node.font_size = size
	node.pixel_size = 0.004
	node.modulate = c
	node.outline_size = maxi(6, size / 5)
	node.outline_modulate = Color(0, 0, 0, 0.75)
	node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	node.width = 600
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(node)
	return node


## For things that float in the air to inform the player: their shadow on a wall would look like a ghost.
static func without_shadow(node: Node3D) -> void:
	for part: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Joins the shapes placed directly under a node: an arm or a mug made of ten pieces is drawn at once.
## Colours move from the materials to the vertices, so people of every colour share a single material.
static func join(root: Node3D) -> void:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 0.8
	var tools := {}
	for node: Node in root.get_children():
		var shape := node as MeshInstance3D
		if shape == null or not shape.material_override is StandardMaterial3D:
			continue
		var m := shape.material_override as StandardMaterial3D
		var plain := not m.emission_enabled and m.metallic < 0.5 and m.albedo_color.a >= 1.0
		var arrays := shape.mesh.surface_get_arrays(0)
		if plain:
			var colors := PackedColorArray()
			colors.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
			colors.fill(m.albedo_color)
			arrays[Mesh.ARRAY_COLOR] = colors
		var key := _paint if plain else m
		if not tools.has(key):
			tools[key] = SurfaceTool.new()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		(tools[key] as SurfaceTool).append_from(mesh, 0, shape.transform)
		shape.free()
	for key: Material in tools:
		add(root, (tools[key] as SurfaceTool).commit(), Vector3.ZERO, key)


## Joins every shape below a node that never moves: hundreds of objects become one per material.
static func bake(root: Node3D) -> void:
	var tools := {}
	var old: Array[MeshInstance3D] = []
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if node.material_override == null or node.material_override is ShaderMaterial and (node.material_override as ShaderMaterial).shader == FLAME:
			continue
		var place := Transform3D.IDENTITY
		var up: Node = node
		while up != root:
			place = (up as Node3D).transform * place
			up = up.get_parent()
		var key := [node.material_override, node.cast_shadow]
		if not tools.has(key):
			tools[key] = SurfaceTool.new()
		(tools[key] as SurfaceTool).append_from(node.mesh, 0, place)
		old.append(node)
	for node in old:
		node.free()
	for key: Array in tools:
		var node := MeshInstance3D.new()
		node.mesh = (tools[key] as SurfaceTool).commit()
		node.material_override = key[0]
		node.cast_shadow = key[1]
		root.add_child(node)
