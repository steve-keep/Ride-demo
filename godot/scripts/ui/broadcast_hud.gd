class_name BroadcastHud
extends CanvasLayer

## Minimal broadcast-style telemetry HUD with translucent dark slate cards:
## - Top-left: live speed (km/h), grade (%), and target power (W)
## - Top-right: FPS counter via Engine.get_frames_per_second()
## - Bottom-center: touch-friendly HSlider for Watts (0–500 W)

signal watts_changed(watts: float)

var _root_margin: MarginContainer
var _speed_value: Label
var _grade_value: Label
var _power_value: Label
var _fps_value: Label
var _slider_watts_value: Label
var _watts_slider: HSlider

const COL_BG := Color(0.06, 0.08, 0.11, 0.74)
const COL_BORDER := Color(1.0, 1.0, 1.0, 0.12)
const COL_TEXT_PRIMARY := Color(0.94, 0.93, 0.90, 0.98)
const COL_TEXT_MUTED := Color(0.68, 0.71, 0.74, 0.88)
const COL_ACCENT := Color(0.84, 0.65, 0.34, 1.0)      # restrained warm amber
const COL_CLIMB := Color(0.86, 0.56, 0.36, 0.98)       # muted terracotta uphill
const COL_DESCENT := Color(0.56, 0.73, 0.68, 0.98)     # muted coastal sage downhill


func build_hud(initial_watts: float = 200.0) -> void:
	layer = 10

	_root_margin = MarginContainer.new()
	_root_margin.name = "SafeAreaMargin"
	_root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_margin)

	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_margin.add_child(layout)

	# Top telemetry row.
	var top_row := HBoxContainer.new()
	top_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(top_row)

	var telemetry_card: PanelContainer = _create_card(16, 10)
	telemetry_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(telemetry_card)

	var metric_row := HBoxContainer.new()
	metric_row.add_theme_constant_override("separation", 22)
	metric_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	telemetry_card.add_child(metric_row)

	_speed_value = _add_metric(metric_row, "SPEED", "0.0", "km/h", 28)
	_add_divider(metric_row)
	_grade_value = _add_metric(metric_row, "GRADE", "+0.0%", "", 24)
	_add_divider(metric_row)
	_power_value = _add_metric(metric_row, "POWER", str(int(round(initial_watts))), "W", 24)

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(top_spacer)

	var fps_card: PanelContainer = _create_card(14, 10)
	fps_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(fps_card)
	_fps_value = _add_metric(fps_card, "FPS", "60", "", 20)

	# Center viewport spacer keeps road view unobstructed.
	var mid_spacer := Control.new()
	mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(mid_spacer)

	# Bottom-center Watts slider control card.
	var bottom_wrap := HBoxContainer.new()
	bottom_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(bottom_wrap)

	var control_card: PanelContainer = _create_card(20, 14)
	control_card.custom_minimum_size = Vector2(460.0, 0.0)
	bottom_wrap.add_child(control_card)

	var control_vbox := VBoxContainer.new()
	control_vbox.add_theme_constant_override("separation", 8)
	control_card.add_child(control_vbox)

	var slider_header := HBoxContainer.new()
	control_vbox.add_child(slider_header)

	var slider_title := Label.new()
	slider_title.text = "TARGET POWER"
	slider_title.add_theme_font_size_override("font_size", 11)
	slider_title.add_theme_color_override("font_color", COL_TEXT_MUTED)
	slider_header.add_child(slider_title)

	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider_header.add_child(header_spacer)

	_slider_watts_value = Label.new()
	_slider_watts_value.text = "%d W" % int(round(initial_watts))
	_slider_watts_value.add_theme_font_size_override("font_size", 16)
	_slider_watts_value.add_theme_color_override("font_color", COL_ACCENT)
	slider_header.add_child(_slider_watts_value)

	var slider_row := HBoxContainer.new()
	slider_row.add_theme_constant_override("separation", 12)
	control_vbox.add_child(slider_row)

	var min_lbl := Label.new()
	min_lbl.text = "0"
	min_lbl.add_theme_font_size_override("font_size", 12)
	min_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	slider_row.add_child(min_lbl)

	_watts_slider = HSlider.new()
	_watts_slider.name = "WattsSlider"
	_watts_slider.min_value = 0.0
	_watts_slider.max_value = 500.0
	_watts_slider.step = 5.0
	_watts_slider.value = clampf(initial_watts, 0.0, 500.0)
	_watts_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_watts_slider.custom_minimum_size = Vector2(260.0, 44.0) # Comfortable Android touch height
	_style_slider(_watts_slider)
	_watts_slider.value_changed.connect(_on_slider_value_changed)
	slider_row.add_child(_watts_slider)

	var max_lbl := Label.new()
	max_lbl.text = "500 W"
	max_lbl.add_theme_font_size_override("font_size", 12)
	max_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	slider_row.add_child(max_lbl)

	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)


