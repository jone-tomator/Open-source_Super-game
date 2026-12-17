class_name ZoneView
extends Node3D
## Turns a map made of characters into a place: walls, floors, roof, furniture, sky and light.
## The map format is described in docs/create-a-branch.md. Nothing here knows the rules of the game.

const HEIGHT := 3.3       ## Ceiling.
const BASE := 0.9         ## Height of the stone at the bottom of the walls.
const SILL := 0.97
const LINTEL := 2.3
const FAR := 70.0         ## How far the streets and the grass continue outside the map.

var rows: Array = []
var width := 0
var depth := 0

var _legend := {}
var _tools := {}          # Name of a surface -> SurfaceTool
var _still := Node3D.new()
var _body := StaticBody3D.new()
var _sun := DirectionalLight3D.new()
var _environment := Environment.new()
var _sky := ShaderMaterial.new()
var _glass: StandardMaterial3D
var _hour := -1.0
var _building := Rect2i()
var _tables := {}         # Centre -> node


func build(zone: Dictionary) -> void:
	rows = zone.get("rows", [])
	width = str(rows[0]).length()
	depth = rows.size()
	_legend = zone.get("legend", {})
	add_child(_still)
	add_child(_body)
	_find_building()
	_build_ground()
	_build_walls()
	_build_roof()
	_build_spots()
	for p: Dictionary in zone.get("props", []):
		Models.prop(_still, p, HEIGHT)
	for key: String in _tools:
		var node := MeshInstance3D.new()
		node.mesh = (_tools[key] as SurfaceTool).commit()
		node.material_override = Look.surface(key)
		add_child(node)
	Look.bake(_still)
	_build_tables()
	_build_horizon()
	_build_weather()
	_build_environment()
	apply_settings()
	set_hour(15.0)


## The middle of the room, where a camera that nobody holds can look.
func center() -> Vector3:
	var c := Rect2(_building).get_center()
	return Vector3(c.x, 1.2, c.y)


# ---- Reading the map ---------------------------------------------------------------------------------------------

func at(x: int, z: int) -> String:
	return rows[z][x] if x >= 0 and z >= 0 and x < width and z < depth else " "


func _is_wall(c: String) -> bool:
	return c == "#" or c == "W" or c == "D"


func _is_outside(c: String) -> bool:
	return c == "," or c == "=" or c == " "


func _find_building() -> void:
	for z in depth:
		for x in width:
			if _is_wall(at(x, z)):
				var cell := Rect2i(x, z, 1, 1)
				_building = cell if _building.size == Vector2i.ZERO else _building.merge(cell)


# ---- Geometry ----------------------------------------------------------------------------------------------------

## Four corners, counter-clockwise when seen from the side of the normal.
func _quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	if not _tools.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = tool
	var st: SurfaceTool = _tools[key]
	st.set_normal((b - a).cross(c - a).normalized())
	for p: Vector3 in [a, c, b, a, d, c]:
		st.add_vertex(p)


func _floor(key: String, x0: float, z0: float, x1: float, z1: float, y: float) -> void:
	_quad(key, Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0))


func _solid(x0: float, z0: float, x1: float, z1: float, y0: float, y1: float) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	shape.shape = box
	shape.position = Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	_body.add_child(shape)


func _build_ground() -> void:
	_floor("ground", -FAR, -FAR, width + FAR, depth + FAR, -0.03)
	_solid(-FAR, -FAR, width + FAR, depth + FAR, -1.0, 0.0)
	for side: Array in [[-1.0, -1.0, 0.0, depth + 1.0], [width, -1.0, width + 1.0, depth + 1.0], [-1.0, -1.0, width + 1.0, 0.0], [-1.0, depth, width + 1.0, depth + 1.0]]:
		_solid(side[0], side[1], side[2], side[3], 0.0, 30.0)
	for z in depth:
		var x := 0
		while x < width:
			var kind := "path" if at(x, z) == "=" else ("" if at(x, z) == "," or at(x, z) == " " or at(x, z) == "#" else "floor")
			var end := x + 1
			while end < width and ("path" if at(end, z) == "=" else ("" if at(end, z) == "," or at(end, z) == " " or at(end, z) == "#" else "floor")) == kind:
				end += 1
			if kind != "":
				# A street that touches the border of the map continues towards the horizon.
				var from := -FAR if kind == "path" and x == 0 else float(x)
				var to := width + FAR if kind == "path" and end == width else float(end)
				_floor(kind, from, z, to, z + 1, 0.0)
			x = end


