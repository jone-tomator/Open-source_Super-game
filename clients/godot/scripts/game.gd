class_name Game
extends Node3D
## One game in progress: turns the messages of the server into a place, people and windows, and sends back what the player does.
## No rule is written here. If this file ever needs to know the price of a beer, something went wrong.

signal left(quit: bool)

const SEND_EVERY := 0.05

var net: Net
var capture := false      ## Taking pictures: the mouse is left alone.

var _zone: ZoneView
var _player := PlayerView.new()
var _layer := CanvasLayer.new()
var _screen: Control
var _windows: Control
var _shade: ColorRect
var _hud: Hud
var _chat: LineEdit
var _panel: PanelView
var _settings: SettingsView
var _pause: Control

var _me := 0
var _admin := false
var _map := {}
var _items := {}
var _nodes := {}          # Entity id -> node
var _facts := {}          # Entity id -> last description
var _target := 0
var _clock := 0.0
var _last_hud := {}


func start(welcome: Dictionary) -> void:
	_me = welcome.id
	_admin = welcome.admin
	_map = welcome.zone
	_items = welcome.get("items", {})
	Config.describe(welcome.info)
	Config.world = welcome["values"]
	Config.playing = welcome.profile
	Config.changed.connect(_setting_changed)
	add_child(_player)
	add_child(_layer)
	_build()
	_player.place(Vector3(welcome.pos[0], welcome.pos[1] + 0.05, welcome.pos[2]), 0.0)
	_player.camera.make_current()


## Builds, or builds again after a change of theme, everything that depends on it.
func _build() -> void:
	Look.use(Config.theme_of(str(Config.value("world.theme"))))
	if _zone != null:
		_zone.queue_free()
	for id: int in _nodes:
		if is_instance_valid(_nodes[id]):
			_nodes[id].queue_free()
	_nodes.clear()
	_zone = ZoneView.new()
	add_child(_zone)
	_zone.build(_map)
	for id: int in _facts:
		_show(_facts[id])

	if _screen != null:
		_screen.queue_free()
	_panel = null
	_settings = null
	_pause = null
	_screen = Control.new()
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.theme = Ui.theme()
	_layer.add_child(_screen)
	_hud = Hud.new()
	_screen.add_child(_hud)
	_hud.show_state(_last_hud)
	_windows = Control.new()
	_windows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_windows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade = ColorRect.new() # The room goes darker behind a window.
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.color = Color(0, 0, 0, 0.45)
	_shade.visible = false
	_screen.add_child(_shade)
	_screen.add_child(_windows)
	_chat = LineEdit.new()
	_chat.set_anchors_preset(Control.PRESET_CENTER_BOTTOM, true)
	_chat.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_chat.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_chat.custom_minimum_size.x = 560
	_chat.offset_top = -190
	_chat.offset_bottom = -190
	_chat.max_length = 200
	_chat.visible = false
	_chat.text_submitted.connect(func(text: String) -> void:
		if text.strip_edges() != "":
			net.send({"t": "chat", "m": text})
		_close_chat())
	_chat.gui_input.connect(func(event: InputEvent) -> void: # The field would keep this key for itself.
		if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
			_chat.accept_event()
			_close_chat())
	_screen.add_child(_chat)
	Sfx.ambience("rain" if Look.theme.get("weather", "") == "rain" else "fire")
	_update_focus()


# ---- Messages ----------------------------------------------------------------------------------------------------

func receive(m: Dictionary) -> void:
	match m.t:
		"snap": _snapshot(m)
		"event": _event(m)
		"correct":
			if not capture:
				_player.place(Vector3(m.pos[0], maxf(0.02, m.pos[1]), m.pos[2]))
		"param": Config.world_changed(m.k, m.v)
		"error": _hud.tell(m.text, Ui.color("bad"))


func _snapshot(m: Dictionary) -> void:
	for e: Dictionary in m.e: # Only the fields that have changed, and null for those that disappeared.
		var id := int(e.id)
		var facts: Dictionary = _facts.get_or_add(id, {})
		for field: String in e:
			if e[field] == null:
				facts.erase(field)
			else:
				facts[field] = e[field]
		if id != _me:
			_show(facts)
	for gone: float in m.x:
		var id := int(gone)
		_facts.erase(id)
		if _nodes.has(id):
			if _nodes[id] is Node:
				_nodes[id].queue_free()
			_nodes.erase(id)
			_zone.refresh_tables(_facts.values())
	_hud.hour = m.h
	_hud.day = int(m.d)
	_zone.set_hour(m.h)
	if m.has("hud"):
		_last_hud = m.hud
		_hud.show_state(m.hud)
	if m.has("you"):
		_player.you = m.you
		_player.show_carried(_items)
	if m.has("prompt"):
		_hud.prompt = m.prompt
	if m.has("panel"):
		if m.panel == null:
			_close_panel()
		elif _panel != null:
			_panel.show_panel(m.panel)


