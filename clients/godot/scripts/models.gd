class_name Models
## Every object of the game, built from simple shapes so that the project starts without a single binary file.
## A model made in Blender replaces them without any code: see "made" below, and CONTRIBUTING.md.
##
## Two families exist, chosen by "models" in the theme: "rustic" and "tech". Objects are centred on their cell,
## stand on y = 0 and face +Z.


static func tech() -> bool:
	return Look.theme.get("models", "rustic") == "tech"


## Uses models/<rustic or tech>/<name>.glb when somebody has made it, instead of the shapes written here.
static func made(parent: Node3D, name: String) -> bool:
	var path := "res://models/%s/%s.glb" % [Look.theme.get("models", "rustic"), name]
	if not ResourceLoader.exists(path):
		return false
	parent.add_child((load(path) as PackedScene).instantiate())
	return true


static func _node(parent: Node3D, at: Vector3, yaw := 0.0) -> Node3D:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = yaw
	parent.add_child(n)
	return n


## A light that belongs to an object. "small" lights are the first to go on a modest graphics card.
static func light(parent: Node3D, at: Vector3, c: Color, energy: float, reach: float, group: String, shadows := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = c
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.3
	l.shadow_enabled = shadows
	l.shadow_bias = 0.04
	l.light_volumetric_fog_energy = 0.6
	l.set_meta("energy", energy)
	l.set_meta("shadows", shadows)
	l.add_to_group(group)
	parent.add_child(l)
	return l


static func smoke(parent: Node3D, at: Vector3, c: Color, size: float, amount: int, life: float, rise: float) -> void:
	amount = int(amount * Config.num("gfx.particles"))
	if amount < 1:
		return
	var p := GPUParticles3D.new()
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 12.0
	m.initial_velocity_min = rise * 0.6
	m.initial_velocity_max = rise
	m.gravity = Vector3.ZERO
	m.scale_min = 0.6
	m.scale_max = 1.3
	var grow := CurveTexture.new()
	grow.curve = Curve.new()
	grow.curve.add_point(Vector2(0, 0.3))
	grow.curve.add_point(Vector2(1, 1))
	m.scale_curve = grow
	var fade := GradientTexture1D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color(c, 0.0), c, Color(c, 0.0)])
	fade.gradient.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	m.color_ramp = fade
	p.process_material = m
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var puff := StandardMaterial3D.new()
	puff.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	puff.vertex_color_use_as_albedo = true
	var dot := GradientTexture2D.new()
	dot.gradient = Gradient.new()
	dot.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	puff.albedo_texture = dot
	quad.material = puff
	p.draw_pass_1 = quad
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.position = at
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)


# ---- What people eat and drink -----------------------------------------------------------------------------------

static func item(parent: Node3D, info: Dictionary, at: Vector3, size := 1.0) -> Node3D:
	var n := _node(parent, at)
	n.scale = Vector3.ONE * size
	if made(n, info.get("shape", "plate")):
		return n
	var c := Color(str(info.get("color", "#ffffff")))
	var drink: Material = Look.glowing(c, 1.1) if tech() else Look.flat(c, 0.25)
	match info.get("shape", "plate"):
		"mug":
			Look.tube(n, 0.055, 0.052, 0.13, Vector3(0, 0.065, 0), Look.flat(Color("#b98a55"), 0.6))
			Look.tube(n, 0.0575, 0.0575, 0.014, Vector3(0, 0.03, 0), Look.metal())
			Look.tube(n, 0.056, 0.056, 0.014, Vector3(0, 0.105, 0), Look.metal())
			Look.ring(n, 0.024, 0.038, Vector3(0.068, 0.068, 0), Look.flat(Color("#8d6238"), 0.6), Vector3(90, 0, 0))
			Look.tube(n, 0.05, 0.05, 0.01, Vector3(0, 0.126, 0), drink)
			for i in 5:
				Look.ball(n, 0.021, Vector3(cos(i * 1.26) * 0.028, 0.136, sin(i * 1.26) * 0.028), Look.flat(Color("#fff4dc"), 0.9))
		"glass":
			var glass := Look.flat(Color(0.85, 0.93, 1.0, 0.28), 0.05)
			Look.tube(n, 0.036, 0.034, 0.008, Vector3(0, 0.004, 0), glass)
			Look.tube(n, 0.005, 0.005, 0.07, Vector3(0, 0.04, 0), glass)
			Look.tube(n, 0.012, 0.046, 0.075, Vector3(0, 0.112, 0), drink)
			Look.tube(n, 0.047, 0.049, 0.022, Vector3(0, 0.16, 0), glass)
			if tech():
				Look.tube(n, 0.003, 0.003, 0.11, Vector3(0.02, 0.17, 0), Look.glowing(Color("#f2e33a"), 1.5), Vector3(0, 0, -20))
		"bowl":
			var bowl := Look.ball(n, 0.085, Vector3(0, 0.075, 0), Look.flat(Color("#dfe3ea") if tech() else Color("#6d4527"), 0.5), Vector3.ONE, true)
			bowl.rotation_degrees.x = 180
			Look.tube(n, 0.04, 0.045, 0.016, Vector3(0, 0.008, 0), Look.flat(Color("#4c2f1a"), 0.7))
			Look.tube(n, 0.079, 0.079, 0.008, Vector3(0, 0.071, 0), Look.flat(c, 0.3))
			for i in 4:
				Look.ball(n, 0.017, Vector3(cos(i * 1.7) * 0.04, 0.078, sin(i * 1.7) * 0.04), Look.flat(c.lightened(0.35) if i % 2 == 0 else Color("#5d8a3a"), 0.7))
		"can":
			Look.tube(n, 0.034, 0.034, 0.12, Vector3(0, 0.062, 0), drink)
			Look.tube(n, 0.029, 0.034, 0.008, Vector3(0, 0.126, 0), Look.metal(0.25))
			Look.tube(n, 0.035, 0.035, 0.018, Vector3(0, 0.06, 0), Look.flat(Color("#101320"), 0.4))
		_:
			Look.tube(n, 0.075, 0.1, 0.014, Vector3(0, 0.008, 0), Look.flat(Color("#e8e2d4"), 0.4))
			Look.tube(n, 0.072, 0.066, 0.045, Vector3(0, 0.035, 0), Look.flat(c, 0.75))
			Look.ball(n, 0.066, Vector3(0, 0.055, 0), Look.flat(c.lightened(0.12), 0.7), Vector3(1, 0.45, 1), true)
			if tech():
				Look.tube(n, 0.075, 0.075, 0.01, Vector3(0, 0.04, 0), Look.flat(Color("#7dbb4a"), 0.7))
	Look.join(n)
	return n


