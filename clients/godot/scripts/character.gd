class_name Character
extends Node3D
## A person: guest, employee or another player. The server only says what they look like and what they do.

var info := {}            ## Last description received from the server.
var goal := Vector3.ZERO
var goal_yaw := 0.0

var _look := {}
var _body := Node3D.new() # Everything that moves with the hips.
var _head := Node3D.new()
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _hand := Node3D.new()
var _name: Label3D
var _speech: Label3D
var _bubble: MeshInstance3D
var _order := Node3D.new()
var _shown_order := ""
var _shown_hand := "?"
var _sit := 0.0
var _hold := 0.0
var _walk := 0.0
var _speed := 0.0
var _seed := randf() * 10.0


func setup(look: Dictionary) -> void:
	_look = look
	var skin := _paint("skin", "#d9a074")
	var top := _paint("top", "#556688")
	var bottom := _paint("bottom", "#333344")
	var shoes := Look.flat(Color("#2a201a"), 0.7)
	var wide: float = look.get("width", 1.0)
	add_child(_body)

	# Legs: thigh and shin, so that people can really sit.
	for side: float in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(side * 0.1 * wide, 0.8, 0)
		_body.add_child(hip)
		Look.pill(hip, 0.085, 0.48, Vector3(0, -0.2, 0), bottom)
		var knee := Node3D.new()
		knee.position = Vector3(0, -0.4, 0)
		hip.add_child(knee)
		Look.pill(knee, 0.07, 0.44, Vector3(0, -0.19, 0), bottom)
		Look.box(knee, Vector3(0.12, 0.08, 0.24), Vector3(0, -0.36, -0.045), shoes)
		_legs.append(hip)
		_shins.append(knee)

	# Chest.
	Look.pill(_body, 0.2, 0.66, Vector3(0, 1.08, 0), top, Vector3.ZERO, Vector3(1.08 * wide, 1, 0.8))
	if look.get("robe", false):
		Look.tube(_body, 0.34, 0.2, 0.82, Vector3(0, 0.47, 0), top)
		Look.tube(_body, 0.345, 0.345, 0.03, Vector3(0, 0.08, 0), Look.flat(Color("#c9a13a"), 0.5))
	else:
		Look.tube(_body, 0.19 * wide, 0.2 * wide, 0.12, Vector3(0, 0.83, 0), bottom, Vector3.ZERO, 14).scale.z = 0.8
		Look.tube(_body, 0.212 * wide, 0.212 * wide, 0.05, Vector3(0, 0.9, 0), Look.flat(Color("#4a2f1c"), 0.6), Vector3.ZERO, 14).scale.z = 0.8
	if look.has("apron"):
		Look.box(_body, Vector3(0.34 * wide, 0.62, 0.03), Vector3(0, 0.86, -0.175), _paint("apron", "#b5482f"))
		Look.box(_body, Vector3(0.22 * wide, 0.3, 0.03), Vector3(0, 1.2, -0.168), _paint("apron", "#b5482f"))
	if look.has("cape"):
		Look.box(_body, Vector3(0.46 * wide, 0.95, 0.035), Vector3(0, 0.9, 0.2), _paint("cape", "#6b2230"), Vector3(-7, 0, 0))
	if look.has("strip"):
		var glow := Look.glowing(Color(str(look.strip)), 2.2)
		Look.tube(_body, 0.218 * wide, 0.218 * wide, 0.022, Vector3(0, 1.12, 0), glow, Vector3.ZERO, 14).scale.z = 0.82
		Look.box(_body, Vector3(0.02, 0.28, 0.01), Vector3(0, 1.24, -0.162), glow)

	# Arms.
	for side: float in [-1.0, 1.0]:
		var shoulder := Node3D.new()
		shoulder.position = Vector3(side * 0.255 * wide, 1.3, 0)
		_body.add_child(shoulder)
		Look.pill(shoulder, 0.06, 0.36, Vector3(0, -0.13, 0), top)
		Look.pill(shoulder, 0.048, 0.3, Vector3(0, -0.36, 0), skin)
		Look.ball(shoulder, 0.058, Vector3(0, -0.5, 0), skin)
		_arms.append(shoulder)
	_arms[1].add_child(_hand)
	_hand.position = Vector3(0, -0.52, -0.06)
	_hand.rotation.x = -PI / 2

	_build_head(skin)
	for part: Node3D in [_body, _head] + _arms + _legs + _shins:
		Look.join(part)
	scale = Vector3.ONE * float(look.get("height", 1.0))

	_name = Look.label(self, "", Vector3(0, 1.98, 0), 40)
	_speech = Look.label(self, "", Vector3(0, 2.1, 0), 40, Color("#fff6df"))
	for text: Label3D in [_name, _speech]:
		text.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_bubble = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.44, 0.44)
	_bubble.mesh = quad
	_bubble.position.y = 2.36
	_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ring.gdshader")
	_bubble.material_override = m
	_bubble.visible = false
	add_child(_bubble)
	_order.position = _bubble.position
	add_child(_order)


