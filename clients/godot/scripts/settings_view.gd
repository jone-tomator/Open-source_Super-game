class_name SettingsView
extends PanelContainer
## The settings menu, entirely generated from modules/*/params/*.json: declaring a setting is enough to see it here.

signal world_change(key: String, value: Variant)
signal close_wanted
signal branch_created(id: String)

var in_game := false
var admin := true

var _search := LineEdit.new()
var _tabs := Ui.column(5)
var _list := Ui.column(6)
var _count := Ui.label("", 14, Ui.color("muted"))
var _maker := Ui.line(10)
var _category := ""
var _rows := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	add_theme_stylebox_override("panel", Ui.window())
	var column := Ui.column(12)
	add_child(column)
	var head := Ui.line(14)
	column.add_child(head)
	var title := Ui.label(Config.t("ui.settings"), 28, Ui.color("accent"), true)
	head.add_child(title)
	_search.placeholder_text = Config.t("ui.search")
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_text: String) -> void: _fill())
	head.add_child(_search)
	head.add_child(Ui.button(Config.t("ui.close"), close_wanted.emit))

	var body := Ui.line(16)
	column.add_child(body)
	var left := ScrollContainer.new()
	left.custom_minimum_size = Vector2(290, 560)
	left.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(_tabs)
	body.add_child(left)
	var right := ScrollContainer.new()
	right.custom_minimum_size = Vector2(800, 560)
	right.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_right", 14)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(_list)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(margin)
	body.add_child(right)
	if in_game and not admin:
		column.add_child(Ui.label(Config.t("ui.locked"), 15, Ui.color("accent")))
	var foot := Ui.line(14)
	column.add_child(foot)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_count)
	foot.add_child(_maker)
	var title_field := LineEdit.new()
	title_field.placeholder_text = Config.t("ui.branch_name")
	title_field.max_length = 40
	title_field.custom_minimum_size.x = 280
	title_field.text_submitted.connect(_create_branch)
	_maker.add_child(title_field)
	_maker.add_child(Ui.button(Config.t("ui.create_branch"), func() -> void: _create_branch(title_field.text), 16))

	var seen := {}
	for d: Dictionary in Config.info.params:
		seen[d.category] = true
	for category: String in [""] + seen.keys():
		var b := Ui.button(category if category != "" else Config.t("ui.all"), func() -> void:
			_category = category
			_fill(), 16)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.set_meta("category", category)
		_tabs.add_child(b)
	_category = seen.keys()[0]
	_fill()
	Config.changed.connect(_refresh)


func show_category(category_of_key: String, search := "") -> void:
	_category = "" if category_of_key == "" else str(Config.defs[category_of_key].category)
	_search.text = search
	_fill()


## What really applies: the menu prepares the next game, the pause menu changes the current one.
func _fill() -> void:
	for old in _list.get_children():
		old.queue_free()
	_rows.clear()
	var words := _search.text.to_lower().split(" ", false)
	for b: Button in _tabs.get_children():
		b.modulate = Color.WHITE if words.is_empty() and b.get_meta("category") == _category else Color(1, 1, 1, 0.65)
	var shown := 0
	for d: Dictionary in Config.info.params:
		var text := (str(d.label) + " " + str(d.help) + " " + str(d.key) + " " + str(d.category)).to_lower()
		if words.is_empty() and _category != "" and d.category != _category:
			continue
		if not Array(words).all(func(w: String) -> bool: return text.contains(w)):
			continue
		_list.add_child(_row(d))
		shown += 1
	_count.text = Config.t("ui.count", {"shown": shown, "total": Config.info.params.size()})
	_maker.visible = admin and not Config.differences().is_empty()


## Changed settings are the beginning of a branch: a name is all that is missing.
func _create_branch(title: String) -> void:
	if title.strip_edges() == "":
		_maker.get_child(0).grab_focus()
		return
	var id := LocalServer.create_branch(title, Config.branch().id, Config.differences())
	_count.text = Config.t("ui.branch_created", {"name": title}) if id != "" else Config.t("ui.branch_failed")
	if id != "":
		_maker.visible = false
		branch_created.emit(id)