func _build_walls() -> void:
	# Blocks for the physics.
	for z in depth:
		var x := 0
		while x < width:
			if at(x, z) != "#" and at(x, z) != "W":
				x += 1
				continue
			var end := x
			while end < width and (at(end, z) == "#" or at(end, z) == "W"):
				end += 1
			_solid(x, z, end, z + 1, 0.0, HEIGHT)
			x = end
	# What can be seen: each side of a wall that touches something else.
	for side: Vector2i in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
		var along_x := side.y != 0
		for line in (depth if along_x else width):
			var i := 0
			var length := width if along_x else depth
			while i < length:
				if not _shows(i, line, side, along_x):
					i += 1
					continue
				var end := i
				while end < length and _shows(end, line, side, along_x):
					_wall_cell(end, line, side, along_x)
					end += 1
				_timber(i, end, line, side, along_x)
				i = end


func _cell(i: int, line: int, along_x: bool) -> Vector2i:
	return Vector2i(i, line) if along_x else Vector2i(line, i)


func _shows(i: int, line: int, side: Vector2i, along_x: bool) -> bool:
	var c := _cell(i, line, along_x)
	return _is_wall(at(c.x, c.y)) and not _is_wall(at(c.x + side.x, c.y + side.y))


## A point of the face of a wall: "i" metres along it, "y" high, "out" metres in front of it.
func _face(i: float, line: int, side: Vector2i, along_x: bool, y: float, out := 0.0) -> Vector3:
	var across := float(line) + (1.0 if side.x + side.y > 0 else 0.0) + out * (side.x + side.y)
	return Vector3(i, y, across) if along_x else Vector3(across, y, i)


func _wall_quad(key: String, i0: float, i1: float, line: int, side: Vector2i, along_x: bool, y0: float, y1: float, out: float) -> void:
	var a := _face(i0, line, side, along_x, y0, out)
	var b := _face(i1, line, side, along_x, y0, out)
	var up := Vector3(0, y1 - y0, 0)
	if (side.x + side.y > 0) == along_x:
		_quad(key, a, b, b + up, a + up)
	else:
		_quad(key, b, a, a + up, b + up)


func _wall_cell(i: int, line: int, side: Vector2i, along_x: bool) -> void:
	var c := _cell(i, line, along_x)
	var kind := at(c.x, c.y)
	if kind != "D":
		_wall_quad("wall_base", i, i + 1, line, side, along_x, 0.0, BASE, 0.05)
	if kind == "#":
		_wall_quad("wall", i, i + 1, line, side, along_x, BASE, HEIGHT, 0.0)
		return
	_wall_quad("wall", i, i + 1, line, side, along_x, LINTEL, HEIGHT, 0.0)
	if side.x + side.y < 0:
		return # The opening itself is built once, from one side.
	var low := SILL if kind == "W" else 0.0
	var along := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var across := Vector3(0, 0, -1) if along_x else Vector3(-1, 0, 0)
	var start := _face(i, line, side, along_x, 0.0)
	var wood := Look.surface("dark_wood")
	var before := _cell(i - 1, line, along_x)
	var after := _cell(i + 1, line, along_x)
	var size := func(a: float, y: float, t: float) -> Vector3: return Vector3(a, y, t) if along_x else Vector3(t, y, a)
	# Lintel, sill and the two ends of the opening.
	Look.box(_still, size.call(1.0, 0.1, 1.06), start + along * 0.5 + across * 0.5 + Vector3(0, LINTEL - 0.05, 0), wood)
	if kind == "W":
		Look.box(_still, size.call(1.0, 0.07, 1.12), start + along * 0.5 + across * 0.5 + Vector3(0, SILL - 0.035, 0), wood)
	if at(before.x, before.y) != kind:
		Look.box(_still, size.call(0.1, LINTEL - low, 1.06), start + along * 0.05 + across * 0.5 + Vector3(0, (LINTEL + low) * 0.5, 0), wood)
	if at(after.x, after.y) != kind:
		Look.box(_still, size.call(0.1, LINTEL - low, 1.06), start + along * 0.95 + across * 0.5 + Vector3(0, (LINTEL + low) * 0.5, 0), wood)
	if kind == "W":
		_window(start + along * 0.5 + across * 0.5, size, LINTEL - SILL)
	else:
		# One leaf of the door per cell, wide open against the inside of the wall.
		var first := at(before.x, before.y) != "D"
		var hinge := start + along * (0.08 if first else 0.92) + across * 1.0
		var leaf := Node3D.new()
		leaf.position = hinge
		leaf.rotation.y = (0.0 if along_x else PI / 2) + (2.0 if first else PI - 2.0)
		_still.add_child(leaf)
		Look.box(leaf, Vector3(0.86, LINTEL - 0.14, 0.06), Vector3(0.43, (LINTEL - 0.1) * 0.5, 0), Look.surface("wood", true))
		for y: float in [0.45, 1.75]:
			Look.box(leaf, Vector3(0.8, 0.07, 0.075), Vector3(0.42, y, 0), Look.metal(0.6))
		Look.ball(leaf, 0.035, Vector3(0.78, 1.05, 0.05), Look.metal(0.3))
		Look.ball(leaf, 0.035, Vector3(0.78, 1.05, -0.05), Look.metal(0.3))