## Dirty dishes left on a table.
static func mess(parent: Node3D, number: int) -> Node3D:
	var n := _node(parent, Vector3(0, 0, 0), number * 1.7)
	Look.tube(n, 0.07, 0.095, 0.014, Vector3(0, 0.01, 0), Look.flat(Color("#cfc7b4"), 0.5))
	Look.tube(n, 0.06, 0.05, 0.006, Vector3(0.01, 0.019, 0), Look.flat(Color("#6b4a2a"), 0.9))
	Look.tube(n, 0.04, 0.04, 0.1, Vector3(0.12, 0.045, 0.04), Look.flat(Color("#a87d4c"), 0.6), Vector3(90, 30, 0))
	for i in 6:
		Look.ball(n, 0.011 + 0.004 * (i % 3), Vector3(cos(i * 2.4) * (0.1 + 0.02 * i), 0.006, sin(i * 2.4) * (0.08 + 0.015 * i)), Look.flat(Color("#b58a4e"), 0.9))
	Look.join(n)
	return n


# ---- Furniture ---------------------------------------------------------------------------------------------------

static func table(parent: Node3D, size: Vector2) -> Node3D:
	var n := _node(parent, Vector3.ZERO)
	var top := Vector3(size.x - 0.14, 0.06, size.y - 0.14)
	if tech():
		Look.box(n, top, Vector3(0, 0.74, 0), Look.surface("wood"))
		Look.box(n, Vector3(top.x + 0.02, 0.018, top.z + 0.02), Vector3(0, 0.712, 0), Look.glowing(Look.pick("strips", 0), 1.6))
		for z: float in [-size.y * 0.28, size.y * 0.28]:
			Look.tube(n, 0.2, 0.05, 0.05, Vector3(0, 0.03, z), Look.metal())
			Look.tube(n, 0.045, 0.045, 0.68, Vector3(0, 0.36, z), Look.metal())
	else:
		Look.box(n, top, Vector3(0, 0.74, 0), Look.surface("wood", size.y > size.x))
		Look.box(n, Vector3(top.x - 0.16, 0.09, top.z - 0.16), Vector3(0, 0.67, 0), Look.surface("dark_wood"))
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				Look.box(n, Vector3(0.09, 0.66, 0.09), Vector3(x * (top.x * 0.5 - 0.12), 0.33, z * (top.z * 0.5 - 0.12)), Look.surface("dark_wood"))
		# A candle in a small dish: the room fills with light as the tavern grows.
		Look.tube(n, 0.05, 0.06, 0.012, Vector3(0, 0.776, 0), Look.metal(0.5))
		Look.tube(n, 0.02, 0.018, 0.09, Vector3(0, 0.825, 0), Look.flat(Color("#f2e6c8"), 0.7))
		Look.flame(n, 0.07, Vector3(0, 0.865, 0))
		light(n, Vector3(0, 1.1, 0), Look.color("lamp"), 0.5, 2.6, "small_lights")
	return n


static func chair(parent: Node3D, at: Vector3, yaw: float) -> void:
	var n := _node(parent, at, yaw)
	if made(n, "chair"):
		return
	if tech():
		Look.tube(n, 0.2, 0.06, 0.03, Vector3(0, 0.015, 0), Look.metal())
		Look.tube(n, 0.03, 0.03, 0.42, Vector3(0, 0.23, 0), Look.metal())
		Look.tube(n, 0.2, 0.21, 0.07, Vector3(0, 0.46, 0), Look.flat(Look.pick("cloth", int(at.x)), 0.5))
		Look.ring(n, 0.195, 0.212, Vector3(0, 0.425, 0), Look.glowing(Look.pick("strips", int(at.x)), 1.4))
		return
	Look.box(n, Vector3(0.42, 0.05, 0.4), Vector3(0, 0.46, 0), Look.surface("wood"))
	for x: float in [-0.17, 0.17]:
		for z: float in [-0.16, 0.16]:
			Look.box(n, Vector3(0.05, 0.45, 0.05), Vector3(x, 0.225, z), Look.surface("dark_wood"))
		Look.box(n, Vector3(0.05, 0.5, 0.05), Vector3(x, 0.72, 0.17), Look.surface("dark_wood"))
	Look.box(n, Vector3(0.36, 0.14, 0.03), Vector3(0, 0.88, 0.17), Look.surface("wood"))
	Look.box(n, Vector3(0.36, 0.06, 0.03), Vector3(0, 0.68, 0.17), Look.surface("wood"))