func update_telemetry(speed_kmh: float, grade_percent: float, watts: float) -> void:
	if _speed_value == null:
		return

	_speed_value.text = "%.1f" % speed_kmh

	var sign_str: String = "+" if grade_percent >= 0.0 else ""
	_grade_value.text = "%s%.1f%%" % [sign_str, grade_percent]
	if grade_percent >= 2.5:
		_grade_value.add_theme_color_override("font_color", COL_CLIMB)
	elif grade_percent <= -2.0:
		_grade_value.add_theme_color_override("font_color", COL_DESCENT)
	else:
		_grade_value.add_theme_color_override("font_color", COL_TEXT_PRIMARY)

	var rounded_w: int = int(round(watts))
	_power_value.text = str(rounded_w)
	_slider_watts_value.text = "%d W" % rounded_w
	_fps_value.text = str(Engine.get_frames_per_second())


func _on_slider_value_changed(value: float) -> void:
	watts_changed.emit(value)


func _apply_safe_area() -> void:
	if _root_margin == null:
		return
	var base_pad: int = 20
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var win: Vector2i = DisplayServer.window_get_size()

	var pad_left: int = base_pad
	var pad_top: int = base_pad
	var pad_right: int = base_pad
	var pad_bottom: int = base_pad

	if (OS.has_feature("android") or OS.has_feature("mobile")) and win.x > 0 and win.y > 0 and safe.size.x > 0 and safe.size.y > 0:
		var vp_size: Vector2 = get_viewport().get_visible_rect().size
		var sx: float = vp_size.x / float(win.x)
		var sy: float = vp_size.y / float(win.y)
		pad_left = maxi(base_pad, int(ceil(float(safe.position.x) * sx)) + 12)
		pad_top = maxi(base_pad, int(ceil(float(safe.position.y) * sy)) + 10)
		pad_right = maxi(base_pad, int(ceil(float(win.x - safe.end.x) * sx)) + 12)
		pad_bottom = maxi(base_pad, int(ceil(float(win.y - safe.end.y) * sy)) + 12)

	_root_margin.add_theme_constant_override("margin_left", pad_left)
	_root_margin.add_theme_constant_override("margin_top", pad_top)
	_root_margin.add_theme_constant_override("margin_right", pad_right)
	_root_margin.add_theme_constant_override("margin_bottom", pad_bottom)


func _create_card(pad_h: int, pad_v: int) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = COL_BG
	style.border_color = COL_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = pad_h
	style.content_margin_right = pad_h
	style.content_margin_top = pad_v
	style.content_margin_bottom = pad_v
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _add_metric(parent: Control, label_text: String, initial_value: String, unit_text: String, font_size: int) -> Label:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(col)

	var caption := Label.new()
	caption.text = label_text
	caption.add_theme_font_size_override("font_size", 10)
	caption.add_theme_color_override("font_color", COL_TEXT_MUTED)
	col.add_child(caption)

	var value_row := HBoxContainer.new()
	value_row.add_theme_constant_override("separation", 4)
	value_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(value_row)

	var value_lbl := Label.new()
	value_lbl.text = initial_value
	value_lbl.add_theme_font_size_override("font_size", font_size)
	value_lbl.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	value_row.add_child(value_lbl)

	if not unit_text.is_empty():
		var unit_lbl := Label.new()
		unit_lbl.text = unit_text
		unit_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		unit_lbl.add_theme_font_size_override("font_size", 11)
		unit_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
		unit_lbl.custom_minimum_size = Vector2(0.0, float(font_size))
		value_row.add_child(unit_lbl)

	return value_lbl


func _add_divider(parent: Control) -> void:
	var div := ColorRect.new()
	div.color = Color(1.0, 1.0, 1.0, 0.12)
	div.custom_minimum_size = Vector2(1.0, 32.0)
	div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(div)


func _style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1.0, 1.0, 1.0, 0.18)
	track.set_corner_radius_all(4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4

	var fill := StyleBoxFlat.new()
	fill.bg_color = COL_ACCENT
	fill.set_corner_radius_all(4)
	fill.content_margin_top = 4
	fill.content_margin_bottom = 4

	var grabber_tex: ImageTexture = _create_circle_texture(26, COL_TEXT_PRIMARY)
	var grabber_hi_tex: ImageTexture = _create_circle_texture(30, COL_ACCENT)

	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	slider.add_theme_icon_override("grabber", grabber_tex)
	slider.add_theme_icon_override("grabber_highlight", grabber_hi_tex)


static func _create_circle_texture(size: int, fill_col: Color) -> ImageTexture:
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var center: float = (float(size) - 1.0) * 0.5
	var radius: float = center - 1.0
	for y in range(size):
		for x in range(size):
			var dist: float = Vector2(float(x) - center, float(y) - center).length()
			if dist <= radius - 1.0:
				img.set_pixel(x, y, fill_col)
			elif dist <= radius:
				var a: float = clampf(radius - dist, 0.0, 1.0)
				img.set_pixel(x, y, Color(fill_col.r, fill_col.g, fill_col.b, a))
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)