func _paint(key: String, fallback: String) -> Material:
	return Look.flat(Color(str(_look.get(key, fallback))), 0.85)


func _build_head(skin: Material) -> void:
	_head.position = Vector3(0, 1.43, 0)
	_body.add_child(_head)
	Look.tube(_head, 0.07, 0.065, 0.12, Vector3(0, 0.01, 0), skin, Vector3.ZERO, 10)
	Look.ball(_head, 0.165, Vector3(0, 0.185, 0), skin, Vector3(0.95, 1.08, 1))
	Look.ball(_head, 0.03, Vector3(0, 0.165, -0.165), skin, Vector3(0.9, 1, 1.2))
	for side: float in [-1.0, 1.0]:
		Look.ball(_head, 0.035, Vector3(side * 0.16, 0.18, 0.01), skin, Vector3(0.5, 1, 0.8))
		if not _look.has("visor"):
			Look.ball(_head, 0.026, Vector3(side * 0.062, 0.205, -0.14), Look.flat(Color("#fbf7ee"), 0.4), Vector3(1, 1.15, 0.6))
			Look.ball(_head, 0.015, Vector3(side * 0.062, 0.205, -0.155), Look.flat(Color("#1c1512"), 0.2))
			Look.box(_head, Vector3(0.055, 0.012, 0.012), Vector3(side * 0.062, 0.25, -0.15), _paint("hair", "#3a2a1c"), Vector3(0, 0, side * -6))
	Look.box(_head, Vector3(0.06, 0.01, 0.01), Vector3(0, 0.1, -0.15), Look.flat(Color("#8a4a3c"), 0.8))
	var hair := _paint("hair", "#3a2a1c")
	var hat: String = str(_look.get("hat", "none"))
	if hat != "antenna" and hat != "mohawk":
		Look.ball(_head, 0.176, Vector3(0, 0.205, 0.022), hair, Vector3(0.98, 1.04, 0.98), true)
		Look.ball(_head, 0.15, Vector3(0, 0.16, 0.06), hair, Vector3(1, 1, 0.8))
	if _look.get("beard", false):
		Look.ball(_head, 0.12, Vector3(0, 0.07, -0.075), hair, Vector3(1.05, 1.25, 0.75))
		Look.box(_head, Vector3(0.12, 0.025, 0.02), Vector3(0, 0.125, -0.165), hair)
	if _look.has("visor"):
		Look.box(_head, Vector3(0.3, 0.06, 0.06), Vector3(0, 0.21, -0.125), Look.glowing(Color(str(_look.visor)), 2.4))
		Look.box(_head, Vector3(0.34, 0.075, 0.16), Vector3(0, 0.21, -0.03), Look.flat(Color("#171a26"), 0.4))
	match hat:
		"straw":
			Look.tube(_head, 0.32, 0.3, 0.02, Vector3(0, 0.29, 0), Look.flat(Color("#d9bd72"), 1.0))
			Look.tube(_head, 0.17, 0.14, 0.13, Vector3(0, 0.36, 0), Look.flat(Color("#d9bd72"), 1.0))
			Look.tube(_head, 0.172, 0.168, 0.03, Vector3(0, 0.315, 0), Look.flat(Color("#7a2f2b"), 1.0))
		"cap", "feather":
			var cloth := _paint("top", "#556688")
			Look.ball(_head, 0.19, Vector3(0, 0.25, 0.01), cloth, Vector3(1, 0.75, 1), true)
			Look.box(_head, Vector3(0.24, 0.018, 0.14), Vector3(0, 0.258, -0.2), cloth)
			if hat == "feather":
				Look.tube(_head, 0.018, 0.004, 0.34, Vector3(0.15, 0.42, 0.06), Look.flat(Color("#f0ead8"), 0.9), Vector3(20, 0, -25), 6)
		"helmet":
			Look.ball(_head, 0.2, Vector3(0, 0.22, 0), Look.metal(0.35), Vector3(1, 1, 1), true)
			Look.ring(_head, 0.18, 0.215, Vector3(0, 0.225, 0), Look.flat(Color("#b8863a"), 0.35, 0.8))
			for side: float in [-1.0, 1.0]:
				Look.tube(_head, 0.035, 0.004, 0.2, Vector3(side * 0.22, 0.36, 0), Look.flat(Color("#efe6cf"), 0.6), Vector3(0, 0, side * -28), 8)
		"hood":
			Look.ball(_head, 0.21, Vector3(0, 0.2, 0.045), _paint("top", "#334455"), Vector3(1, 1.12, 0.95))
		"wizard":
			Look.tube(_head, 0.33, 0.31, 0.02, Vector3(0, 0.285, 0), _paint("top", "#3a2f7a"))
			Look.tube(_head, 0.18, 0.02, 0.5, Vector3(0.02, 0.53, 0.03), _paint("top", "#3a2f7a"), Vector3(7, 0, -6))
			Look.tube(_head, 0.183, 0.175, 0.035, Vector3(0, 0.31, 0), Look.flat(Color("#c9a13a"), 0.4))
		"crown":
			Look.tube(_head, 0.15, 0.165, 0.07, Vector3(0, 0.36, 0), Look.flat(Color("#e0b040"), 0.25, 0.9))
			for i in 6:
				Look.tube(_head, 0.02, 0.002, 0.07, Vector3(cos(i * TAU / 6) * 0.155, 0.42, sin(i * TAU / 6) * 0.155), Look.flat(Color("#e0b040"), 0.25, 0.9), Vector3.ZERO, 6)
		"scarf":
			Look.ball(_head, 0.188, Vector3(0, 0.215, 0.02), _paint("apron", "#b5482f"), Vector3(1, 1.02, 1), true)
		"mohawk":
			for i in 6:
				Look.box(_head, Vector3(0.03, 0.16 - absf(i - 2.5) * 0.015, 0.06), Vector3(0, 0.40 - absf(i - 2.2) * 0.022, -0.1 + i * 0.05), hair)
		"antenna":
			Look.tube(_head, 0.006, 0.006, 0.16, Vector3(0.1, 0.4, 0), Look.metal(), Vector3.ZERO, 6)
			Look.ball(_head, 0.02, Vector3(0.1, 0.49, 0), Look.glowing(Color(str(_look.get("strip", "#26e0d2"))), 3.0))