func _window(middle: Vector3, size: Callable, tall: float) -> void:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.albedo_color = Color(Look.color("window"), 0.13)
		_glass.roughness = 0.08
		_glass.emission_enabled = true
		_glass.emission = Look.color("window")
	var y := SILL + tall * 0.5
	var pane := Look.box(self, size.call(1.0, tall, 0.02), middle + Vector3(0, y, 0), _glass)
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bar := Look.surface("dark_wood") if not Models.tech() else Look.metal(0.4)
	Look.box(_still, size.call(0.05, tall, 0.06), middle + Vector3(0, y, 0), bar)
	if not Models.tech():
		Look.box(_still, size.call(1.0, 0.05, 0.06), middle + Vector3(0, y + 0.12, 0), bar)


## Beams along a piece of wall (or light strips, when the theme has some).
func _timber(i0: int, i1: int, line: int, side: Vector2i, along_x: bool) -> void:
	var wood := Look.surface("dark_wood")
	var strips: Array = Look.theme.get("strips", [])
	var c := _cell(i0, line, along_x)
	var outside := _is_outside(at(c.x + side.x, c.y + side.y))
	var length := float(i1 - i0)
	var size := func(a: float, y: float, t: float) -> Vector3: return Vector3(a, y, t) if along_x else Vector3(t, y, a)
	var middle := i0 + length * 0.5
	Look.box(_still, size.call(length, 0.2, 0.1), _face(middle, line, side, along_x, HEIGHT - 0.1, 0.03), wood)
	if not strips.is_empty():
		Look.box(_still, size.call(length, 0.035, 0.035), _face(middle, line, side, along_x, HEIGHT - 0.24, 0.07), Look.glowing(Look.pick("strips", 1 if outside else line + int(along_x)), 2.6))
	# The ledge stops at doors.
	var from := i0
	for i in range(i0, i1 + 1):
		var cell := _cell(i, line, along_x)
		if i == i1 or at(cell.x, cell.y) == "D":
			if i > from:
				Look.box(_still, size.call(float(i - from), 0.07, 0.16), _face((from + i) * 0.5, line, side, along_x, BASE + 0.03, 0.03), wood)
			from = i + 1
	for i in range(i0, i1 + 1):
		var here := _cell(i, line, along_x)
		var left := _cell(i - 1, line, along_x)
		var free := (i == i1 or at(here.x, here.y) == "#") and (i == i0 or at(left.x, left.y) == "#")
		if free and (i == i0 or i == i1 or (i - i0) % 3 == 0):
			Look.box(_still, size.call(0.17, HEIGHT - BASE, 0.1), _face(clampf(i, i0 + 0.085, i1 - 0.085), line, side, along_x, (HEIGHT + BASE) * 0.5, 0.02), wood)


