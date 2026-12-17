class_name Menu
extends Control
## The first screen: choose a branch of the game, change its settings, play alone or join someone.

signal play(keep_save: bool)
signal join(address: String)
signal branch_chosen
signal branch_created
signal language_chosen(lang: String)

var _status := Ui.paragraph("", 17, Ui.color("bad"))
var _layer := Control.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Ui.theme()
	var shade := TextureRect.new() # Darker on the left, where the texts are.
	var gradient := GradientTexture2D.new()
	gradient.gradient = Gradient.new()
	gradient.gradient.colors = PackedColorArray([Color(Ui.color("panel").darkened(0.5), 0.94), Color(Ui.color("panel").darkened(0.5), 0.0)])
	gradient.fill_to = Vector2(1, 0)
	shade.texture = gradient
	shade.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	shade.anchor_right = 0.62
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var column := Ui.column(12)
	column.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	column.offset_left = 64
	column.offset_right = 64 + 600
	column.offset_top = 40
	column.offset_bottom = -32
	add_child(column)
	column.add_child(Ui.label("Open-source Super-game", 46, Ui.color("accent"), true))
	column.add_child(Ui.label(Config.t("ui.subtitle"), 20, Ui.color("muted")))
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	column.add_child(gap)
	column.add_child(Ui.label(Config.t("ui.branch"), 19, Ui.color("text")))
	var scroll := ScrollContainer.new() # Five branches fit; the edge of the sixth says that there are more.
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 438 if Config.info.profiles.size() <= 5 else 470
	scroll.follow_focus = true
	column.add_child(scroll)
	var cards := Ui.column(12)
	scroll.add_child(cards)
	for p: Dictionary in Config.info.profiles:
		var card := _card(p)
		cards.add_child(card)
		if p.id == Config.branch().id:
			_show_card(scroll, card)

	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 4
	column.add_child(gap2)
	var go := Ui.line(10)
	column.add_child(go)
	var has_save := FileAccess.file_exists(LocalServer.save_path(Config.branch().id))
	if has_save:
		go.add_child(_big(Ui.button(Config.t("ui.continue"), play.emit.bind(true), 22)))
	go.add_child(_big(Ui.button(Config.t("ui.new") if has_save else Config.t("ui.play"), play.emit.bind(false), 22)))
	go.add_child(Ui.button(Config.t("ui.settings"), open_settings, 20))

	var online := Ui.line(10)
	column.add_child(online)
	var name_field := LineEdit.new()
	name_field.placeholder_text = Config.t("ui.name")
	name_field.text = Config.saved.name
	name_field.max_length = 24
	name_field.custom_minimum_size.x = 170
	name_field.text_changed.connect(func(v: String) -> void:
		Config.saved.name = v
		Config.store())
	online.add_child(name_field)
	var address := LineEdit.new()
	address.placeholder_text = Config.t("ui.address")
	address.text = Config.saved.address
	address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	online.add_child(address)
	online.add_child(Ui.button(Config.t("ui.join"), func() -> void:
		Config.saved.address = address.text
		Config.store()
		join.emit(address.text)))

	var last := Ui.line(10)
	column.add_child(last)
	for lang: String in Config.info.languages:
		var b := Ui.button(lang.to_upper(), language_chosen.emit.bind(lang), 16)
		b.disabled = lang == Config.saved.lang
		last.add_child(b)
	last.add_child(Ui.button(Config.t("ui.credits"), open_credits, 16))
	last.add_child(Ui.button(Config.t("ui.quit"), func() -> void: get_tree().quit(), 16))
	column.add_child(_status)

	_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)


func _show_card(scroll: ScrollContainer, card: Control) -> void:
	for i in 2: # The cards only have a place once everything has been laid out.
		await get_tree().process_frame
	if is_instance_valid(card):
		scroll.ensure_control_visible(card)


func _big(b: Button) -> Button:
	b.custom_minimum_size = Vector2(190, 56)
	b.add_theme_stylebox_override("normal", Ui.flat(Ui.color("accent").darkened(0.15), 8, 12))
	b.add_theme_stylebox_override("hover", Ui.flat(Ui.color("accent"), 8, 12))
	b.add_theme_color_override("font_color", Ui.color("panel").darkened(0.4))
	b.add_theme_color_override("font_hover_color", Ui.color("panel").darkened(0.6))
	b.add_theme_font_override("font", Ui.font(true))
	return b


func _card(p: Dictionary) -> Control:
	var selected: bool = p.id == Config.branch().id
	var b := Button.new()
	b.custom_minimum_size = Vector2(600, 78)
	b.accessibility_name = p.name
	b.add_theme_stylebox_override("normal", Ui.flat(Color(Ui.color("row"), 0.95 if selected else 0.6), 10, 12, 2 if selected else 1, Ui.color("accent") if selected else Color(Ui.color("muted"), 0.2)))
	b.pressed.connect(func() -> void:
		Config.saved.branch = p.id
		Config.store()
		branch_chosen.emit())
	var words := Ui.column(0)
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	words.offset_left = 16
	words.offset_right = -16
	words.offset_top = 8
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(Ui.label(str(p.name), 20, Ui.color("accent") if selected else Ui.color("text"), true))
	words.add_child(Ui.paragraph(str(p.description), 14, Ui.color("muted")))
	b.add_child(words)
	return b


func say(text: String, bad := true) -> void:
	_status.add_theme_color_override("font_color", Ui.color("bad") if bad else Ui.color("text"))
	_status.text = text


func open_settings() -> SettingsView:
	var view := SettingsView.new()
	var before := [Config.value("world.theme"), Config.value("world.zone")]
	view.branch_created.connect(func(id: String) -> void:
		Config.saved.branches.erase(Config.saved.branch) # These changes now live in the new branch.
		Config.saved.branch = id
		Config.store()
		branch_created.emit())
	view.close_wanted.connect(func() -> void:
		view.queue_free()
		if before != [Config.value("world.theme"), Config.value("world.zone")]:
			branch_chosen.emit()) # The place behind the menu has changed.
	_layer.add_child(view)
	return view


## The licences of everything that is inside the game. They ask to be shown, and their authors deserve it.
func open_credits() -> PanelView:
	var view := PanelView.new()
	view.close_wanted.connect(view.queue_free)
	_layer.add_child(view)
	var parts: PackedStringArray = []
	for component: Dictionary in Engine.get_copyright_info():
		for part: Dictionary in component.parts:
			parts.append("%s: %s (%s)" % [component.name, ", ".join(part.copyright), part.license])
	var sections: Array = [
		_text_section("Open-source Super-game", Config.t("ui.credits_game")),
		_text_section(Config.t("ui.credits_engine"), Engine.get_license_text()),
		_text_section(Config.t("ui.credits_server"), Config.t("ui.credits_server_text")),
		_text_section(Config.t("ui.credits_parts"), "\n".join(parts)),
	]
	var licences: Dictionary = Engine.get_license_info()
	for id: String in licences:
		sections.append(_text_section(id, licences[id]))
	view.show_panel({"title": Config.t("ui.credits"), "sections": sections})
	return view


func _text_section(title: String, text: String) -> Dictionary:
	return {"title": title, "text": text, "rows": []}
