class_name PlayerView
extends CharacterBody3D
## The eyes, the legs and the hands of the person playing. Speeds and heights come from the server ("you").

## Keys by their place on the keyboard, so that ZQSD and WASD both work without any setting.
const KEYS := {
	"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT], "jump": [KEY_SPACE],
}

var you := {}             ## Last values received: speed, sprint, jump, gravity, reach, eye, carry.
var free := false         ## False when a window is open: the body stops, the world does not.
var camera := Camera3D.new()

var _yaw := 0.0
var _pitch := 0.0
var _running := false
var _steps := 0.0
var _hands := Node3D.new()
var _tray := Node3D.new()
var _shown := "?"
var _sway := Vector2.ZERO
var _raise := 0.0


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.26
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.86
	add_child(shape)
	floor_max_angle = deg_to_rad(50)
	camera.near = 0.04
	camera.far = 260.0
	add_child(camera)
	camera.add_child(_hands)
	_hands.add_child(_tray)
	_build_hands()


## Players know the horizontal angle of a 16:9 screen; Godot wants the vertical one. Wider screens then see more, not less.
static func vertical(horizontal: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(horizontal) * 0.5) * 9.0 / 16.0))


func place(at: Vector3, yaw := NAN) -> void:
	position = at
	velocity = Vector3.ZERO
	if not is_nan(yaw):
		_yaw = yaw


func yaw() -> float:
	return _yaw


func pitch() -> float:
	return _pitch


func look(yaw_degrees: float, pitch_degrees: float) -> void:
	_yaw = deg_to_rad(yaw_degrees)
	_pitch = deg_to_rad(pitch_degrees)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and free and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var move: Vector2 = event.relative * 0.0022 * Config.num("input.mouse_sensitivity")
		_yaw = wrapf(_yaw - move.x, -PI, PI)
		_pitch = clampf(_pitch - move.y * (-1.0 if Config.on("input.invert_y") else 1.0), -1.5, 1.5)
		_sway += move
	elif event is InputEventKey and event.pressed and not event.echo and free and Config.on("input.toggle_sprint"):
		if event.physical_keycode in KEYS.sprint:
			_running = not _running


func _held(action: String) -> bool:
	return free and KEYS[action].any(func(k: Key) -> bool: return Input.is_physical_key_pressed(k))


func _physics_process(delta: float) -> void:
	var wish := Vector2(float(_held("right")) - float(_held("left")), float(_held("back")) - float(_held("forward"))).limit_length()
	if wish == Vector2.ZERO:
		_running = false
	var speed: float = you.get("speed", 4.0)
	if _held("sprint") or _running:
		speed *= you.get("sprint", 1.5)
	var target := Basis(Vector3.UP, _yaw) * Vector3(wish.x, 0, wish.y) * speed
	var grip := 14.0 if is_on_floor() else 3.5
	velocity.x = lerpf(velocity.x, target.x, 1.0 - exp(-grip * delta))
	velocity.z = lerpf(velocity.z, target.z, 1.0 - exp(-grip * delta))
	var gravity: float = you.get("gravity", 18.0)
	if is_on_floor() and _held("jump"):
		velocity.y = sqrt(2.0 * gravity * float(you.get("jump", 0.9)))
	else:
		velocity.y -= gravity * delta
	move_and_slide()
	if is_on_floor():
		var before := _steps
		_steps += Vector2(velocity.x, velocity.z).length() * delta
		if int(before / 1.9) != int(_steps / 1.9):
			Sfx.play("step", 0.5)


func _process(delta: float) -> void:
	var bob := Config.num("camera.bob") * clampf(Vector2(velocity.x, velocity.z).length() / 4.0, 0.0, 1.5) * (1.0 if is_on_floor() else 0.0)
	var phase := _steps * PI / 1.9
	camera.position = Vector3(0, float(you.get("eye", 1.65)) + sin(phase * 2.0) * 0.022 * bob, 0)
	camera.rotation = Vector3(_pitch, _yaw, 0)
	camera.position += camera.basis.x * sin(phase) * 0.014 * bob
	camera.fov = vertical(Config.num("gfx.fov"))

	var sway := Config.num("camera.hands_sway")
	_sway = _sway.lerp(Vector2.ZERO, 1.0 - exp(-9.0 * delta))
	var carried: Array = you.get("carry", [])
	_raise = move_toward(_raise, 1.0 if not carried.is_empty() else 0.0, delta * 5.0)
	_hands.position = Vector3(0.24 - _sway.x * 0.35 * sway + sin(phase) * 0.008 * bob, -0.50 + 0.25 * _raise + _sway.y * 0.25 * sway - absf(sin(phase)) * 0.010 * bob, -0.62)
	_hands.rotation = Vector3(-camera.rotation.x * 0.12 * _raise, _sway.x * 0.6 * sway, 0)


func show_carried(items: Dictionary) -> void:
	var carried: Array = you.get("carry", [])
	if str(carried) == _shown:
		return
	_shown = str(carried)
	for old in _tray.get_children():
		old.queue_free()
	if carried.is_empty():
		return
	var wide := 0.135 + 0.018 * maxi(0, carried.size() - 2)
	Look.tube(_tray, wide, wide, 0.012, Vector3.ZERO, Look.metal(0.2) if Models.tech() else Look.flat(Look.color_of("wood").lightened(0.12), 0.5), Vector3.ZERO, 28)
	Look.ring(_tray, wide - 0.008, wide + 0.008, Vector3(0, 0.006, 0), Look.glowing(Look.pick("strips", 0), 1.6) if Models.tech() else Look.flat(Look.color_of("dark_wood"), 0.6))
	for i in carried.size():
		var angle := i * TAU / carried.size() + 0.6
		var away := 0.0 if carried.size() == 1 else wide * 0.52
		if items.has(carried[i]):
			Models.item(_tray, items[carried[i]], Vector3(cos(angle) * away, 0.006, sin(angle) * away), 0.72 if carried.size() < 5 else 0.55)
	for part: GeometryInstance3D in _tray.find_children("*", "GeometryInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_hands() -> void:
	var skin := Look.flat(Color("#e0ac80"), 0.75)
	var sleeve := Look.flat(Color("#26304f") if Models.tech() else Color("#e9dfc8"), 0.9)
	var arm := Node3D.new()
	arm.position = Vector3(0.085, -0.012, 0.105) # The hand holds the edge of the tray, thumb on top.
	arm.rotation_degrees = Vector3(-74, 28, 0)
	_hands.add_child(arm)
	Look.pill(arm, 0.042, 0.3, Vector3(0, -0.20, 0), skin)
	Look.tube(arm, 0.064, 0.055, 0.3, Vector3(0, -0.38, 0), sleeve)
	Look.ball(arm, 0.052, Vector3(0, -0.02, 0), skin, Vector3(1, 1.1, 0.6))
	for i in 4:
		Look.pill(arm, 0.0125, 0.075, Vector3(-0.034 + i * 0.023, 0.045, 0.0), skin, Vector3(8, 0, (1.5 - i) * 6.0))
	Look.pill(arm, 0.0145, 0.085, Vector3(-0.03, 0.02, 0.045), skin, Vector3(-18, 0, 22))
	for part: GeometryInstance3D in arm.get_children():
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