func _build_roof() -> void:
	if _building.size == Vector2i.ZERO:
		return
	var x0 := float(_building.position.x)
	var z0 := float(_building.position.y)
	var x1 := float(_building.end.x)
	var z1 := float(_building.end.y)
	_quad("ceiling", Vector3(x0, HEIGHT, z0), Vector3(x1, HEIGHT, z0), Vector3(x1, HEIGHT, z1), Vector3(x0, HEIGHT, z1))
	var x := x0 + 3.0
	while x < x1 - 1.0:
		Look.box(_still, Vector3(0.22, 0.26, z1 - z0 - 1.0), Vector3(x, HEIGHT - 0.12, (z0 + z1) * 0.5), Look.surface("dark_wood", true))
		x += 3.0
	var over := 0.7
	if Look.theme.get("roof_shape", "gable") == "flat":
		_floor("roof", x0 - 0.15, z0 - 0.15, x1 + 0.15, z1 + 0.15, HEIGHT + 0.5)
		for edge: Array in [[x0, z0, x1, z0], [x0, z1, x1, z1], [x0, z0, x0, z1], [x1, z0, x1, z1]]:
			var size := Vector3(maxf(0.3, edge[2] - edge[0] + 0.3), 1.0, maxf(0.3, edge[3] - edge[1] + 0.3))
			Look.box(_still, size, Vector3((edge[0] + edge[2]) * 0.5, HEIGHT + 0.5, (edge[1] + edge[3]) * 0.5), Look.surface("dark_wood"))
			Look.box(_still, Vector3(size.x + 0.04, 0.05, size.z + 0.04), Vector3((edge[0] + edge[2]) * 0.5, HEIGHT + 0.9, (edge[1] + edge[3]) * 0.5), Look.glowing(Look.pick("strips", 0), 2.4))
		for i in 3:
			Look.box(_still, Vector3(1.4, 0.9, 1.1), Vector3(x0 + 4.0 + i * 5.5, HEIGHT + 0.95, (z0 + z1) * 0.5 - 1.5), Look.surface("wall_base"))
			Look.tube(_still, 0.4, 0.4, 0.1, Vector3(x0 + 4.0 + i * 5.5, HEIGHT + 1.45, (z0 + z1) * 0.5 - 1.5), Look.metal(0.5))
		return
	var base := HEIGHT + 0.16 # Above the beams of the walls.
	var ridge := base + (z1 - z0) * 0.42
	var mid := (z0 + z1) * 0.5
	var low := base - over * (ridge - base) / (z1 - mid)
	_quad("roof", Vector3(x0 - over, low, z1 + over), Vector3(x1 + over, low, z1 + over), Vector3(x1 + over, ridge, mid), Vector3(x0 - over, ridge, mid))
	_quad("roof", Vector3(x1 + over, low, z0 - over), Vector3(x0 - over, low, z0 - over), Vector3(x0 - over, ridge, mid), Vector3(x1 + over, ridge, mid))
	# Underside, and the triangles at both ends.
	_quad("ceiling", Vector3(x1 + over, low - 0.02, z1 + over), Vector3(x0 - over, low - 0.02, z1 + over), Vector3(x0 - over, ridge - 0.02, mid), Vector3(x1 + over, ridge - 0.02, mid))
	_quad("ceiling", Vector3(x0 - over, low - 0.02, z0 - over), Vector3(x1 + over, low - 0.02, z0 - over), Vector3(x1 + over, ridge - 0.02, mid), Vector3(x0 - over, ridge - 0.02, mid))
	for side: Array in [[x0, z0, z1], [x1, z1, z0]]:
		_quad("wall", Vector3(side[0], HEIGHT, side[1]), Vector3(side[0], HEIGHT, side[2]), Vector3(side[0], base, side[2]), Vector3(side[0], base, side[1]))
		_quad("wall", Vector3(side[0], base, side[1]), Vector3(side[0], base, side[2]), Vector3(side[0], ridge - 0.05, mid), Vector3(side[0], ridge - 0.05, mid))
	for end: float in [x0, x1]:
		Look.box(_still, Vector3(0.14, ridge - HEIGHT, 0.2), Vector3(end, (ridge + HEIGHT) * 0.5, mid), Look.surface("dark_wood"))
		Look.box(_still, Vector3(0.14, 0.2, (z1 - z0) * 0.5), Vector3(end, (ridge + HEIGHT) * 0.5, mid), Look.surface("dark_wood"))


