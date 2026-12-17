extends Node
## Takes pictures without anybody at the keyboard: for the README, and to check that a change did not break the image.
## Reads <folder>/pictures.json, a list of:
##   {"file": "name.png", "wait": seconds, "window": "settings", the id of a panel or "", "search": words for the settings,
##    "menu": true, "branch": id              ... for the menu, or
##    "play": branch                          ... for a new game, or
##    "join": "address:port"                  ... for a server that is already running,
##    "set": {key: value}, "from": [x, y, z], "yaw": degrees, "pitch": degrees,
##    "measure": seconds                      instead of a picture, prints the frame rate (add --disable-vsync to Godot),
##    "do": [{"key": "W", "for": seconds} | {"click": text of a button} | {"type": text} | {"choose": setting, "value": new value} | {"choose world": setting, "value": new value} | {"expect": text that must be visible} | {"turn": yaw, "pitch": degrees} | {"say": "step 1"} | {"from", "yaw", "pitch", "use": true, "act": "rpg.pick", "arg": "gorm", "wait": 1}, ...]  things to do before}
## Walking faster than a human needs a server started with a high "server.speed_tolerance".
## Without a screen (--headless), the same steps are played and nothing is saved: this is how the interface is tested.
## Without "menu", "play" or "join", the picture is taken in the game of the previous one.


func _ready() -> void:
	var main := get_parent()
	var folder: String = main._options.pictures
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("pictures.json")))
	if not list is Array:
		push_error("No readable pictures.json in " + folder)
		get_tree().quit(1)
		return
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1600, 900) # A window without a screen is born tiny, and its buttons out of reach.
	await get_tree().process_frame
	for p: Dictionary in list:
		await _take(main, folder, p)
	main._clear()
	for i in 3:
		await get_tree().process_frame
	get_tree().quit()


func _take(main: Node, folder: String, p: Dictionary) -> void:
	if p.has("branch"):
		Config.saved.branch = p.branch
	main._options.set = p.get("set", {})
	for key: String in main._options.set:
		if Config.defs[key].client:
			Config.forced[key] = main._options.set[key]
			Config.changed.emit(key)
	if p.has("play") or p.has("join"):
		main._clear()
		await get_tree().create_timer(0.3).timeout
		if p.has("join"):
			main._join(p.join)
		else:
			Config.saved.branch = p.play
			main._start(false)
		for i in 600:
			await get_tree().process_frame
			if main._game != null:
				break
		if main._game == null:
			push_error("The game did not start for " + str(p.file))
			return
	elif p.get("menu", false):
		main.show_menu()
	for step: Dictionary in p.get("do", []):
		if step.has("from"):
			main._game.look_from(Vector3(step.from[0], step.from[1], step.from[2]), step.get("yaw", 0.0), step.get("pitch", 0.0))
			await get_tree().create_timer(0.4).timeout
		if step.has("turn"):
			main._game._player.look(step.turn, step.get("pitch", 0.0))
		if step.has("key"):
			await _press(step.key, step.get("for", 0.1))
		if step.has("click"):
			await _click(step.click)
		if step.has("type"):
			await _type(step.type)
		if step.has("choose"):
			(get_tree().root.find_children("*", "SettingsView", true, false)[0] as SettingsView)._choose(Config.defs[step.choose], float(step.value) if step.value is float else step.value)
		if step.has("choose world"):
			main._game.net.send({"t": "set", "k": step["choose world"], "v": step.value})
		if step.has("expect") and not _is_shown(step.expect):
			push_error("%s: nothing shows \"%s\"" % [p.file, step.expect])
		if step.has("say") and main._game == null:
			print("%s: in the menu" % step.say)
		elif step.has("say"):
			var s: Vector3 = main._game._player.position
			print("%s: x %.2f y %.2f z %.2f, target %s, carried %s, focus %s" % [step.say, s.x, s.y, s.z, main._game._hud.prompt, main._game._player.you.get("carry"), main._game._player.free])
		if step.get("use", false):
			main._game._use()
		if step.has("act"):
			main._game.net.send({"t": "act", "a": step.act, "arg": step.get("arg", "")})
		await get_tree().create_timer(step.get("wait", 0.2)).timeout
	if main._game != null and p.has("from"):
		main._game.look_from(Vector3(p.from[0], p.from[1], p.from[2]), p.get("yaw", 0.0), p.get("pitch", 0.0))
	var settings: SettingsView = null
	if main._game != null and p.has("window"):
		main._game.show_window(p.window)
		settings = main._game._settings
	elif main._game == null and p.get("window", "") == "settings":
		settings = main._menu.open_settings()
	if settings != null:
		settings.show_category(p.get("category", ""), p.get("search", ""))
	await get_tree().create_timer(p.get("wait", 1.0)).timeout
	if p.has("measure"):
		var first := Engine.get_frames_drawn()
		await get_tree().create_timer(p.measure).timeout
		print("%-28s %.1f fps" % [p.file, (Engine.get_frames_drawn() - first) / float(p.measure)])
		return
	if DisplayServer.get_name() == "headless": # Nothing is drawn, but everything else has happened: see tests/client.sh.
		print(p.file)
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := folder.path_join(str(p.file))
	if path.ends_with(".jpg"):
		image.save_jpg(path, 0.88)
	else:
		image.save_png(path)
	print(p.file)


## Presses a real key: this is also how the controls are tested without hands.
func _press(key: String, seconds: float) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = OS.find_keycode_from_string(key)
		event.keycode = event.physical_keycode
		event.pressed = down
		Input.parse_input_event(event)
		if down:
			await get_tree().create_timer(seconds).timeout


## Writes in the field that has the focus.
func _type(text: String) -> void:
	for letter in text:
		var event := InputEventKey.new()
		event.unicode = letter.unicode_at(0)
		event.pressed = true
		get_viewport().push_input(event)
		await get_tree().process_frame


func _is_shown(text: String) -> bool:
	for c: Control in get_tree().root.find_children("*", "Control", true, false):
		if (c is Label or c is Button or c is RichTextLabel) and c.is_visible_in_tree() and (c.text as String).contains(text):
			return true
	return false


## Clicks with the mouse on the visible button that shows this text.
func _click(text: String) -> void:
	for b: Button in get_tree().root.find_children("*", "Button", true, false):
		if (b.text if b.text != "" else b.accessibility_name).begins_with(text) and b.is_visible_in_tree() and not b.disabled:
			var at := b.get_screen_transform() * (b.size * 0.5)
			for down: bool in [true, false]:
				var event := InputEventMouseButton.new()
				event.button_index = MOUSE_BUTTON_LEFT
				event.position = at
				event.global_position = at
				event.pressed = down
				get_viewport().push_input(event, false)
				await get_tree().process_frame
			return
	push_error("No button shows: " + text)
