class_name Hud
extends Control
## What is always on screen. Bars, numbers and abilities are described by the server: an RPG system written tomorrow
## gets its interface here without any change.

var hour := 0.0
var day := 1
var prompt := ""

var _clock := Ui.label("", 26, Color.TRANSPARENT, true)
var _stats := Ui.line(8)
var _tasks := Ui.column(6)
var _bars := Ui.column(5)
var _abilities := Ui.line(8)
var _prompt := Ui.outlined(Ui.label("", 22))
var _news := Ui.column(4)
var _keys := Ui.outlined(Ui.label("", 15), 4)
var _rate := Ui.outlined(Ui.label("", 15), 4)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var top := _corner(Control.PRESET_CENTER_TOP, Vector2(0, 14))
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Ui.flat(Color(Ui.color("panel"), Config.num("hud.opacity")), 12, 10, 1, Color(Ui.color("accent"), 0.35)))
	top.add_child(box)
	var row := Ui.line(22)
	box.add_child(row)
	row.add_child(_clock)
	row.add_child(_stats)

	_corner(Control.PRESET_TOP_LEFT, Vector2(16, 16)).add_child(_tasks)
	_corner(Control.PRESET_TOP_RIGHT, Vector2(-16, 16)).add_child(_news)

	var bottom := _corner(Control.PRESET_CENTER_BOTTOM, Vector2(0, -18))
	var stack := Ui.column(8)
	bottom.add_child(stack)
	_abilities.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_child(_abilities)
	_bars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stack.add_child(_bars)

	var below := _corner(Control.PRESET_CENTER, Vector2(0, 70))
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	below.add_child(_prompt)

	_keys.text = Config.t("ui.keys").replace(" · ", "\n")
	_corner(Control.PRESET_BOTTOM_LEFT, Vector2(16, -16)).add_child(_keys)
	var fade := create_tween()
	fade.tween_interval(40.0)
	fade.tween_property(_keys, "modulate:a", 0.0, 2.0)
	_corner(Control.PRESET_BOTTOM_RIGHT, Vector2(-16, -16)).add_child(_rate)


## A container that grows from one corner or side of the screen.
func _corner(preset: Control.LayoutPreset, shift: Vector2) -> MarginContainer:
	var c := MarginContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	c.set_anchors_preset(preset, true)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH if preset in [Control.PRESET_CENTER_TOP, Control.PRESET_CENTER_BOTTOM, Control.PRESET_CENTER] else (Control.GROW_DIRECTION_BEGIN if preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT] else Control.GROW_DIRECTION_END)
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN if preset in [Control.PRESET_CENTER_BOTTOM, Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT] else Control.GROW_DIRECTION_END
	c.offset_left = shift.x
	c.offset_right = shift.x
	c.offset_top = shift.y
	c.offset_bottom = shift.y
	return c


func show_state(state: Dictionary) -> void:
	_sync(_stats, state.get("stats", []), _new_stat, _fill_stat)
	_sync(_bars, state.get("bars", []), _new_bar, _fill_bar)
	_sync(_abilities, state.get("abilities", []), _new_ability, _fill_ability)
	_sync(_tasks, state.get("tasks", []) if Config.on("hud.tasks") else [], _new_task, _fill_task)


## Keeps one control per item and only changes its contents: this happens many times per second.
func _sync(box: Container, list: Array, create: Callable, fill: Callable) -> void:
	while box.get_child_count() > list.size():
		var extra := box.get_child(-1)
		box.remove_child(extra)
		extra.queue_free()
	while box.get_child_count() < list.size():
		box.add_child(create.call())
	for i in list.size():
		fill.call(box.get_child(i), list[i])


func _new_stat() -> Control:
	var cell := Ui.column(-4)
	cell.custom_minimum_size.x = 64
	cell.add_child(Ui.label("", 22, Ui.color("accent"), true))
	cell.add_child(Ui.label("", 13, Ui.color("muted")))
	for l: Label in cell.get_children():
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return cell


func _fill_stat(cell: Control, s: Dictionary) -> void:
	var alone: bool = s.value == ""
	(cell.get_child(0) as Label).text = str(s.label) if alone else str(s.value)
	(cell.get_child(1) as Label).text = "" if alone else str(s.label)