static func counter(parent: Node3D, width: float) -> void:
	Look.box(parent, Vector3(width, 0.98, 0.5), Vector3(0, 0.49, 0), Look.surface("dark_wood" if not tech() else "wall_base"))
	Look.box(parent, Vector3(width + 0.06, 0.07, 0.74), Vector3(0, 1.015, 0), Look.surface("wood"))
	if tech():
		Look.box(parent, Vector3(width, 0.025, 0.03), Vector3(0, 0.95, 0.34), Look.glowing(Look.pick("strips", 0), 2.6))
		Look.box(parent, Vector3(width, 0.025, 0.03), Vector3(0, 0.06, 0.26), Look.glowing(Look.pick("strips", 1), 2.2))
	else:
		for i in int(width) + 1:
			Look.box(parent, Vector3(0.1, 0.98, 0.56), Vector3(-width * 0.5 + minf(i, width - 0.05) + 0.02, 0.49, 0), Look.surface("wood"))
		Look.tube(parent, 0.025, 0.025, width, Vector3(0, 0.18, 0.36), Look.flat(Color("#b8863a"), 0.35, 0.8), Vector3(0, 0, 90))


static func ledger(parent: Node3D) -> void:
	var n := _node(parent, Vector3(0, 1.05, 0), 0.35)
	if made(n, "ledger"):
		return
	if tech():
		Look.box(n, Vector3(0.34, 0.015, 0.24), Vector3(0, 0.02, 0), Look.metal())
		Look.box(n, Vector3(0.34, 0.24, 0.012), Vector3(0, 0.14, -0.13), Look.glowing(Look.pick("strips", 0), 1.2), Vector3(-15, 0, 0))
		return
	Look.box(n, Vector3(0.42, 0.03, 0.3), Vector3(0, 0.03, 0), Look.flat(Color("#6e2a22"), 0.7), Vector3(8, 0, 0))
	for side: float in [-1.0, 1.0]:
		Look.box(n, Vector3(0.19, 0.03, 0.27), Vector3(side * 0.098, 0.055, 0), Look.flat(Color("#efe3c4"), 0.95), Vector3(8, 0, side * -3))
		for line in 5:
			Look.box(n, Vector3(0.14, 0.002, 0.006), Vector3(side * 0.098, 0.073 - line * 0.006 + 0.012, -0.08 + line * 0.04), Look.flat(Color("#6b5840"), 1.0), Vector3(8, 0, side * -3))
	Look.tube(n, 0.003, 0.008, 0.22, Vector3(0.26, 0.13, -0.04), Look.flat(Color("#e8e2d4"), 0.8), Vector3(0, 0, -25))
	Look.tube(n, 0.03, 0.022, 0.05, Vector3(0.24, 0.03, 0), Look.flat(Color("#23314a"), 0.3))


static func fireplace(parent: Node3D, width: float) -> void:
	var wall := Look.surface("wall_base")
	var open := width * 0.56
	var side := (width - open) * 0.5
	for s: float in [-1.0, 1.0]:
		Look.box(parent, Vector3(side, 1.15, 0.9), Vector3(s * (open + side) * 0.5, 0.575, 0), wall)
	Look.box(parent, Vector3(width, 0.35, 0.9), Vector3(0, 1.3, 0), wall)
	Look.box(parent, Vector3(width + 0.14, 0.09, 1.05), Vector3(0, 1.5, 0.02), Look.surface("wood"))
	Look.box(parent, Vector3(width * 0.8, 1.9, 0.7), Vector3(0, 2.45, -0.1), Look.surface("wall"))
	Look.box(parent, Vector3(open, 1.2, 0.05), Vector3(0, 0.6, -0.42), Look.flat(Color("#15100c"), 1.0))
	Look.box(parent, Vector3(width + 0.1, 0.06, 0.5), Vector3(0, 0.03, 0.6), wall)
	if tech():
		Look.box(parent, Vector3(open * 0.9, 0.5, 0.04), Vector3(0, 0.5, -0.1), Look.glowing(Look.color("fire"), 1.4))
		Look.box(parent, Vector3(width, 0.03, 0.03), Vector3(0, 1.56, 0.5), Look.glowing(Look.pick("strips", 1), 2.4))
	else:
		for i in 3:
			Look.tube(parent, 0.07, 0.06, open * 0.75, Vector3(0, 0.1 + i * 0.07, -0.12 + (i % 2) * 0.16), Look.flat(Color("#3a2416"), 1.0), Vector3(0, i * 17 - 14, 90))
		Look.ball(parent, open * 0.36, Vector3(0, 0.06, -0.05), Look.glowing(Look.color("fire").darkened(0.25), 1.5), Vector3(1, 0.22, 0.5))
		for i in 5:
			Look.flame(parent, 0.42 + 0.14 * (i % 2), Vector3((i - 2) * open * 0.17, 0.12, -0.1 + 0.07 * (i % 3)))
		# On the mantelpiece.
		item(parent, {"shape": "mug", "color": "#d9932f"}, Vector3(-width * 0.32, 1.545, 0.15), 1.3)
		for i in 3:
			Look.tube(parent, 0.045, 0.02, 0.2, Vector3(width * 0.2 + i * 0.13, 1.64, 0.1), Look.flat([Color("#2f4a38"), Color("#4a2430"), Color("#59452a")][i], 0.15))
	light(parent, Vector3(0, 0.75, 0.75), Look.color("fire"), 5.0, 8.5, "fire_lights", true)


# ---- Where dishes are made ---------------------------------------------------------------------------------------

