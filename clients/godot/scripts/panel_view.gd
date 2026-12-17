class_name PanelView
extends PanelContainer
## A window described by the server: title, sections, rows, buttons. It shows the ledger of the tavern, the sheet of a hero,
## the implants of a mercenary... and whatever somebody invents next.

signal pressed(action: String, argument: String)
signal close_wanted

var _title := Ui.label("", 28, Ui.color("accent"), true)
var _content := Ui.column(16)
var _scroll := ScrollContainer.new()
var _last := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	add_theme_stylebox_override("panel", Ui.window())
	var column := Ui.column(14)
	add_child(column)
	var head := Ui.line()
	column.add_child(head)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	head.add_child(Ui.button(Config.t("ui.close"), close_wanted.emit))
	_scroll.custom_minimum_size = Vector2(820, 560)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_right", 14)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(_content)
	_scroll.add_child(margin)


func show_panel(panel: Dictionary) -> void:
	var text := JSON.stringify(panel)
	if text == _last:
		return
	_last = text
	_title.text = panel.title
	for old in _content.get_children():
		old.queue_free()
	for s: Dictionary in panel.sections:
		var section := Ui.column(6)
		section.add_child(Ui.label(str(s.title), 19, Ui.color("accent")))
		if s.text != "":
			section.add_child(Ui.paragraph(str(s.text), 15, Ui.color("muted")))
		for r: Dictionary in s.rows:
			section.add_child(_row(r))
		_content.add_child(section)


func _row(r: Dictionary) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Ui.flat(Ui.color("row"), 8, 10))
	var line := Ui.line(14)
	box.add_child(line)
	var words := Ui.column(1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(Ui.paragraph(str(r.label), 18))
	if r.help != "":
		words.add_child(Ui.paragraph(str(r.help), 14, Ui.color("muted")))
	line.add_child(words)
	if r.has("max"):
		line.add_child(_pips(int(r.rank), int(r.max)))
	if r.value != "":
		var value := Ui.label(str(r.value), 18, Ui.color("text"), true)
		value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(value)
	if r.has("action"):
		var text := str(r.button) + ("   %s" % r.cost if r.has("cost") else "")
		var b := Ui.button(text, pressed.emit.bind(str(r.action), str(r.arg)), 17)
		b.disabled = not r.enabled
		b.custom_minimum_size.x = 150
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(b)
	return box


func _pips(rank: int, most: int) -> Control:
	if most > 8:
		return Ui.label("%d / %d" % [rank, most], 16)
	var line := Ui.line(4)
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for i in most:
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(13, 13)
		pip.add_theme_stylebox_override("panel", Ui.flat(Ui.color("accent") if i < rank else Color(Ui.color("muted"), 0.25), 4, 0))
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(pip)
	return line