func _new_bar() -> Control:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(380, 20)
	bar.show_percentage = false
	var text := Ui.outlined(Ui.label("", 13), 4)
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(text)
	return bar


func _fill_bar(bar: ProgressBar, b: Dictionary) -> void:
	bar.max_value = maxf(1.0, b.max)
	bar.value = b.value
	if bar.get_meta("color", "") != b.color:
		bar.set_meta("color", b.color)
		bar.add_theme_stylebox_override("fill", Ui.flat(Color(str(b.color)), 6, 0))
	(bar.get_child(0) as Label).text = "%s   %d / %d" % [b.label, b.value, b.max]


func _new_ability() -> Control:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(132, 72)
	var column := Ui.column(0)
	box.add_child(column)
	var top := Ui.line(6)
	column.add_child(top)
	var key := Ui.label("", 20, Ui.color("accent"), true)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(key)
	top.add_child(Ui.label("", 14, Ui.color("muted")))
	column.add_child(Ui.paragraph("", 14))
	return box


func _fill_ability(box: PanelContainer, a: Dictionary) -> void:
	var text := JSON.stringify(a)
	if box.get_meta("shown", "") == text:
		return
	box.set_meta("shown", text)
	var known: bool = a.rank > 0
	var edge := Ui.color("accent") if a.ready else Color(Ui.color("muted"), 0.25)
	box.add_theme_stylebox_override("panel", Ui.flat(Color(Ui.color("row"), 0.92 if known else 0.5), 8, 8, 2 if a.ready else 1, edge))
	box.modulate.a = 1.0 if known else 0.7
	var column := box.get_child(0)
	(column.get_child(0).get_child(0) as Label).text = str(a.key)
	var side := ""
	if a.cd > 0:
		side = "%d s" % a.cd
	elif known and a.cost != "" and a.cost != "0":
		side = str(a.cost)
	(column.get_child(0).get_child(1) as Label).text = side
	(column.get_child(1) as Label).text = str(a.name)


func _new_task() -> Control:
	var box := PanelContainer.new()
	var style := Ui.flat(Color(Ui.color("panel"), Config.num("hud.opacity")), 8, 8)
	style.border_width_left = 5
	style.content_margin_left = 14
	box.add_theme_stylebox_override("panel", style)
	box.add_child(Ui.label("", 16))
	return box


## The colour says how long the guest will still wait.
func _fill_task(box: PanelContainer, t: Dictionary) -> void:
	(box.get_child(0) as Label).text = str(t.text)
	(box.get_theme_stylebox("panel") as StyleBoxFlat).border_color = Ui.color("bad").lerp(Ui.color("good"), clampf((float(t.left) - 0.15) * 2.0, 0.0, 1.0))


## A line of news in the corner, which goes away by itself.
func tell(text: String, c := Color.TRANSPARENT, seconds := 6.0) -> void:
	if text == "":
		return
	var l := Ui.outlined(Ui.label(text, 18, c), 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_news.add_child(l)
	if _news.get_child_count() > 8:
		_news.get_child(0).queue_free()
	var fade := l.create_tween()
	fade.tween_interval(seconds)
	fade.tween_property(l, "modulate:a", 0.0, 1.0)
	fade.tween_callback(l.queue_free)


func _process(_delta: float) -> void:
	var h := fposmod(hour, 24.0)
	_clock.text = "%s   %02d:%02d" % [Config.t("ui.day", {"day": day}), int(h), int(fmod(h, 1.0) * 6.0) * 10]
	_prompt.text = "[E]  " + prompt if prompt != "" else ""
	_rate.text = "%d" % Engine.get_frames_per_second() if Config.on("hud.fps") else ""
	queue_redraw()


func _draw() -> void:
	var r := Config.num("hud.crosshair") * 0.5
	if r <= 0.0:
		return
	var c := size * 0.5
	draw_circle(c, r + 1.5, Color(0, 0, 0, 0.45), true, -1.0, true)
	draw_circle(c, r, Ui.color("accent") if prompt != "" else Color(1, 1, 1, 0.85), true, -1.0, true)