## Creates or updates the node that shows an entity.
func _show(e: Dictionary) -> void:
	var id := int(e.id)
	var node: Node3D = _nodes.get(id)
	if node == null:
		match e.k:
			"player", "guest", "staff":
				node = Character.new()
				(node as Character).setup(e.get("look", _look_of(id)))
				node.position = Vector3(e.p[0], e.p[1], e.p[2])
				node.rotation.y = e.r
			"station":
				node = StationView.new()
			"mess":
				node = Node3D.new()
				Models.mess(node, id)
			"table", "ledger":
				node = Node3D.new() # Drawn with the map.
			_:
				node = Node3D.new() # A kind that this client does not know yet.
				Look.box(node, Vector3(0.5, 0.5, 0.5), Vector3(0, 0.25, 0), Look.flat(Color.MAGENTA))
				Look.label(node, str(e.get("label", e.k)), Vector3(0, 0.9, 0))
		_zone.add_child(node)
		_nodes[id] = node
		if e.k == "table":
			_zone.refresh_tables(_facts.values())
	if node is Character:
		(node as Character).update(e, _items)
	else:
		node.position = Vector3(e.p[0], e.p[1] + (0.775 if e.k == "mess" else 0.0), e.p[2])
		if node is StationView:
			(node as StationView).update(e, _items)


## Players have no look of their own yet: the number of the entity decides.
func _look_of(id: int) -> Dictionary:
	var tops := ["#b5482f", "#39506b", "#6d7a45", "#7a2f5a", "#c9a13a", "#2f6b6b"]
	var skins := ["#f0c8a0", "#a86f48", "#d9a074", "#5f3d28"]
	return {"skin": skins[id % 4], "top": tops[id % 6], "bottom": "#2f2a26", "hair": ["#2e2018", "#c9a15a", "#8a3a1e"][id % 3], "hat": "none", "apron": "#e9dfc8"}


func _event(m: Dictionary) -> void:
	var here := m.has("at")
	var volume := 1.0
	if here:
		var at := Vector3(m.at[0], 1.9, m.at[1])
		volume = clampf(1.2 - at.distance_to(_player.position) / 14.0, 0.15, 1.0)
		if m.text != "":
			_float(at, m.text, {"coin": Ui.color("accent"), "miss": Ui.color("bad")}.get(m.kind, Ui.color("text")))
	match m.kind:
		"coin", "miss", "cast", "open", "level":
			Sfx.play(m.kind, volume)
		"bankrupt":
			Sfx.play("miss")
		"panel":
			_open_panel(m.arg)
			return
		"chat":
			_hud.tell("%s : %s" % [m.get("arg", "?"), m.text], Ui.color("text"), 12.0)
			return
	if not here:
		_hud.tell(m.text, {"level": Ui.color("accent"), "bankrupt": Ui.color("bad")}.get(m.kind, Ui.color("text")))


