class_name MapCamera
extends Camera3D
## Map camera, the same behaviour as the HTML version (Cam, camEye, camPitch, bindMapInput, renderFrame in 04-map.js):
## a target point on the board, a distance and a pitch that grows with the distance; the wheel zooms
## (×1.12 / ×0.89 per notch), dragging pans the board under the cursor; everything glides to its target
## at the same speed per second whatever the frame rate.

signal hover_changed(world_point: Vector3)
signal clicked(screen: Vector2)   # a left click that did not drag the map
signal dragged                    # the map was dragged

var tx := 0.0
var tz := 0.4
var dist := 13.0
var yaw := 0.0
var tyaw := 0.0      # the turn the camera glides to (Q / E, the compass button)
var ttx := 0.0
var ttz := 0.4
var tdist := 13.0
var world_size := Vector2(22.5, 15.0)
var min_dist := 0.55

## the map editor's brushes take the left button: the map is then dragged with the right or middle one
var left_locked := false
var key_k := 1.0        # the trailer studio: the keys move, turn and zoom slower (smoother shots)
var glide := .85        # how much of the way is left after a 60 Hz frame (higher — a softer, slower glide)
var zoom_keys := false  # the trailer studio: Z / X zoom in and out smoothly
var _down := false
var _moved := false
var _down_pos := Vector2.ZERO
var _last_pos := Vector2.ZERO


func _ready() -> void:
	fov = 38.0
	near = 0.1
	far = 100.0
	keep_aspect = Camera3D.KEEP_HEIGHT
	_apply()


func set_world(size: Vector2) -> void:
	world_size = size
	dist = size.x * 1.05
	tdist = dist
	tx = 0.0
	ttx = 0.0
	tz = 0.6
	ttz = 0.6


func look_at_point(p: Vector2, d: float = -1.0) -> void:
	ttx = p.x
	ttz = p.y
	if d > 0:
		tdist = clampf(d, min_dist, max_dist())


## the farthest the camera goes: the whole board, or the whole ball with room round it
func max_dist() -> float:
	return Globe.R * 4.2 if Globe.on else world_size.x * 1.25


## the ball on or off (MapView.set_globe): the view goes on over the same point of the board
func set_globe(on: bool) -> void:
	Globe.on = on
	tdist = clampf(tdist, min_dist, max_dist())
	dist = clampf(dist, min_dist, max_dist())
	if not on:
		ttx = clampf(ttx, -world_size.x / 2, world_size.x / 2)
		tx = ttx
	_applied = Vector4(INF, INF, INF, INF)


func pitch() -> float:
	return lerpf(.8, 1.1, clampf((dist - 3.0) / 15.0, 0.0, 1.0))


func eye() -> Vector3:
	var p := pitch()
	return Vector3(tx + sin(yaw) * cos(p) * dist, sin(p) * dist, tz + cos(yaw) * cos(p) * dist)


func _process(delta: float) -> void:
	Perf.begin("map_camera._process")
	_process_t(delta)
	Perf.end("map_camera._process")


func _process_t(delta: float) -> void:
	if Perf.off("still"):   # --off=still: the camera keeps gliding (to measure redraws while the map moves)
		ttx += sin(Time.get_ticks_msec() / 700.0) * .02
	if keys_on:
		_keys(minf(delta, .05))
	# a long frame (a game starting, a world shown) moves the glide by at most two frames' worth: no jump
	var dt := clampf(delta * 1000.0, 1.0, 34.0)
	var k := 1.0 - pow(glide, dt / 16.7)
	dist += (tdist - dist) * k
	tx += (ttx - tx) * k
	tz += (ttz - tz) * k
	yaw += (tyaw - yaw) * k
	# the glide ends on its target: closing in for ever by ever smaller steps kept the transform changing for
	# seconds after a move, and every layer that waits for the camera to stop redrew each frame
	if absf(tdist - dist) < tdist * 1e-5:
		dist = tdist
	if absf(ttx - tx) < 1e-5 * maxf(1.0, dist):
		tx = ttx
	if absf(ttz - tz) < 1e-5 * maxf(1.0, dist):
		tz = ttz
	if absf(tyaw - yaw) < 1e-4:
		yaw = tyaw
	# placed again only when it moved (a glide, a drag, a jump from outside): an unchanged transform lets
	# every cached layer keep its picture
	var now_at := Vector4(tx, tz, dist, yaw)
	if now_at != _applied:
		_applied = now_at
		_apply()