func _build_spots() -> void:
	for z in depth:
		var x := 0
		while x < width:
			var c := at(x, z)
			if not _legend.has(c):
				x += 1
				continue
			var end := x + 1
			while at(end, z) == c:
				end += 1
			var spot: Dictionary = _legend[c]
			var place := Node3D.new()
			place.position = Vector3((x + end) * 0.5, 0, z + 0.5)
			# Turned towards the free side.
			for turn: Array in [[0, 1, 0.0], [0, -1, PI], [1, 0, PI / 2], [-1, 0, -PI / 2]]:
				if at(x + turn[0], z + turn[1]) == ".":
					place.rotation.y = turn[2]
					break
			_still.add_child(place)
			match spot.get("spot", ""):
				"station":
					Models.station(place, spot.get("id", ""))
					_solid(x + 0.05, z, end - 0.05, z + 0.85, 0.0, 1.6)
				"counter":
					Models.counter(place, end - x)
					_solid(x, z + 0.2, end, z + 0.8, 0.0, 1.05)
				"ledger":
					Models.counter(place, end - x)
					Models.ledger(place)
					_solid(x, z + 0.2, end, z + 0.8, 0.0, 1.05)
				"fireplace":
					Models.fireplace(place, end - x)
					_solid(x, z, end, z + 1.0, 0.0, HEIGHT)
					if not Models.tech():
						var top := HEIGHT + _building.size.y * 0.42 + 0.9
						Look.box(_still, Vector3(1.1, top - HEIGHT, 0.8), Vector3((x + end) * 0.5, (top + HEIGHT) * 0.5, z + 0.3), Look.surface("wall_base"))
						Models.smoke(self, Vector3((x + end) * 0.5, top, z + 0.3), Color(0.75, 0.75, 0.78, 0.22), 1.4, 22, 7.0, 0.8)
			x = end


## Every table drawn on the map is built now and hidden: the server says which ones exist.
func _build_tables() -> void:
	var seen := {}
	for z in depth:
		for x in width:
			if at(x, z) != "T" or seen.has(Vector2i(x, z)):
				continue
			var box := Rect2i(x, z, 1, 1)
			var todo: Array[Vector2i] = [Vector2i(x, z)]
			var chairs: Array[Array] = []
			seen[todo[0]] = true
			while not todo.is_empty():
				var c: Vector2i = todo.pop_back()
				box = box.merge(Rect2i(c, Vector2i.ONE))
				for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var n := c + side
					if at(n.x, n.y) == "T" and not seen.has(n):
						seen[n] = true
						todo.append(n)
					elif at(n.x, n.y) == "o":
						chairs.append([n, atan2(side.x, side.y)])
			var node := Node3D.new()
			var middle := Rect2(box).get_center()
			node.position = Vector3(middle.x, 0, middle.y)
			Models.table(node, box.size)
			for chair: Array in chairs:
				Models.chair(node, Vector3(chair[0].x + 0.5, 0, chair[0].y + 0.5) - node.position, chair[1])
			Look.bake(node)
			var body := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var solid := BoxShape3D.new()
			solid.size = Vector3(box.size.x - 0.2, 0.8, box.size.y - 0.2)
			shape.shape = solid
			shape.position.y = 0.4
			body.add_child(shape)
			node.add_child(body)
			add_child(node)
			_tables[Vector2(middle)] = node
	refresh_tables([])


func refresh_tables(entities: Array) -> void:
	var owned := {}
	for e: Dictionary in entities:
		if e.k == "table":
			owned[Vector2(e.p[0], e.p[2])] = true
	for place: Vector2 in _tables:
		_show_table(_tables[place], owned.has(place))


func show_all_tables() -> void:
	for place: Vector2 in _tables:
		_show_table(_tables[place], true)


func _show_table(node: Node3D, shown: bool) -> void:
	node.visible = shown
	node.process_mode = Node.PROCESS_MODE_INHERIT if shown else Node.PROCESS_MODE_DISABLED