static func station(parent: Node3D, id: String) -> void:
	if made(parent, "station_" + id):
		return
	if tech():
		_tech_station(parent, id)
		return
	var wood := Look.surface("wood")
	var dark := Look.surface("dark_wood")
	match id:
		"ale":
			for x: float in [-0.28, 0.28]:
				Look.box(parent, Vector3(0.1, 0.5, 0.7), Vector3(x, 0.25, -0.05), dark)
			_barrel(parent, Vector3(0, 0.86, -0.06), 0.4, 0.86, Vector3(90, 0, 0))
			Look.tube(parent, 0.022, 0.022, 0.14, Vector3(0, 0.66, 0.42), Look.flat(Color("#b8863a"), 0.3, 0.8), Vector3(90, 0, 0))
			Look.box(parent, Vector3(0.02, 0.09, 0.02), Vector3(0, 0.71, 0.45), Look.flat(Color("#b8863a"), 0.3, 0.8))
			Look.box(parent, Vector3(0.5, 0.05, 0.26), Vector3(0, 0.36, 0.4), wood)
		"wine":
			Look.box(parent, Vector3(0.92, 0.9, 0.62), Vector3(0, 0.45, -0.12), dark)
			Look.box(parent, Vector3(0.98, 0.05, 0.7), Vector3(0, 0.92, -0.1), wood)
			_barrel(parent, Vector3(-0.18, 1.15, -0.1), 0.2, 0.46, Vector3(90, 0, 0))
			for i in 3:
				_bottle(parent, Vector3(0.14 + i * 0.12, 0.945, -0.18 + 0.1 * (i % 2)), [Color("#2f4a38"), Color("#5a1f30"), Color("#33412a")][i])
			for row in 2:
				for i in 4:
					Look.tube(parent, 0.04, 0.04, 0.12, Vector3(-0.3 + i * 0.2, 0.3 + row * 0.28, 0.18), Look.flat(Color("#4a1826") if (i + row) % 2 else Color("#26392c"), 0.2), Vector3(90, 0, 0))
		"pot":
			Look.box(parent, Vector3(0.96, 0.42, 0.8), Vector3(0, 0.21, -0.08), Look.surface("wall_base"))
			Look.ball(parent, 0.3, Vector3(0, 0.43, 0), Look.glowing(Look.color("fire").darkened(0.25), 1.6), Vector3(1, 0.2, 0.8))
			for i in 3:
				Look.flame(parent, 0.24, Vector3((i - 1) * 0.15, 0.42, 0.06))
			for x: float in [-0.42, 0.42]:
				Look.tube(parent, 0.02, 0.02, 1.0, Vector3(x, 0.9, 0), Look.metal(0.6))
			Look.tube(parent, 0.018, 0.018, 0.9, Vector3(0, 1.38, 0), Look.metal(0.6), Vector3(0, 0, 90))
			Look.tube(parent, 0.008, 0.008, 0.28, Vector3(0, 1.24, 0), Look.metal(0.6))
			Look.ball(parent, 0.29, Vector3(0, 0.87, 0), Look.flat(Color("#2a2a2e"), 0.45, 0.6), Vector3(1, 0.85, 1))
			Look.tube(parent, 0.26, 0.28, 0.06, Vector3(0, 1.07, 0), Look.flat(Color("#2a2a2e"), 0.45, 0.6))
			Look.tube(parent, 0.24, 0.24, 0.02, Vector3(0, 1.095, 0), Look.flat(Color("#8a4a22"), 0.3))
			smoke(parent, Vector3(0, 1.15, 0), Color(1, 1, 1, 0.10), 0.4, 10, 2.2, 0.5)
			light(parent, Vector3(0, 0.6, 0.55), Look.color("fire"), 1.4, 3.2, "small_lights")
		"oven":
			Look.box(parent, Vector3(0.98, 0.85, 0.86), Vector3(0, 0.425, -0.06), Look.surface("wall_base"))
			Look.ball(parent, 0.47, Vector3(0, 0.85, -0.08), Look.flat(Color("#a5684a"), 0.95), Vector3(1, 1.15, 0.9), true)
			Look.box(parent, Vector3(0.46, 0.3, 0.1), Vector3(0, 1.0, 0.3), Look.flat(Color("#1a100b"), 1.0))
			Look.box(parent, Vector3(0.36, 0.2, 0.04), Vector3(0, 0.97, 0.34), Look.glowing(Look.color("fire").darkened(0.1), 2.2))
			Look.box(parent, Vector3(0.56, 0.07, 0.14), Vector3(0, 1.18, 0.3), Look.surface("wall_base"))
			Look.tube(parent, 0.11, 0.1, 1.9, Vector3(0, 2.3, -0.2), Look.surface("wall_base"))
			Look.box(parent, Vector3(0.6, 0.03, 0.3), Vector3(0, 0.865, 0.42), wood)
			light(parent, Vector3(0, 1.0, 0.65), Look.color("fire"), 1.2, 2.8, "small_lights")
		_:
			Look.box(parent, Vector3(0.9, 1.0, 0.7), Vector3(0, 0.5, 0), wood)


