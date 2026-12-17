extends Node
## Starts in the menu, goes to a game, comes back.
##
## Options, after "--" on the command line:
##   --play <branch>      start a new game at once        --join <address:port>   join a server at once
##   --set key=value      one setting, can be repeated     --lang fr|en
##   --pictures <folder>  take the pictures described in <folder>/pictures.json and quit (see docs/images)

var _menu: Menu
var _backdrop: Node3D
var _camera: Camera3D
var _game: Game
var _server: LocalServer
var _net: Net
var _options := {"set": {}}
var _angle := 0.4


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size() - 1, 2):
		var key := args[i].trim_prefix("--")
		if key == "set":
			_options.set[args[i + 1].get_slice("=", 0)] = JSON.parse_string(args[i + 1].get_slice("=", 1)) if JSON.parse_string(args[i + 1].get_slice("=", 1)) != null else args[i + 1].get_slice("=", 1)
		else:
			_options[key] = args[i + 1]
	if _options.has("lang"):
		Config.saved.lang = _options.lang
	if not _describe():
		return
	Config.changed.connect(func(_key: String) -> void: _apply_video())
	_apply_video()
	if _options.has("pictures"):
		add_child(preload("res://scripts/pictures.gd").new())
	elif _options.has("join"):
		_join(_options.join)
	elif _options.has("play"):
		Config.saved.branch = _options.play
		_start(false)
	else:
		show_menu()


func _exit_tree() -> void:
	Look.forget()


func _describe() -> bool:
	Config.describe(LocalServer.describe(Config.saved.lang))
	if not Config.info.is_empty():
		for key: String in _options.set:
			if Config.defs.get(key, {}).get("client", false):
				Config.forced[key] = _options.set[key]
		return true
	# Without the server there are no texts either, so these two sentences are the only ones written in the client.
	var l := Label.new()
	l.text = "Le serveur du jeu est introuvable. Dans le dossier du projet, lancez :  dotnet build\n\nThe game server was not found. In the project folder, run:  dotnet build"
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 26)
	add_child(l)
	return false


func _apply_video() -> void:
	var view := get_viewport()
	view.msaa_3d = {"0": Viewport.MSAA_DISABLED, "2": Viewport.MSAA_2X, "4": Viewport.MSAA_4X, "8": Viewport.MSAA_8X}.get(str(Config.value("gfx.msaa")), Viewport.MSAA_2X)
	view.scaling_3d_scale = Config.num("gfx.render_scale")
	Engine.max_fps = int(Config.num("gfx.max_fps"))
	get_window().content_scale_factor = Config.num("hud.scale")
	if not _options.has("pictures"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if Config.on("gfx.vsync") else DisplayServer.VSYNC_DISABLED)
		var mode := Window.MODE_FULLSCREEN if Config.on("gfx.fullscreen") else Window.MODE_WINDOWED
		if (get_window().mode == Window.MODE_FULLSCREEN) != Config.on("gfx.fullscreen"):
			get_window().mode = mode


# ---- Menu --------------------------------------------------------------------------------------------------------

## Behind the menu, the place where the selected branch happens.
func show_menu(message := "") -> void:
	_clear()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Look.use(Config.theme_of(str(Config.value("world.theme"))))
	_backdrop = Node3D.new()
	add_child(_backdrop)
	var zone := ZoneView.new()
	_backdrop.add_child(zone)
	zone.build(Config.info.zones[str(Config.value("world.zone"))])
	zone.show_all_tables()
	zone.set_hour(20.6)
	_camera = Camera3D.new()
	_camera.fov = 62
	_backdrop.add_child(_camera)
	_camera.make_current()
	_move_camera(zone.center())
	_menu = Menu.new()
	_menu.play.connect(_start)
	_menu.join.connect(_join)
	_menu.branch_chosen.connect(show_menu)
	_menu.branch_created.connect(func() -> void:
		_describe()
		show_menu())
	_menu.language_chosen.connect(func(lang: String) -> void:
		Config.saved.lang = lang
		Config.store()
		_describe()
		show_menu())
	add_child(_menu)
	if message != "":
		_menu.say(message)
	Sfx.ambience("rain" if Look.theme.get("weather", "") == "rain" else "fire")


func _move_camera(center: Vector3) -> void:
	_camera.position = center + Vector3(sin(_angle) * 6.5 - 1.0, 0.95, 3.4)
	_camera.look_at(center + Vector3(sin(_angle) * 2.0 - 4.0, 0.15, -2.6))


func _process(delta: float) -> void:
	if _backdrop != null:
		_angle += delta * 0.045
		_move_camera((_backdrop.get_child(0) as ZoneView).center())


func _clear() -> void:
	Config.world = {}
	Config.playing = ""
	for node: Node in [_menu, _backdrop, _game, _server, _net]:
		if node != null:
			node.queue_free()
	_menu = null
	_backdrop = null
	_game = null
	_server = null
	_net = null


# ---- Game --------------------------------------------------------------------------------------------------------

func _start(keep_save: bool) -> void:
	if _menu != null:
		_menu.say(Config.t("ui.loading"), false)
	var changes: Dictionary = (Config.saved.branches.get(Config.saved.branch, {}) as Dictionary).duplicate()
	for key: String in _options.set:
		if not Config.defs.get(key, {}).get("client", true):
			changes[key] = _options.set[key]
	_server = LocalServer.new()
	_server.ready_on.connect(func(port: int) -> void: _join("127.0.0.1:%d" % port))
	_server.failed.connect(_failed)
	add_child(_server)
	_server.start(Config.branch().id, changes, keep_save)


func _join(address: String) -> void:
	if _net != null:
		_net.queue_free()
	_net = Net.new()
	_net.received.connect(_received)
	_net.closed.connect(func(reason: String) -> void: _failed(reason if _game == null else Config.t("ui.lost")))
	add_child(_net)
	_net.connect_to(address, _options.get("key", ""))


func _received(m: Dictionary) -> void:
	if m.t == "welcome":
		var net := _net
		var server := _server
		_net = null # Kept through the cleaning.
		_server = null
		_clear()
		_net = net
		_server = server
		_game = Game.new()
		_game.net = _net
		_game.capture = _options.has("pictures")
		_game.left.connect(_leave)
		add_child(_game)
		_game.start(m)
	elif _game != null:
		_game.receive(m)


func _failed(reason: String) -> void:
	push_warning("Connection: " + reason)
	show_menu(Config.t("ui.failed", {"reason": reason}))


func _leave(quit: bool) -> void:
	_net.leave()
	if quit:
		get_tree().quit()
		return
	# Our own server writes the game before it stops: the menu must not be shown before that, or it would miss the save.
	for i in 180:
		if _server == null or not _server.is_running():
			break
		await get_tree().process_frame
	_describe()
	show_menu()