## Trees or towers, as far as the eye can see.
func _build_horizon() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var count := int(Config.num("gfx.trees"))
	var towers: bool = Look.theme.get("tree", "round") == "tower"
	var variants: Array = Look.theme.get("leaves", ["#446633"])
	var places: Array[Array] = []
	for v in variants.size():
		places.append([])
	var street := -1
	for z in depth:
		if at(0, z) == "=":
			street = z if street < 0 else street
	var tries := 0
	var placed := 0
	while placed < count and tries < count * 20:
		tries += 1
		var size := Vector3(rng.randf_range(7, 15), rng.randf_range(12, 55), rng.randf_range(7, 15)) if towers else Vector3.ONE * rng.randf_range(0.9, 2.1)
		var reach := 62.0
		# Half of them near the map, where they can be seen.
		if tries % 2 == 0 and not towers:
			reach = 16.0
		var x := rng.randf_range(-reach, width + reach)
		var z := rng.randf_range(-reach, depth + reach)
		var clear := maxf(size.x, size.z) * 0.5 + 0.5 if towers else 1.8
		if x > -clear - 1 and x < width + clear + 1 and z > -clear and z < depth + clear:
			continue
		if street >= 0 and z > street - clear - 1 and z < street + 2 + clear + 1:
			continue
		placed += 1
		var turn := Basis(Vector3.UP, rng.randf() * TAU) if not towers else Basis.IDENTITY
		places[placed % variants.size()].append(Transform3D(turn.scaled(size), Vector3(x, size.y * 0.5 if towers else -0.05, z)))
	for v in variants.size():
		if places[v].is_empty():
			continue
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = BoxMesh.new() if towers else Models.tree(Color(str(variants[v])))
		many.instance_count = places[v].size()
		for i in places[v].size():
			many.set_instance_transform(i, places[v][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		if towers:
			node.material_override = Look.patterned("windows", Color(str(variants[v])), Color(str(variants[v])).darkened(0.5), 0.6)
		add_child(node)


func _build_weather() -> void:
	if Look.theme.get("weather", "none") != "rain" or Config.num("gfx.particles") <= 0.0:
		return
	var rain := GPUParticles3D.new()
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(width * 0.5 + 12, 0.5, depth * 0.5 + 12)
	m.direction = Vector3(0.06, -1, 0)
	m.spread = 1.0
	m.initial_velocity_min = 15.0
	m.initial_velocity_max = 18.0
	m.gravity = Vector3.ZERO
	m.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	rain.process_material = m
	var drop := QuadMesh.new()
	drop.size = Vector2(0.012, 0.55)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(0.75, 0.85, 1.0, 0.22)
	look.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	drop.material = look
	rain.draw_pass_1 = drop
	rain.amount = int(2600 * Config.num("gfx.particles"))
	rain.lifetime = 1.1
	rain.preprocess = 1.1
	rain.position = Vector3(width * 0.5, 16, depth * 0.5)
	rain.visibility_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 40, 120))
	add_child(rain)
	var shelter := GPUParticlesCollisionBox3D.new()
	shelter.size = Vector3(_building.size.x, HEIGHT + 1.0, _building.size.y)
	shelter.position = Vector3(Rect2(_building).get_center().x, (HEIGHT + 1.0) * 0.5, Rect2(_building).get_center().y)
	add_child(shelter)


# ---- Light -------------------------------------------------------------------------------------------------------

func _build_environment() -> void:
	_sky.shader = preload("res://shaders/sky.gdshader")
	_sky.set_shader_parameter("noise", Look.noise())
	_sky.set_shader_parameter("clouds", 1.0 if Look.theme.get("weather", "none") == "rain" else 0.6)
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	_environment.tonemap_white = 6.0
	_environment.ssao_radius = 0.9
	_environment.ssao_intensity = 2.4
	_environment.glow_hdr_threshold = 1.0
	_environment.glow_bloom = 0.04
	_environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT if not Models.tech() else Environment.GLOW_BLEND_MODE_SCREEN
	_environment.ssr_max_steps = 48
	_environment.fog_enabled = true # The ground meets the sky softly.
	_environment.fog_mode = Environment.FOG_MODE_DEPTH
	_environment.fog_depth_begin = 24.0
	_environment.fog_depth_end = 105.0
	_environment.fog_depth_curve = 0.8
	_environment.fog_sky_affect = 0.0
	_environment.volumetric_fog_length = 48.0
	_environment.volumetric_fog_anisotropy = 0.35
	var node := WorldEnvironment.new()
	node.environment = _environment
	add_child(node)
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_max_distance = 60.0
	_sun.directional_shadow_split_1 = 0.12
	_sun.directional_shadow_split_2 = 0.3
	_sun.directional_shadow_split_3 = 0.55
	_sun.shadow_blur = 1.6
	_sun.light_volumetric_fog_energy = 1.6
	add_child(_sun)

	# Shiny floors reflect the room and not the sky that is above the roof.
	var probe := ReflectionProbe.new()
	probe.size = Vector3(_building.size.x, HEIGHT + 0.2, _building.size.y)
	probe.position = Vector3(Rect2(_building).get_center().x, HEIGHT * 0.5, Rect2(_building).get_center().y)
	probe.interior = true
	probe.box_projection = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	probe.max_distance = 30.0
	add_child(probe)