static func _tech_station(parent: Node3D, id: String) -> void:
	var body := Look.surface("wood")
	var strips := ["ale", "wine", "pot", "oven"].find(id)
	var tint := Look.pick("strips", maxi(0, strips))
	Look.box(parent, Vector3(0.94, 0.9, 0.72), Vector3(0, 0.45, -0.1), body)
	Look.box(parent, Vector3(0.98, 0.04, 0.78), Vector3(0, 0.92, -0.08), Look.metal(0.25))
	Look.box(parent, Vector3(0.9, 0.02, 0.02), Vector3(0, 0.84, 0.28), Look.glowing(tint, Look.theme.get("station_glow", 1.0) * 1.6))
	match id:
		"ale":
			for x: float in [-0.24, 0.24]:
				Look.tube(parent, 0.17, 0.17, 0.72, Vector3(x, 1.32, -0.18), Look.glowing(Look.pick("strips", 0).darkened(0.3), 0.9))
				Look.tube(parent, 0.19, 0.19, 0.06, Vector3(x, 0.98, -0.18), Look.metal())
				Look.tube(parent, 0.19, 0.19, 0.06, Vector3(x, 1.7, -0.18), Look.metal())
			Look.box(parent, Vector3(0.1, 0.12, 0.16), Vector3(0, 1.12, 0.04), Look.metal(0.2))
		"wine":
			Look.box(parent, Vector3(0.9, 0.14, 0.4), Vector3(0, 1.62, -0.2), Look.surface("dark_wood"))
			for i in 5:
				Look.tube(parent, 0.055, 0.055, 0.55, Vector3(-0.34 + i * 0.17, 1.27, -0.25), Look.glowing([Color("#ff3d8b"), Color("#7a3dff"), Color("#26e0d2"), Color("#7dff8a"), Color("#f2a33a")][i].darkened(0.2), 1.2))
			Look.box(parent, Vector3(0.12, 0.07, 0.2), Vector3(0, 1.5, 0.05), Look.metal(0.2))
		"pot":
			Look.ring(parent, 0.2, 0.24, Vector3(0, 0.95, -0.05), Look.glowing(Look.color("fire"), 3.0))
			Look.tube(parent, 0.2, 0.2, 0.3, Vector3(0, 1.11, -0.05), Look.metal(0.2))
			Look.tube(parent, 0.19, 0.19, 0.02, Vector3(0, 1.26, -0.05), Look.flat(Color("#f2a33a"), 0.3))
			Look.box(parent, Vector3(0.9, 0.16, 0.5), Vector3(0, 2.1, -0.2), Look.surface("dark_wood"))
			smoke(parent, Vector3(0, 1.3, -0.05), Color(0.8, 0.9, 1, 0.10), 0.4, 10, 2.0, 0.5)
		_:
			for x: float in [-0.36, 0.36]:
				Look.box(parent, Vector3(0.05, 0.85, 0.05), Vector3(x, 1.35, -0.3), Look.metal(0.2))
			Look.box(parent, Vector3(0.78, 0.05, 0.05), Vector3(0, 1.76, -0.3), Look.metal(0.2))
			Look.box(parent, Vector3(0.78, 0.04, 0.04), Vector3(0, 1.42, -0.2), Look.metal(0.2))
			Look.box(parent, Vector3(0.12, 0.14, 0.12), Vector3(0.1, 1.38, -0.16), Look.surface("dark_wood"))
			Look.box(parent, Vector3(0.5, 0.015, 0.42), Vector3(0, 0.955, -0.1), Look.glowing(tint, 1.6))
			Look.box(parent, Vector3(0.26, 0.16, 0.02), Vector3(0.28, 1.62, -0.25), Look.glowing(Look.pick("strips", 1), 1.4))
	light(parent, Vector3(0, 1.5, 0.6), tint, 1.1, 3.0, "small_lights")


static func _barrel(parent: Node3D, at: Vector3, radius: float, length: float, turn := Vector3.ZERO) -> void:
	var n := _node(parent, at)
	n.rotation_degrees = turn
	var wood := Look.flat(Look.color_of("wood").lightened(0.05), 0.6) if not tech() else Look.surface("wood")
	Look.tube(n, radius * 0.84, radius, length * 0.36, Vector3(0, -length * 0.32, 0), wood, Vector3.ZERO, 22)
	Look.tube(n, radius, radius, length * 0.28, Vector3.ZERO, wood, Vector3.ZERO, 22)
	Look.tube(n, radius, radius * 0.84, length * 0.36, Vector3(0, length * 0.32, 0), wood, Vector3.ZERO, 22)
	for y: float in [-0.46, -0.17, 0.17, 0.46]:
		var r := radius * (1.015 if absf(y) < 0.3 else 0.88)
		Look.tube(n, r, r, length * 0.05, Vector3(0, y * length, 0), Look.metal(0.5), Vector3.ZERO, 22)
	for side: float in [-1.0, 1.0]:
		Look.tube(n, radius * 0.78, radius * 0.78, 0.01, Vector3(0, side * length * 0.503, 0), Look.surface("dark_wood"), Vector3.ZERO, 22)


static func _bottle(parent: Node3D, at: Vector3, c: Color) -> void:
	var m := Look.glowing(c.lightened(0.2), 0.9) if tech() else Look.flat(c, 0.12)
	Look.tube(parent, 0.04, 0.04, 0.18, at + Vector3(0, 0.09, 0), m, Vector3.ZERO, 12)
	Look.tube(parent, 0.04, 0.014, 0.05, at + Vector3(0, 0.205, 0), m, Vector3.ZERO, 12)
	Look.tube(parent, 0.014, 0.014, 0.07, at + Vector3(0, 0.26, 0), m, Vector3.ZERO, 12)
	Look.tube(parent, 0.016, 0.016, 0.02, at + Vector3(0, 0.3, 0), Look.flat(Color("#c9a15a"), 0.7), Vector3.ZERO, 12)


# ---- Decoration --------------------------------------------------------------------------------------------------