## the keyboard (04-map.js): W A S D / arrows move the board along the screen, Q / E turn the camera
var keys_on := false   # set by main: in the game, no dialog, no text field in focus


func _keys(dt: float) -> void:
	var mv := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		mv.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		mv.x += 1
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		mv.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		mv.y += 1
	var rot := 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		rot -= 1
	if Input.is_physical_key_pressed(KEY_E):
		rot += 1
	var zm := 0.0
	if zoom_keys:
		if Input.is_physical_key_pressed(KEY_Z):
			zm -= 1
		if Input.is_physical_key_pressed(KEY_X):
			zm += 1
	if mv == Vector2.ZERO and rot == 0 and zm == 0:
		return
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_ALT) or Input.is_key_pressed(KEY_META):
		return
	tyaw += rot * 1.4 * dt * key_k
	if zm != 0:
		tdist = clampf(tdist * exp(zm * .9 * dt * key_k), min_dist, max_dist())
	if mv != Vector2.ZERO:
		# along the screen: "up" goes away from the camera whatever its turn
		var s := dist * 1.5 * dt * key_k
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var right := Vector2(cos(yaw), -sin(yaw))
		var d := (right * mv.x - fwd * mv.y).normalized() * s
		if Globe.on:
			_globe_move(d.x, d.y, true)
			return
		var mxx := minf(world_size.x / 2 - .5, dist * .28)
		var mzz := minf(world_size.y / 2 - .4, dist * .2)
		ttx = clampf(ttx + d.x, -world_size.x / 2 + mxx, world_size.x / 2 - mxx)
		ttz = clampf(ttz + d.y, -world_size.y / 2 + mzz, world_size.y / 2 - mzz * .3)


## back to the standard view: north up, the nearest whole turn (no spinning round)
func reset_turn() -> void:
	var n := roundf(yaw / TAU) * TAU
	tyaw = n
	# the remaining angle the short way
	var d := wrapf(yaw - n, -PI, PI)
	yaw = n + d


var _applied := Vector4(INF, INF, INF, INF)


func _apply() -> void:
	if Globe.on:
		# over the ball: straight down from afar, tilted towards the horizon close to the ground; Q / E turn
		# the view about the point looked at
		var n := Globe.p3(tx, tz).normalized()
		var p0 := n * Globe.R
		var up := Globe.north(tx, tz).rotated(n, -yaw)
		var t := (PI / 2 - pitch()) * clampf(1.0 - (dist - 1.5) / 6.0, 0, 1)
		global_position = p0 + (n * cos(t) - up * sin(t)) * dist
		look_at(p0, up)
		return
	var e := eye()
	global_position = e
	look_at(Vector3(tx, 0, tz), Vector3.UP)


## a point of the board (y: up from it) on the screen; on the ball a point on its far side is hidden
func proj(w: Vector3) -> Vector2:
	if Globe.on:
		return unproject_position(Globe.p3(w.x, w.z, w.y))
	return unproject_position(w)


## true when a point of the board is not to be drawn: behind the camera, or round the far side of the ball
func behind(w: Vector3) -> bool:
	if Globe.on:
		var p := Globe.p3(w.x, w.z, w.y)
		if is_position_behind(p):
			return true
		return p.normalized().dot(global_position - p) < 0.0
	return is_position_behind(w)


## a point of the board seen from the camera at once (null: hidden)
func scr(x: float, z: float) -> Variant:
	var w := Vector3(x, 0, z)
	return null if behind(w) else proj(w)


