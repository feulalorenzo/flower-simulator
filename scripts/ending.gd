extends Node3D
## Finale: conta il tempo di gioco reale (cumulativo tra le sessioni, salvato in user://)
## e, dopo 24 ore, fa cadere un meteorite in vista del fiore: scia infuocata,
## esplosione, lampo, onda d'urto sull'erba, dissolvenza in nero e "The End".
## Quando compare "The End" il contatore torna a zero: al riavvio si ricomincia da capo.
## Se si chiude il gioco durante la caduta, il finale riparte alla sessione successiva.

const END_AFTER_SECONDS := 86400.0   # 24 ore reali di gioco
const SAVE_INTERVAL := 30.0
const START_DELAY := 8.0             # secondi dall'avvio prima che il finale possa partire
const SAVE_SECTION := "finale"
const SAVE_KEY := "played_seconds"
const SHOCKWAVE_MAX_RADIUS := 260.0

@export var terrain: Node3D
@export var flower: Node3D
@export var camera_arm: Node3D

@export_group("Meteorite")
@export var impact_distance: float = 70.0   ## distanza dell'impatto dal fiore, davanti alla camera
@export var fall_time: float = 7.0
@export var meteor_size: float = 4.0
@export var shockwave_speed: float = 55.0

var save_path := "user://playtime.cfg"
var played_seconds: float = 0.0

var _session_time: float = 0.0
var _save_timer: float = 0.0
var _running := false
var _shake: float = 0.0

@onready var _meteor: Node3D = $Meteora
@onready var _rock: MeshInstance3D = $Meteora/Roccia
@onready var _meteor_light: OmniLight3D = $Meteora/Luce
@onready var _fire: GPUParticles3D = $Meteora/Fuoco
@onready var _smoke: GPUParticles3D = $Meteora/Fumo
@onready var _explosion: Node3D = $Esplosione
@onready var _flash_light: OmniLight3D = $Esplosione/Lampo
@onready var _screen_flash: ColorRect = $Schermo/Lampo
@onready var _black: ColorRect = $Schermo/Nero
@onready var _the_end: Label = $Schermo/Fine


func _ready() -> void:
	_load()
	RenderingServer.global_shader_parameter_set(&"shockwave_strength", 0.0)


func _process(delta: float) -> void:
	if _shake > 0.0:
		_update_shake(delta)
	if _running:
		return
	_session_time += delta
	played_seconds += delta
	_save_timer += delta
	if _save_timer >= SAVE_INTERVAL:
		_save_timer = 0.0
		_save()
	if played_seconds >= END_AFTER_SECONDS and _session_time >= START_DELAY:
		_start_ending()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		_save()


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(save_path) == OK:
		played_seconds = maxf(float(cfg.get_value(SAVE_SECTION, SAVE_KEY, 0.0)), 0.0)


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(SAVE_SECTION, SAVE_KEY, played_seconds)
	cfg.save(save_path)