## Places one entry of "props" of a map.
static func prop(parent: Node3D, p: Dictionary, ceiling: float) -> void:
	var n := _node(parent, Vector3(p.get("x", 0.0), p.get("y", 0.0), p.get("z", 0.0)), deg_to_rad(p.get("r", 0.0)))
	n.scale = Vector3.ONE * float(p.get("s", 1.0))
	if made(n, p.get("type", "")):
		return
	var t := tech()
	var number := int(float(p.get("x", 0.0)) * 7.0 + float(p.get("z", 0.0)) * 3.0)
	match p.get("type", ""):
		"shelf":
			Look.box(n, Vector3(1.5, 0.05, 0.26), Vector3.ZERO, Look.surface("wood"))
			for x: float in [-0.6, 0.6]:
				Look.box(n, Vector3(0.05, 0.2, 0.2), Vector3(x, -0.12, -0.02), Look.surface("dark_wood"))
			for i in 8:
				var x := -0.62 + i * 0.175
				if (i * 5 + number) % 3 == 0 and not t:
					item(n, {"shape": "mug", "color": "#d9932f"}, Vector3(x, 0.025, 0), 1.1)
				else:
					_bottle(n, Vector3(x, 0.025, 0.02 * (i % 3) - 0.02), [Color("#2f4a38"), Color("#5a1f30"), Color("#7a5a24"), Color("#26405a")][(i + number) % 4] if not t else Look.pick("strips", i + number))
			if t:
				Look.box(n, Vector3(1.5, 0.015, 0.015), Vector3(0, -0.03, 0.13), Look.glowing(Look.pick("strips", number), 2.4))
		"barrel":
			if t:
				Look.tube(n, 0.3, 0.3, 0.85, Vector3(0, 0.425, 0), Look.flat(Color("#39415a"), 0.45, 0.6))
				for y: float in [0.05, 0.3, 0.56, 0.82]:
					Look.ring(n, 0.285, 0.315, Vector3(0, y, 0), Look.metal(0.4))
				Look.tube(n, 0.304, 0.304, 0.08, Vector3(0, 0.43, 0), Look.glowing(Look.pick("strips", 2), 0.6))
			else:
				_barrel(n, Vector3(0, 0.45, 0), 0.34, 0.9)
		"crate":
			Look.box(n, Vector3(0.62, 0.55, 0.62), Vector3(0, 0.275, 0), Look.surface("wood"))
			for x: float in [-0.29, 0.29]:
				for z: float in [-0.29, 0.29]:
					Look.box(n, Vector3(0.08, 0.57, 0.08), Vector3(x, 0.285, z), Look.surface("dark_wood"))
			if t:
				Look.box(n, Vector3(0.3, 0.04, 0.01), Vector3(0, 0.42, 0.315), Look.glowing(Look.pick("strips", number), 1.8))
		"sack":
			var cloth := Look.flat(Color("#1a1c26") if t else Color("#a88c5c"), 0.25 if t else 1.0)
			Look.ball(n, 0.3, Vector3(0, 0.2, 0), cloth, Vector3(1.05, 0.72, 0.9))
			Look.ball(n, 0.23, Vector3(0.02, 0.37, 0), cloth, Vector3(1, 0.9, 0.9))
			Look.tube(n, 0.06, 0.11, 0.1, Vector3(0.03, 0.6, 0), cloth, Vector3(0, 0, -8), 9)
			Look.ring(n, 0.045, 0.075, Vector3(0.025, 0.555, 0), Look.flat(Color("#5f4426"), 1.0), Vector3(0, 0, -8))
		"chandelier":
			n.position.y = ceiling
			_chandelier(n)
		"rug":
			if t:
				Look.box(n, Vector3(2.4, 0.012, 1.5), Vector3(0, 0.008, 0), Look.flat(Color("#10131f"), 0.8))
				for z: float in [-0.72, 0.72]:
					Look.box(n, Vector3(2.4, 0.014, 0.03), Vector3(0, 0.01, z), Look.glowing(Look.pick("strips", number), 1.6))
			else:
				var c := Look.pick("cloth", number)
				Look.box(n, Vector3(2.4, 0.016, 1.5), Vector3(0, 0.008, 0), Look.flat(c, 1.0))
				Look.box(n, Vector3(2.1, 0.018, 1.2), Vector3(0, 0.009, 0), Look.flat(c.darkened(0.35), 1.0))
				Look.box(n, Vector3(1.9, 0.02, 1.0), Vector3(0, 0.01, 0), Look.flat(Look.pick("cloth", number + 1), 1.0))
				Look.box(n, Vector3(1.6, 0.022, 0.7), Vector3(0, 0.011, 0), Look.flat(c, 1.0))
		"armchair":
			var cloth := Look.flat(Look.pick("cloth", number), 0.9 if not t else 0.35)
			Look.box(n, Vector3(0.78, 0.26, 0.74), Vector3(0, 0.27, 0), cloth)
			Look.box(n, Vector3(0.78, 0.62, 0.18), Vector3(0, 0.68, 0.34), cloth, Vector3(8, 0, 0))
			for x: float in [-0.36, 0.36]:
				Look.box(n, Vector3(0.14, 0.3, 0.7), Vector3(x, 0.5, 0), cloth)
				Look.box(n, Vector3(0.16, 0.04, 0.72), Vector3(x, 0.66, 0), Look.surface("wood"))
				for z: float in [-0.3, 0.3]:
					Look.box(n, Vector3(0.07, 0.14, 0.07), Vector3(x, 0.07, z), Look.surface("dark_wood"))
			if t:
				Look.box(n, Vector3(0.7, 0.02, 0.66), Vector3(0, 0.13, 0), Look.glowing(Look.pick("strips", number), 2.0))
		"painting":
			Look.box(n, Vector3(1.0, 0.72, 0.05), Vector3.ZERO, Look.surface("wood") if not t else Look.metal())
			if t:
				Look.box(n, Vector3(0.94, 0.66, 0.02), Vector3(0, 0, 0.025), Look.glowing(Color("#14224a"), 1.0))
				for i in 7:
					Look.box(n, Vector3(0.07, 0.08 + 0.4 * absf(sin(i * 1.9)), 0.01), Vector3(-0.36 + i * 0.12, -0.2 + 0.2 * absf(sin(i * 1.9)), 0.04), Look.glowing(Look.pick("strips", i), 1.5))
			else:
				Look.box(n, Vector3(0.88, 0.6, 0.02), Vector3(0, 0, 0.025), Look.flat(Color("#7fa3b8"), 0.8))
				Look.ball(n, 0.26, Vector3(-0.13, -0.3, 0.034), Look.flat(Color("#4c6b3a"), 0.9), Vector3(1.15, 1.1, 0.04), true)
				Look.ball(n, 0.2, Vector3(0.2, -0.3, 0.036), Look.flat(Color("#5d7d42"), 0.9), Vector3(1.15, 1, 0.04), true)
				Look.ball(n, 0.06, Vector3(0.22, 0.14, 0.035), Look.flat(Color("#f2d98a"), 0.8), Vector3(1, 1, 0.1))
		"banner":
			if t:
				Look.box(n, Vector3(0.5, 1.6, 0.06), Vector3(0, -0.4, 0.04), Look.surface("dark_wood"))
				for i in 5:
					Look.box(n, Vector3(0.28 if i % 2 else 0.18, 0.05, 0.02), Vector3(0.04 * (i % 3 - 1), 0.2 - i * 0.28, 0.08), Look.glowing(Look.pick("strips", i), 3.0))
					Look.box(n, Vector3(0.05, 0.2, 0.02), Vector3(0.11 * (1 if i % 2 else -1), 0.12 - i * 0.28, 0.08), Look.glowing(Look.pick("strips", i), 3.0))
			else:
				Look.tube(n, 0.02, 0.02, 0.8, Vector3(0, 0.02, 0.05), Look.surface("dark_wood"), Vector3(0, 0, 90))
				Look.box(n, Vector3(0.64, 1.2, 0.015), Vector3(0, -0.58, 0.05), Look.flat(Look.pick("cloth", number), 1.0))
				Look.box(n, Vector3(0.64, 0.1, 0.017), Vector3(0, -1.1, 0.05), Look.flat(Look.pick("cloth", number + 1), 1.0))
				Look.ball(n, 0.17, Vector3(0, -0.5, 0.055), Look.flat(Look.pick("cloth", number + 1), 1.0), Vector3(1, 1, 0.06))
		"lantern":
			Look.box(n, Vector3(0.05, 0.05, 0.3), Vector3(0, 0.22, -0.12), Look.metal(0.6))
			Look.tube(n, 0.07, 0.05, 0.05, Vector3(0, 0.16, 0), Look.metal(0.6), Vector3.ZERO, 6)
			Look.tube(n, 0.055, 0.065, 0.17, Vector3(0, 0.05, 0), Look.glowing(Look.color("lamp"), 2.2), Vector3.ZERO, 6)
			Look.tube(n, 0.07, 0.07, 0.03, Vector3(0, -0.05, 0), Look.metal(0.6), Vector3.ZERO, 6)
			light(n, Vector3(0, 0.0, 0.25), Look.color("lamp"), 1.4, 5.0, "outside_lights")
		"sign":
			_sign(n)
		"lamp_post":
			Look.tube(n, 0.14, 0.1, 0.3, Vector3(0, 0.15, 0), Look.metal(0.6), Vector3.ZERO, 8)
			Look.tube(n, 0.045, 0.035, 2.7, Vector3(0, 1.5, 0), Look.metal(0.6), Vector3.ZERO, 8)
			if t:
				Look.box(n, Vector3(0.12, 0.06, 1.1), Vector3(0, 2.85, 0.4), Look.metal(0.4))
				Look.box(n, Vector3(0.09, 0.02, 0.8), Vector3(0, 2.81, 0.5), Look.glowing(Look.color("lamp"), 4.0))
			else:
				Look.tube(n, 0.1, 0.14, 0.3, Vector3(0, 3.0, 0), Look.glowing(Look.color("lamp"), 2.4), Vector3.ZERO, 6)
				Look.tube(n, 0.19, 0.02, 0.16, Vector3(0, 3.23, 0), Look.metal(0.6), Vector3.ZERO, 6)
			light(n, Vector3(0, 2.7, 0.3), Look.color("lamp"), 2.6, 8.0, "outside_lights")
		"bench":
			Look.box(n, Vector3(1.5, 0.06, 0.4), Vector3(0, 0.45, 0), Look.surface("wood"))
			for x: float in [-0.6, 0.6]:
				Look.box(n, Vector3(0.08, 0.43, 0.36), Vector3(x, 0.215, 0), Look.surface("dark_wood"))
		"well":
			if t:
				Look.tube(n, 0.6, 0.5, 0.5, Vector3(0, 0.25, 0), Look.surface("dark_wood"), Vector3.ZERO, 8)
				Look.tube(n, 0.1, 0.55, 1.5, Vector3(0, 1.3, 0), Look.flat(Color(Look.pick("strips", 0), 0.12), 0.2))
				Look.ball(n, 0.26, Vector3(0, 1.6, 0), Look.glowing(Look.pick("strips", 0), 1.6))
				Look.ring(n, 0.4, 0.43, Vector3(0, 1.6, 0), Look.glowing(Look.pick("strips", 1), 2.2), Vector3(20, 0, 10))
			else:
				Look.tube(n, 0.62, 0.62, 0.7, Vector3(0, 0.35, 0), Look.surface("wall_base"), Vector3.ZERO, 14)
				Look.tube(n, 0.5, 0.5, 0.02, Vector3(0, 0.71, 0), Look.flat(Color("#0c1a22"), 0.1), Vector3.ZERO, 14)
				for x: float in [-0.58, 0.58]:
					Look.box(n, Vector3(0.1, 1.5, 0.1), Vector3(x, 1.3, 0), Look.surface("dark_wood"))
				Look.tube(n, 0.05, 0.05, 1.2, Vector3(0, 1.75, 0), Look.surface("wood"), Vector3(0, 0, 90))
				for side: float in [-1.0, 1.0]:
					Look.box(n, Vector3(1.5, 0.05, 0.7), Vector3(0, 2.2, side * 0.28), Look.surface("roof"), Vector3(side * 35, 0, 0))
		_:
			Look.box(n, Vector3.ONE * 0.5, Vector3(0, 0.25, 0), Look.flat(Color.MAGENTA))