## the move of the point looked at over the ball: x round it (wrapping), z towards the poles
func _globe_move(dx: float, dz: float, glide_: bool) -> void:
	var sp := Globe.span_x()
	var lim := world_size.y / 2 * .98
	if glide_:
		ttx = wrapf(ttx + dx, -sp / 2, sp / 2)
		ttz = clampf(ttz + dz, -lim, lim)
		if absf(ttx - tx) > sp / 2:   # the glide goes the short way round
			tx += sp * signf(ttx - tx)
	else:
		tx = wrapf(tx + dx, -sp / 2, sp / 2)
		tz = clampf(tz + dz, -lim, lim)
		ttx = tx
		ttz = tz


## The point on the board plane (y = 0) under a screen position, or null.
func pick_plane(screen: Vector2) -> Variant:
	var o := project_ray_origin(screen)
	var d := project_ray_normal(screen)
	if Globe.on:   # where the ray meets the ball, as the point of the board there
		var b := o.dot(d)
		var c := o.dot(o) - Globe.R * Globe.R
		var disc := b * b - c
		if disc < 0:
			return null
		var t0 := -b - sqrt(disc)
		if t0 < 0:
			return null
		var f := Globe.flat(o + d * t0)
		return Vector3(f.x, 0, f.y)
	if absf(d.y) < 1e-6:
		return null
	var t := -o.y / d.y
	if t < 0:
		return null
	return o + d * t


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN) and get_viewport().gui_get_hovered_control() == null:
			var f := 1.12 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else .89
			tdist = clampf(tdist * f, min_dist, max_dist())
		elif (mb.button_index == MOUSE_BUTTON_LEFT and not left_locked) or mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.button_index != MOUSE_BUTTON_LEFT and not mb.pressed and not _down:
				return
			if not mb.pressed and _down and not _moved and mb.button_index == MOUSE_BUTTON_LEFT:
				clicked.emit(mb.position)
			_down = mb.pressed
			_moved = false
			_down_pos = mb.position
			_last_pos = mb.position
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _down:
			if mm.position.distance_to(_down_pos) > 4.0:
				if not _moved:
					dragged.emit()
				_moved = true
			if _moved and Globe.on:   # the ball turns under the pointer (off the ball: by the pointer's move)
				var q0: Variant = pick_plane(_last_pos)
				var q1: Variant = pick_plane(mm.position)
				var rel: Vector2 = mm.position - _last_pos
				_last_pos = mm.position
				var g := Vector2.ZERO
				if q0 != null and q1 != null:
					g = Vector2(wrapf(q0.x - q1.x, -Globe.span_x() / 2, Globe.span_x() / 2), q0.z - q1.z)
				else:
					var k := (Globe.R + dist) * .0022 / Globe.R / Globe.az
					g = Vector2(-rel.x, -rel.y).rotated(-yaw) * k
				if g.length() > dist * .25 + .5:
					g = g.normalized() * (dist * .25 + .5)
				_globe_move(g.x, g.y, false)
			elif _moved:
				var p0: Variant = pick_plane(_last_pos)
				var p1: Variant = pick_plane(mm.position)
				_last_pos = mm.position
				if p0 != null and p1 != null:
					var dx: float = p0.x - p1.x
					var dz: float = p0.z - p1.z
					var l := Vector2(dx, dz).length()
					var mx := dist * .12
					if l > mx:
						dx *= mx / l
						dz *= mx / l
					var mxx := minf(world_size.x / 2 - .5, dist * .28)
					var mzz := minf(world_size.y / 2 - .4, dist * .2)
					tx = clampf(tx + dx, -world_size.x / 2 + mxx, world_size.x / 2 - mxx)
					tz = clampf(tz + dz, -world_size.y / 2 + mzz, world_size.y / 2 - mzz * .3)
					ttx = tx
					ttz = tz
		else:
			var p: Variant = pick_plane(mm.position)
			if p != null:
				hover_changed.emit(p)