func _start_ending() -> void:
	if _running:
		return
	_running = true
	_save()

	var cam := get_viewport().get_camera_3d()
	var origin: Vector3 = flower.global_position if flower else cam.global_position
	var fwd := -cam.global_basis.z if cam else Vector3.FORWARD
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP).normalized()
	var impact := origin + fwd * impact_distance
	impact.y = _ground_height(impact, origin.y)
	var start := impact + fwd * 380.0 + side * 200.0 + Vector3.UP * 330.0

	# la camera smette di rispondere al mouse e si gira verso il punto d'impatto
	if camera_arm:
		camera_arm.set_process_unhandled_input(false)
		var to := impact - camera_arm.global_position
		var yaw := atan2(-to.x, -to.z)
		var t := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t.tween_method(func(a: float) -> void: camera_arm.rotation.y = a,
				camera_arm.rotation.y, camera_arm.rotation.y + wrapf(yaw - camera_arm.rotation.y, -PI, PI), 3.0)
		t.tween_property(camera_arm, "rotation:x", 0.1, 3.0)

	# caduta
	var aabb := _rock.get_aabb()
	var s := meteor_size / maxf(aabb.get_longest_axis_size(), 0.01)
	_rock.scale = Vector3.ONE * s
	_rock.position = -aabb.get_center() * s
	_meteor.global_position = start
	_meteor.visible = true
	_fire.emitting = true
	_smoke.emitting = true
	_play($SuonoMeteora)
	var fall := create_tween().set_parallel()
	fall.tween_property(_meteor, "global_position", impact, fall_time)
	fall.tween_property(_meteor, "rotation", Vector3(5.0, 3.0, 2.0), fall_time)
	fall.tween_property(_meteor_light, "light_energy", 18.0, fall_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await fall.finished

	_impact(impact, origin)

	await get_tree().create_timer(6.0, false).timeout
	var fade := create_tween()
	fade.tween_property(_black, "modulate:a", 1.0, 4.0)
	# anche pioggia e vento si spengono insieme all'immagine
	var amb := AudioServer.get_bus_index(&"Ambience")
	if amb >= 0:
		fade.parallel().tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(amb, v),
				AudioServer.get_bus_volume_db(amb), -60.0, 4.0)
	fade.tween_interval(1.0)
	fade.tween_property(_the_end, "modulate:a", 1.0, 3.0)
	await fade.finished

	# finale visto: si ricomincia da zero alla prossima partita
	played_seconds = 0.0
	_save()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _impact(impact: Vector3, origin: Vector3) -> void:
	_meteor.visible = false
	_fire.emitting = false
	_smoke.emitting = false
	_meteor_light.light_energy = 0.0
	_play($SuonoEsplosione)

	_explosion.global_position = impact
	for p in _explosion.get_children():
		if p is GPUParticles3D:
			p.restart()
			p.emitting = true

	var t := create_tween().set_parallel()
	_flash_light.light_energy = 60.0
	t.tween_property(_flash_light, "light_energy", 0.0, 4.0).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_screen_flash.modulate.a = 0.95
	t.tween_property(_screen_flash, "modulate:a", 0.0, 1.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	# onda d'urto: un anello che si allarga e piega l'erba
	RenderingServer.global_shader_parameter_set(&"shockwave_origin", impact)
	t.tween_method(_set_shockwave, 0.0, SHOCKWAVE_MAX_RADIUS, SHOCKWAVE_MAX_RADIUS / shockwave_speed)

	# quando l'onda raggiunge il fiore: scossa della camera e del fiore
	var arrive := impact.distance_to(origin) / shockwave_speed
	var hit := create_tween()
	hit.tween_interval(arrive)
	hit.tween_callback(func() -> void: _shake = 1.0)
	if flower:
		hit.tween_property(flower, "shock_degrees", 28.0, 0.15).set_ease(Tween.EASE_OUT)
		hit.tween_property(flower, "shock_degrees", 0.0, 2.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _set_shockwave(radius: float) -> void:
	RenderingServer.global_shader_parameter_set(&"shockwave_radius", radius)
	RenderingServer.global_shader_parameter_set(&"shockwave_strength", 1.6 * (1.0 - radius / SHOCKWAVE_MAX_RADIUS))


func _update_shake(delta: float) -> void:
	_shake = maxf(_shake - delta * 0.6, 0.0)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var k := _shake * _shake * 0.12
	cam.h_offset = randf_range(-1.0, 1.0) * k
	cam.v_offset = randf_range(-1.0, 1.0) * k


func _ground_height(p: Vector3, fallback: float) -> float:
	if terrain:
		var data: Object = terrain.get(&"data")
		if data and data.has_method(&"get_height"):
			var h: float = data.get_height(p)
			if not is_nan(h):
				return h
	return fallback


func _play(player: AudioStreamPlayer) -> void:
	# suonano solo se hanno uno stream (SuonoMeteora per ora è vuoto)
	if player.stream:
		player.play()
