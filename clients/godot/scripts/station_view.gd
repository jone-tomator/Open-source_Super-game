class_name StationView
extends Node3D
## What changes on a station: the name and price of its dish, the preparation in progress, the portions waiting.

var _label := Look.label(self, "", Vector3(0, 2.02, 0.1), 44)
var _ring := MeshInstance3D.new()
var _ready_items := Node3D.new()
var _shown := -1


func _init() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.4, 0.4)
	_ring.mesh = quad
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ring.gdshader")
	m.set_shader_parameter("bad", Ui.color("accent"))
	m.set_shader_parameter("good", Ui.color("accent"))
	_ring.material_override = m
	_ring.position = Vector3(0, 1.55, 0.35)
	_ring.visible = false
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_ready_items.position = Vector3(0, 1.5, 0.35)
	add_child(_ready_items)


func update(info: Dictionary, items: Dictionary) -> void:
	_label.text = "%s   %s" % [info.get("label", ""), Ui.number(info.get("price", 0.0))]
	_ring.visible = info.has("progress")
	if info.has("progress"):
		(_ring.material_override as ShaderMaterial).set_shader_parameter("left", info.progress)
	var ready: int = info.get("ready", 0)
	if ready == _shown:
		return
	_shown = ready
	for old in _ready_items.get_children():
		old.queue_free()
	for i in mini(ready, 6):
		if items.has(info.item):
			Look.without_shadow(Models.item(_ready_items, items[info.item], Vector3((i - (mini(ready, 6) - 1) * 0.5) * 0.24, 0, 0), 1.5))


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var distance := camera.global_position.distance_to(global_position) if camera != null else 99.0
	_label.visible = distance < 10.0
	_label.pixel_size = clampf(distance * 0.00085, 0.0008, 0.0034)
	# Portions that wait float a little, so that they can be seen from the other side of the counter.
	var t := Time.get_ticks_msec() * 0.001
	for i in _ready_items.get_child_count():
		var item := _ready_items.get_child(i) as Node3D
		item.position.y = sin(t * 2.0 + i) * 0.015
		item.rotation.y = t * 0.8