func apply_settings() -> void:
	_environment.tonemap_exposure = Config.num("gfx.brightness") * 1.1
	_environment.ssao_enabled = Config.on("gfx.ssao")
	_environment.glow_enabled = Config.num("gfx.glow") > 0.0
	_environment.glow_intensity = Config.num("gfx.glow")
	_environment.ssr_enabled = Config.on("gfx.reflections") and Models.tech()
	_environment.volumetric_fog_enabled = Config.on("gfx.fog")
	_sun.shadow_enabled = Config.on("gfx.shadows")
	var left := int(Config.num("gfx.small_lights"))
	for l: OmniLight3D in find_children("*", "OmniLight3D", true, false):
		l.shadow_enabled = l.get_meta("shadows", false) and Config.on("gfx.shadows")
		if l.is_in_group("small_lights"):
			left -= 1
			l.visible = left >= 0
	_hour = -1.0


func set_hour(hour: float) -> void:
	hour = fposmod(hour, 24.0)
	if absf(hour - _hour) < 0.04:
		return
	_hour = hour
	var sky: Dictionary = Look.theme.get("sky", {})
	var night := clampf(smoothstep(19.4, 21.6, hour) + 1.0 - smoothstep(5.0, 7.0, hour), 0.0, 1.0)
	var dusk := (smoothstep(16.8, 19.2, hour) if hour > 12.0 else 1.0 - smoothstep(7.0, 9.0, hour)) * (1.0 - night)
	var mix := func(key: String) -> Color:
		return Color(str(sky.day[key])).lerp(Color(str(sky.dusk[key])), dusk).lerp(Color(str(sky.night[key])), night)
	var amount := func(key: String) -> float:
		return lerpf(lerpf(sky.day[key], sky.dusk[key], dusk), sky.night[key], night)
	_sky.set_shader_parameter("top", mix.call("top"))
	_sky.set_shader_parameter("horizon", mix.call("horizon"))
	_sky.set_shader_parameter("night", night)
	_sky.set_shader_parameter("drift", hour * 0.004)
	_environment.fog_light_color = mix.call("horizon")
	_environment.ambient_light_color = mix.call("ambient")
	_environment.ambient_light_energy = amount.call("ambient_energy") * 0.8
	var fog: Dictionary = Look.theme.get("fog", {})
	_environment.volumetric_fog_density = fog.get("density", 0.01)
	_environment.volumetric_fog_albedo = Color(0.85, 0.85, 0.88)
	_environment.volumetric_fog_emission = Color(str(fog.get("color", "#222222"))) * 0.10
	_sun.light_color = mix.call("sun")
	_sun.light_energy = amount.call("energy")
	# The sun rises in the east (+X), passes over the street side (+Z) and sets in the west. At night it plays the moon.
	var t := clampf((hour - 5.5) / 15.0, 0.0, 1.0)
	var height := sin(t * PI) * 0.95 + 0.1
	if night > 0.6:
		t = 0.35
		height = 0.8
	_sun.look_at_from_position(Vector3(cos(t * PI) * 1.3, height, 0.75), Vector3.ZERO)
	for l: OmniLight3D in find_children("*", "OmniLight3D", true, false):
		if l.is_in_group("outside_lights"):
			l.light_energy = l.get_meta("energy") * clampf(night + dusk * 0.8, 0.0, 1.0)
	if _glass != null:
		_glass.emission_energy_multiplier = 0.25 * clampf(night + dusk * 0.5, 0.0, 1.0)


## Fires breathe a little. Set "comfort.flicker" to 0 to stop them.
func _process(_delta: float) -> void:
	var f := Config.num("comfort.flicker")
	var t := Time.get_ticks_msec() * 0.001
	for l: OmniLight3D in get_tree().get_nodes_in_group("fire_lights"):
		l.light_energy = l.get_meta("energy") * (1.0 + f * 0.10 * (sin(t * 9.0) * 0.5 + sin(t * 23.0 + 1.0) * 0.3 + sin(t * 3.1) * 0.4))
