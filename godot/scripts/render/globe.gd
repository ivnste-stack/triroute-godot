class_name Globe
extends RefCounted
## The map as a ball: the flat board (x east, z south, world units) wrapped onto a sphere about the origin.
## Longitude grows with x, latitude with −z; the scale is the same both ways at the equator (a town keeps its
## shape in the middle of the map) and the board takes 81° of latitude each way, so it covers part of the ball
## — the rest is open sea. A world wider than twice its height wraps all the way round.
## Every layer goes through MapCamera.proj / behind, which ask here when the ball is on.

const LAT := .9 * PI / 2   # the board's top and bottom edge: 81° north and south

static var on := false
static var size := Vector2(22.5, 15.0)
static var R := 5.3        # the ball's radius in world units
static var ax := .19       # radians of longitude a world unit
static var az := .19       # radians of latitude a world unit


## the ball for a world of this size
static func setup(world_size: Vector2) -> void:
	size = world_size
	az = 2.0 * LAT / world_size.y
	ax = minf(az, TAU / world_size.x)   # no more than once round
	R = 1.0 / az


## the point of the ball over a point of the board (h: up from the surface)
static func p3(x: float, z: float, h: float = 0.0) -> Vector3:
	var lon := x * ax
	var lat := -z * az
	var r := R + h
	return Vector3(r * cos(lat) * sin(lon), r * sin(lat), r * cos(lat) * cos(lon))


## the point of the board under a point of the ball
static func flat(p: Vector3) -> Vector2:
	var l := p.length()
	if l < 1e-6:
		return Vector2.ZERO
	var lat := asin(clampf(p.y / l, -1, 1))
	var lon := atan2(p.x, p.z)
	return Vector2(lon / ax, -lat / az)


## how far round the ball the board's x goes: a full turn of longitude in world units
static func span_x() -> float:
	return TAU / ax


## the north on the ball at a point of the board (a unit tangent)
static func north(x: float, z: float) -> Vector3:
	var lon := x * ax
	var lat := -z * az
	return Vector3(-sin(lat) * sin(lon), cos(lat), -sin(lat) * cos(lon))
