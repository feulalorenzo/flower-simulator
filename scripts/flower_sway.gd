extends Node3D
## Leggero ondeggiamento del fiore nel vento.
## Ruota attorno alla base dello stelo (l'origine del nodo padre, a livello del suolo).

@export var sway_degrees: float = 2.2
@export var gust_degrees: float = 3.5
@export var speed: float = 1.1
@export var wind_direction: Vector2 = Vector2(0.8, -0.6)

var _rest: Transform3D
var _t: float = 0.0
var _noise := FastNoiseLite.new()


func _ready() -> void:
	_rest = transform
	_noise.frequency = 0.15
	_noise.seed = 3


func _process(delta: float) -> void:
	_t += delta
	var wd := wind_direction.normalized()
	# asse di rotazione perpendicolare al vento
	var axis := Vector3(-wd.y, 0.0, wd.x).normalized()
	var gust := clampf(_noise.get_noise_1d(_t * 4.0) * 0.5 + 0.5, 0.0, 1.0)
	var a := sin(_t * speed) * sway_degrees + sin(_t * speed * 2.7 + 1.3) * sway_degrees * 0.3
	a += gust * gust * gust_degrees
	var side := sin(_t * speed * 0.73 + 2.0) * sway_degrees * 0.35
	var b := Basis(axis, deg_to_rad(a)) * Basis(Vector3(wd.x, 0.0, wd.y), deg_to_rad(side))
	transform = Transform3D(b, Vector3.ZERO) * _rest