func update(new_info: Dictionary, items: Dictionary) -> void:
	info = new_info
	var p: Array = info.p
	goal = Vector3(p[0], p[1], p[2])
	goal_yaw = info.r
	_speech.text = Config.t("ui.says", {"text": info.says}) if info.has("says") else ""
	_bubble.visible = info.has("order")
	if info.has("order"):
		(_bubble.material_override as ShaderMaterial).set_shader_parameter("left", info.get("left", 1.0))
	var order := str(info.get("order", ""))
	if order != _shown_order:
		_shown_order = order
		for old in _order.get_children():
			old.queue_free()
		if items.has(order):
			Look.without_shadow(Models.item(_order, items[order], Vector3(0, -0.13, 0), 1.75 / scale.y))
	var held: Array = info.get("carry", [info.item] if info.has("item") else [])
	if str(held) != _shown_hand:
		_shown_hand = str(held)
		for old in _hand.get_children():
			old.queue_free()
		for i in held.size():
			if items.has(held[i]):
				Models.item(_hand, items[held[i]], Vector3(0.13 * (i % 2) - 0.065 * mini(1, held.size() - 1), 0.14 * int(i / 2.0), 0), 1.0)


func _process(delta: float) -> void:
	var k := 1.0 - exp(-delta * Config.num("net.smoothing"))
	var before := position
	position = goal if position.distance_to(goal) > 4.0 else position.lerp(goal, k)
	rotation.y = lerp_angle(rotation.y, goal_yaw, k)
	_speed = lerpf(_speed, Vector2(position.x - before.x, position.z - before.z).length() / maxf(delta, 0.001), k)

	var t := Time.get_ticks_msec() * 0.001 + _seed
	_sit = move_toward(_sit, 1.0 if info.get("sit", false) else 0.0, delta * 4.0)
	_hold = move_toward(_hold, 1.0 if _shown_hand != "[]" and _shown_hand != "?" else 0.0, delta * 4.0)
	_walk += _speed * delta * 4.6
	var stride := clampf(_speed / 2.0, 0.0, 1.0) * (1.0 - _sit)
	for i in 2:
		var phase := _walk + i * PI
		_legs[i].rotation.x = lerpf(sin(phase) * 0.65 * stride, 1.5, _sit)
		_shins[i].rotation.x = lerpf(-maxf(0.0, cos(phase)) * 0.9 * stride, -1.45, _sit)
		_arms[i].rotation.x = lerpf(-sin(phase) * 0.55 * stride + sin(t * 1.3 + i) * 0.03, 0.45, _sit)
		_arms[i].rotation.z = (0.10 + 0.02 * sin(t * 1.3)) * (1.0 if i == 1 else -1.0)
	# What is in the right hand stays upright; from time to time, people drink or eat it.
	var sip := maxf(0.0, sin(t * 0.9)) ** 6 * _sit
	_arms[1].rotation.x = lerpf(_arms[1].rotation.x, lerpf(1.15, 2.15, sip), _hold)
	_hand.rotation.x = -_arms[1].rotation.x + sip * 0.6
	_body.position.y = lerpf(absf(sin(_walk)) * 0.035 * stride + sin(t * 1.7) * 0.004, -0.27, _sit)
	_head.rotation = Vector3(sin(t * 0.7) * 0.05 + sip * 0.12, sin(t * 0.43) * 0.22, 0)

	var camera := get_viewport().get_camera_3d()
	var distance := camera.global_position.distance_to(_head.global_position) if camera != null else 99.0
	_speech.visible = _speech.text != "" and distance < 12.0
	_speech.position.y = 2.7 if _bubble.visible else 2.1
	_name.visible = Config.on("hud.names") and distance < Config.num("hud.names_distance") and not _bubble.visible and not _speech.visible
	# Readable from afar, discreet up close. What a person does is only written for those who come near.
	_name.pixel_size = clampf(distance * 0.00075, 0.0005, 0.0034)
	_speech.pixel_size = clampf(distance * 0.00085, 0.0005, 0.0042)
	_name.text = str(info.get("label", "")) + (("\n" + str(info.sub)) if info.has("sub") and distance < 3.5 else "")
	var size := clampf(distance * 0.3, 0.3, 1.0)
	_bubble.scale = Vector3.ONE * size
	_order.scale = Vector3.ONE * size
	_order.rotation.y += delta * 1.2