static func _chandelier(n: Node3D) -> void:
	var c := Look.color("lamp")
	if tech():
		for x: float in [-0.9, 0.9]:
			Look.tube(n, 0.008, 0.008, 0.6, Vector3(x, -0.3, 0), Look.metal())
		Look.box(n, Vector3(2.2, 0.07, 0.16), Vector3(0, -0.62, 0), Look.metal(0.4))
		Look.box(n, Vector3(2.1, 0.02, 0.1), Vector3(0, -0.665, 0), Look.glowing(c, 3.5))
		light(n, Vector3(0, -0.85, 0), c, Look.theme.get("lamp_energy", 2.0), 7.5, "lamps", true)
		return
	Look.tube(n, 0.012, 0.012, 0.75, Vector3(0, -0.375, 0), Look.metal(0.6))
	Look.ring(n, 0.5, 0.58, Vector3(0, -0.85, 0), Look.surface("dark_wood"))
	for i in 4:
		Look.tube(n, 0.008, 0.008, 0.58, Vector3(cos(i * PI / 2) * 0.27, -0.72, sin(i * PI / 2) * 0.27), Look.metal(0.6), Vector3(sin(i * PI / 2) * 65, 0, -cos(i * PI / 2) * 65 + 180))
	for i in 8:
		var at := Vector3(cos(i * PI / 4) * 0.54, -0.79, sin(i * PI / 4) * 0.54)
		Look.tube(n, 0.02, 0.02, 0.09, at + Vector3(0, 0.045, 0), Look.flat(Color("#f2e6c8"), 0.7), Vector3.ZERO, 8)
		Look.flame(n, 0.075, at + Vector3(0, 0.085, 0))
	light(n, Vector3(0, -0.62, 0), c, Look.theme.get("lamp_energy", 2.0), 7.5, "lamps", true)