## A short text that rises and disappears: the money left by a guest, for example.
func _float(at: Vector3, text: String, c: Color) -> void:
	var l := Look.label(_zone, text, at, 56, c)
	l.no_depth_test = true
	var t := l.create_tween().set_parallel()
	t.tween_property(l, "position:y", at.y + 0.9, 1.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(l, "modulate:a", 0.0, 1.3).set_ease(Tween.EASE_IN)
	t.tween_property(l, "outline_modulate:a", 0.0, 1.3).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(l.queue_free)


func _setting_changed(key: String) -> void:
	if key == "world.theme":
		_build()
	elif key.begins_with("hud."):
		_screen.theme = Ui.theme()
	elif key.begins_with("gfx."):
		_zone.apply_settings()


# ---- What the player does ----------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_target = _find_target()
	_clock += delta
	if _clock < SEND_EVERY:
		return
	_clock = minf(_clock - SEND_EVERY, SEND_EVERY)
	var p := _player.position
	net.send({"t": "move", "x": snappedf(p.x, 0.001), "y": snappedf(maxf(0.0, p.y), 0.01), "z": snappedf(p.z, 0.001), "yaw": snappedf(_player.yaw(), 0.01), "pitch": snappedf(_player.pitch(), 0.01), "look": _target})


## The thing closest to the middle of the screen, with some tolerance: aiming at a moving guest should not be a sport.
func _find_target() -> int:
	var eye := _player.camera.global_position
	var forward := -_player.camera.global_basis.z
	var reach: float = float(_player.you.get("reach", 2.6)) + 0.55
	var best := 0
	var best_score := 0.16
	for id: int in _facts:
		var e: Dictionary = _facts[id]
		var shape: Vector2 # Height of the centre, radius.
		match e.k:
			"station": shape = Vector2(1.05, 0.55)
			"guest": shape = Vector2(0.95, 0.42)
			"mess": shape = Vector2(0.8, 0.28)
			"ledger": shape = Vector2(1.1, 0.35)
			"table", "player", "staff": continue
			_: shape = Vector2(0.5, 0.5)
		if Vector2(e.p[0] - _player.position.x, e.p[2] - _player.position.z).length() > reach:
			continue
		var to := Vector3(e.p[0], float(e.p[1]) + shape.x, e.p[2]) - eye
		var score := forward.angle_to(to) - atan(shape.y / maxf(0.3, to.length()))
		if score < best_score:
			best_score = score
			best = id
	return best


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _player.free:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			_update_focus()
		else:
			_use()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			if _settings != null:
				_settings.queue_free()
				_settings = null
			elif _panel != null:
				_close_panel()
			elif _pause != null:
				_pause.queue_free()
				_pause = null
			else:
				_open_pause()
			_update_focus()
		KEY_TAB: _toggle_panel("rpg")
		KEY_G: _toggle_panel("tavern")
		KEY_E when _player.free: _use()
		KEY_Q when _player.free: net.send({"t": "act", "a": "tavern.drop", "arg": ""})
		KEY_T, KEY_ENTER:
			if _player.free:
				_chat.visible = true
				_chat.text = ""
				_chat.grab_focus.call_deferred()
				_update_focus()
		_:
			if _player.free and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9:
				net.send({"t": "act", "a": "rpg.cast", "arg": str(event.physical_keycode - KEY_0)})


func _use() -> void:
	if _target == 0 or not _facts.has(_target):
		return
	net.send({"t": "use"})
	match _facts[_target].k:
		"station": Sfx.play("take" if _facts[_target].get("ready", 0) > 0 else "start", 0.8)
		"mess": Sfx.play("clean", 0.8)


# ---- Windows -----------------------------------------------------------------------------------------------------

func _toggle_panel(id: String) -> void:
	if _panel != null:
		_close_panel()
	elif _player.free:
		_open_panel(id)


func _open_panel(id: String) -> void:
	_close_panel()
	_panel = PanelView.new()
	_panel.visible = false # Until the server has described it.
	_panel.pressed.connect(func(action: String, argument: String) -> void: net.send({"t": "act", "a": action, "arg": argument}))
	_panel.close_wanted.connect(_close_panel)
	_windows.add_child(_panel)
	_panel.visible = true
	net.send({"t": "panel", "id": id})
	_update_focus()


func _close_panel() -> void:
	if _panel == null:
		return
	_panel.queue_free()
	_panel = null
	net.send({"t": "panel", "id": ""})
	_update_focus()


func _open_pause() -> void:
	_pause = PanelContainer.new()
	_pause.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_pause.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pause.grow_vertical = Control.GROW_DIRECTION_BOTH
	_pause.add_theme_stylebox_override("panel", Ui.window())
	var column := Ui.column(12)
	column.custom_minimum_size.x = 340
	_pause.add_child(column)
	for entry: Array in [["ui.resume", func() -> void: _pause.queue_free(); _pause = null; _update_focus()], ["ui.settings", open_settings], ["ui.menu", left.emit.bind(false)], ["ui.quit", left.emit.bind(true)]]:
		column.add_child(Ui.button(Config.t(entry[0]), entry[1], 22))
	column.add_child(Ui.paragraph(Config.t("ui.keys"), 14, Ui.color("muted")))
	_windows.add_child(_pause)


func open_settings() -> void:
	_settings = SettingsView.new()
	_settings.in_game = true
	_settings.admin = _admin
	_settings.world_change.connect(func(key: String, value: Variant) -> void: net.send({"t": "set", "k": key, "v": value}))
	_settings.close_wanted.connect(func() -> void:
		_settings.queue_free()
		_settings = null
		_update_focus())
	_windows.add_child(_settings)
	_update_focus()


func _close_chat() -> void:
	_chat.visible = false
	_update_focus()


## Either the player moves, or the mouse belongs to a window.
func _update_focus() -> void:
	_shade.visible = _panel != null or _settings != null or _pause != null
	_player.free = not _shade.visible and not _chat.visible
	if not capture:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _player.free else Input.MOUSE_MODE_VISIBLE


# ---- Pictures ----------------------------------------------------------------------------------------------------

func look_from(at: Vector3, yaw: float, pitch: float) -> void:
	_player.free = false
	_player.set_physics_process(false)
	_player.position = at
	_player.look(yaw, pitch)


func show_window(id: String) -> void:
	_close_panel()
	if _settings != null:
		_settings.queue_free()
		_settings = null
	if id == "settings":
		open_settings()
	elif id != "":
		_open_panel(id)
