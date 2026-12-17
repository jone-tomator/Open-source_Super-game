class_name Ui
## Windows, buttons and texts in the colours of the current branch.


static func color(key: String) -> Color:
	return Color(str((Look.theme.get("ui", {}) as Dictionary).get(key, "#808080")))


static func flat(c: Color, radius := 10, margin := 14, border := 0, border_color := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius if not Models.tech() else mini(radius, 3))
	s.set_content_margin_all(margin)
	s.set_border_width_all(border)
	s.border_color = border_color
	s.anti_aliasing_size = 0.7
	return s


## The background of a window: opaque enough to read long texts over a busy room.
static func window() -> StyleBoxFlat:
	return flat(Color(color("panel"), maxf(0.97, Config.num("hud.opacity"))), 14, 20, 1, Color(color("accent"), 0.45))


static func font(bold := false) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Noto Sans"] if Models.tech() else ["Georgia", "Noto Serif", "DejaVu Serif"])
	f.font_weight = 700 if bold else 400
	return f


static func theme() -> Theme:
	var t := Theme.new()
	var accent := color("accent")
	var row := color("row")
	var text := color("text")
	t.default_font_size = 18
	t.set_stylebox("panel", "PanelContainer", flat(Color(color("panel"), Config.num("hud.opacity")), 14, 18, 1, Color(accent, 0.35)))
	for c: String in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", c, flat(row, 8, 10, 1, Color(accent, 0.25)))
		t.set_stylebox("hover", c, flat(row.lightened(0.10), 8, 10, 1, accent))
		t.set_stylebox("pressed", c, flat(accent.darkened(0.35), 8, 10, 1, accent))
		t.set_stylebox("focus", c, flat(Color.TRANSPARENT, 8, 10, 2, Color(accent, 0.7)))
		t.set_stylebox("disabled", c, flat(Color(row, 0.45), 8, 10))
		t.set_color("font_color", c, text)
		t.set_color("font_hover_color", c, Color.WHITE)
		t.set_color("font_pressed_color", c, Color.WHITE)
		t.set_color("font_disabled_color", c, Color(text, 0.35))
	for c: String in ["LineEdit", "SpinBox"]:
		t.set_stylebox("normal", c, flat(color("panel").darkened(0.35), 8, 9, 1, Color(accent, 0.3)))
		t.set_stylebox("focus", c, flat(Color.TRANSPARENT, 8, 9, 2, accent))
		t.set_color("font_color", c, text)
	t.set_color("font_color", "Label", text)
	t.set_color("font_color", "CheckButton", text)
	t.set_stylebox("slider", "HSlider", flat(color("panel").darkened(0.4), 4, 3))
	t.set_stylebox("grabber_area", "HSlider", flat(accent.darkened(0.25), 4, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", flat(accent, 4, 3))
	t.set_stylebox("background", "ProgressBar", flat(Color(0, 0, 0, 0.5), 6, 0))
	t.set_stylebox("fill", "ProgressBar", flat(accent, 6, 0))
	t.set_stylebox("scroll", "VScrollBar", flat(Color(0, 0, 0, 0.25), 4, 3))
	t.set_stylebox("grabber", "VScrollBar", flat(Color(accent, 0.5), 4, 3))
	t.set_stylebox("grabber_highlight", "VScrollBar", flat(accent, 4, 3))
	t.set_stylebox("panel", "PopupMenu", flat(color("panel"), 8, 8, 1, Color(accent, 0.5)))
	t.set_stylebox("hover", "PopupMenu", flat(row.lightened(0.15), 6, 6))
	t.set_stylebox("panel", "TooltipPanel", flat(color("panel"), 8, 10, 1, accent))
	t.set_color("font_color", "TooltipLabel", text)
	return t


## 6 and not 6.0, because every number of a JSON message arrives with decimals.
static func number(v: float) -> String:
	return str(int(v)) if v == floorf(v) and absf(v) < 1e9 else str(snappedf(v, 0.0001))


static func label(text: String, size := 18, c := Color.TRANSPARENT, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	if c != Color.TRANSPARENT:
		l.add_theme_color_override("font_color", c)
	if bold:
		l.add_theme_font_override("font", font(true))
	return l


## A text that goes to the next line instead of making its window wider.
static func paragraph(text: String, size := 16, c := Color.TRANSPARENT) -> Label:
	var l := label(text, size, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func button(text: String, action: Callable, size := 18) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(action)
	return b


static func column(gap := 10) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", gap)
	return c


static func line(gap := 10) -> HBoxContainer:
	var c := HBoxContainer.new()
	c.add_theme_constant_override("separation", gap)
	return c


## Text over the 3D picture, readable on any background.
static func outlined(l: Label, width := 6) -> Label:
	l.add_theme_constant_override("outline_size", width)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	return l
