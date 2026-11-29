class_name GlobeButton
extends Button
## A round glass button over the compass: the map as a ball or flat (G). It shows the view it turns to — a
## ball on the flat map, a flat sheet on the ball.


func _ready() -> void:
	custom_minimum_size = Vector2(44, 44)
	size = custom_minimum_size
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for k in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(k, StyleBoxEmpty.new())
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	pressed.connect(queue_redraw)


var _was := false


func _process(_delta: float) -> void:
	if Globe.on != _was:
		_was = Globe.on
		queue_redraw()
	var k := Keys.key("globe")
	var kt := (" (%s)" % OS.get_keycode_string(k)) if k else ""
	var t := ("Плоска мапа%s\nРозгорнути кулю назад на площину." % kt) if Globe.on else ("Мапа кулею%s\nОбгорнути мапу навколо кулі: тягніть, щоб повертати, колесо — наближення." % kt)
	if tooltip_text != t:
		tooltip_text = t


func _draw() -> void:
	var c := size / 2
	var r := size.x / 2 - 1
	var hov := is_hovered()
	draw_circle(c, r, Color(11 / 255.0, 17 / 255.0, 25 / 255.0, .82), true, -1.0, true)
	draw_arc(c, r, 0, TAU, 48, Ui.ACCENT if hov else Ui.LINE_HI, 1.0, true)
	var col: Color = Ui.ACCENT if hov else Ui.FG2
	if Globe.on:   # a flat sheet with its grid
		var rc := Rect2(c - Vector2(11, 7.5), Vector2(22, 15))
		draw_rect(rc, col, false, 1.5, true)
		draw_line(Vector2(c.x, rc.position.y), Vector2(c.x, rc.end.y), Color(col, .7), 1.0, true)
		draw_line(Vector2(rc.position.x, c.y), Vector2(rc.end.x, c.y), Color(col, .7), 1.0, true)
	else:   # a ball with a meridian and the equator
		var R := 11.0
		draw_arc(c, R, 0, TAU, 40, col, 1.5, true)
		var pts := PackedVector2Array()
		for i in 33:
			var a := i / 32.0 * TAU
			pts.append(c + Vector2(cos(a) * R * .42, sin(a) * R))
		draw_polyline(pts, Color(col, .8), 1.0, true)
		draw_line(c - Vector2(R, 0), c + Vector2(R, 0), Color(col, .8), 1.0, true)
		draw_arc(c + Vector2(0, -R * .55), R * .84, PI * .17, PI * .83, 16, Color(col, .5), 1.0, true)