func _row(d: Dictionary) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Ui.flat(Ui.color("row"), 8, 10))
	var line := Ui.line(14)
	box.add_child(line)
	var words := Ui.column(1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(Ui.paragraph(str(d.label), 17))
	if d.help != "":
		words.add_child(Ui.paragraph(str(d.help), 13, Ui.color("muted")))
	line.add_child(words)

	var locked: bool = in_game and not d.client and (not admin or d.restart)
	if in_game and d.restart:
		line.add_child(Ui.label(Config.t("ui.restart"), 13, Ui.color("muted")))
	var value: Variant = Config.value(d.key)
	var control: Control
	match d.type:
		"bool":
			var c := CheckButton.new()
			c.button_pressed = value
			c.toggled.connect(func(v: bool) -> void: _choose(d, v))
			c.disabled = locked
			control = c
		"choice":
			var c := OptionButton.new()
			for choice: Dictionary in d.choices:
				c.add_item(str(choice.label))
				if choice.value == value:
					c.select(c.item_count - 1)
			c.item_selected.connect(func(i: int) -> void: _choose(d, d.choices[i].value))
			c.disabled = locked
			control = c
		"text":
			var c := LineEdit.new()
			c.text = str(value)
			c.text_submitted.connect(func(v: String) -> void: _choose(d, v))
			c.editable = not locked
			control = c
		_:
			control = _number(d, value, locked)
	control.custom_minimum_size.x = 300
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(control)

	var back := Ui.button("↺", func() -> void: _choose(d, null), 17)
	back.tooltip_text = "%s : %s" % [Config.t("ui.reset"), _readable(Config.original(d.key))]
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.modulate.a = 1.0 if value != Config.original(d.key) and not locked else 0.0
	back.disabled = back.modulate.a == 0.0
	line.add_child(back)
	_rows[d.key] = box
	return box


## A slider for everyday values and a field for precise or extreme ones.
func _number(d: Dictionary, value: float, locked: bool) -> Control:
	var line := Ui.line(10)
	var slider := HSlider.new()
	var original: float = Config.original(d.key)
	var low: float = d.min
	var high: float = d.max
	if high - low > 100.0 * maxf(d.step, 0.0001): # 0 to 1 000 000 would make a useless slider.
		high = clampf(maxf(absf(original), maxf(absf(value), d.step * 10.0)) * 3.0, low + d.step, high)
	slider.min_value = low
	slider.max_value = high
	slider.step = d.step
	slider.value = value
	slider.editable = not locked
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var field := LineEdit.new()
	field.text = _readable(value)
	field.custom_minimum_size.x = 84
	field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	field.editable = not locked
	field.select_all_on_focus = true
	slider.value_changed.connect(func(v: float) -> void: field.text = _readable(v))
	slider.drag_ended.connect(func(moved: bool) -> void: if moved: _choose(d, slider.value))
	field.text_submitted.connect(func(v: String) -> void: _choose(d, clampf(v.replace(",", ".").to_float(), d.min, d.max)))
	line.add_child(slider)
	line.add_child(field)
	line.add_child(Ui.label(str(d.get("unit", "")), 14, Ui.color("muted")))
	return line


static func _readable(v: Variant) -> String:
	return Ui.number(v) if v is float else str(v)


func _choose(d: Dictionary, value: Variant) -> void:
	if in_game and not d.client:
		world_change.emit(d.key, value)
	else:
		Config.change(d.key, value)


func _refresh(key: String) -> void:
	_maker.visible = admin and not Config.differences().is_empty()
	if not _rows.has(key):
		return
	var old: Control = _rows[key]
	var at := old.get_index()
	old.queue_free()
	var fresh := _row(Config.defs[key])
	_list.add_child(fresh)
	_list.move_child(fresh, at)