static func _sign(n: Node3D) -> void:
	if tech():
		Look.box(n, Vector3(2.5, 0.95, 0.12), Vector3(0, 0, 0.02), Look.surface("dark_wood"))
		var text := TextMesh.new()
		text.text = "OPEN"
		text.font_size = 64
		text.pixel_size = 0.012
		text.depth = 0.05
		Look.add(n, text, Vector3(0, 0, 0.11), Look.glowing(Look.pick("strips", 1), 3.5))
		for y: float in [-0.44, 0.44]:
			Look.box(n, Vector3(2.4, 0.03, 0.03), Vector3(0, y, 0.1), Look.glowing(Look.pick("strips", 0), 3.5))
		light(n, Vector3(0, 0, 0.7), Look.pick("strips", 1), 2.2, 6.0, "outside_lights")
		return
	# A sign that hangs across the street, with a mug carved on it: no language needed.
	Look.box(n, Vector3(0.07, 0.07, 1.1), Vector3(0, 0.5, 0.4), Look.surface("dark_wood"))
	Look.box(n, Vector3(0.06, 0.62, 0.8), Vector3(0, 0.08, 0.5), Look.surface("wood"))
	for side: float in [-1.0, 1.0]:
		var mug := _node(n, Vector3(side * 0.045, -0.12, 0.5), side * PI / 2)
		mug.scale = Vector3(2.8, 2.8, 0.5)
		item(mug, {"shape": "mug", "color": "#d9932f"}, Vector3.ZERO)
	for z: float in [0.2, 0.8]:
		Look.tube(n, 0.01, 0.01, 0.12, Vector3(0, 0.43, z), Look.metal(0.6))


# ---- Around the map ----------------------------------------------------------------------------------------------

static func tree(leaves: Color) -> Mesh:
	var root := Node3D.new()
	Look.tube(root, 0.2, 0.11, 2.2, Vector3(0, 1.1, 0), Look.flat(Color("#4a3524"), 1.0), Vector3.ZERO, 7)
	for b: Array in [[1.15, Vector3(0, 3.2, 0)], [0.85, Vector3(0.75, 2.7, 0.2)], [0.8, Vector3(-0.65, 2.8, -0.35)], [0.75, Vector3(0.05, 2.65, -0.75)], [0.7, Vector3(-0.1, 4.0, 0.15)]]:
		var ball := Look.ball(root, b[0], b[1], Look.flat(leaves.lightened((b[1].y - 2.6) * 0.06), 1.0), Vector3(1, 0.86, 1)).mesh as SphereMesh
		ball.radial_segments = 10
		ball.rings = 6
	Look.join(root)
	var tree_mesh := (root.get_child(0) as MeshInstance3D)
	var mesh := tree_mesh.mesh as ArrayMesh
	mesh.surface_set_material(0, tree_mesh.material_override)
	root.free()
	return mesh
