extends Node
## Meteo dinamico: sceglie nel tempo tra sereno, nuvoloso, pioggia e neve
## e fa da tramite (crossfade) a cielo, nebbia, sole, vento, precipitazioni,
## bagnato e accumulo di neve su erba e terreno, suoni di pioggia e vento,
## tuoni con lampi durante la pioggia.
## Tasto W: passa subito al tempo successivo (sempre con transizione graduale).

enum State { CLEAR, CLOUDY, RAIN, SNOW }
const STATE_NAMES := ["Sereno", "Nuvoloso", "Pioggia", "Neve"]

@export var environment: Environment
@export var sun: DirectionalLight3D
@export var terrain: Node3D
@export var rain: GPUParticles3D
@export var snow: GPUParticles3D
@export var pollen: GPUParticles3D
@export var flower: Node3D

@export_group("Audio")
@export var rain_sound: AmbientLoop
@export var wind_sound: AmbientLoop
@export var thunder_sound: AudioStreamPlayer
@export var max_thunders_per_rain: int = 2   ## tuoni isolati per ogni episodio di pioggia
@export var snow_muffle_hz: float = 900.0    ## low-pass del bus Ambience con la neve
@export_group("")

@export var start_state: State = State.CLEAR
@export var min_hold_time: float = 90.0     ## secondi minimi in uno stato
@export var max_hold_time: float = 210.0
@export var transition_time: float = 30.0   ## durata del passaggio automatico
@export var forced_transition_time: float = 12.0
@export var snow_build_time: float = 110.0  ## secondi di neve piena per l'accumulo completo
@export var snow_melt_time: float = 150.0
@export var wet_time: float = 35.0
@export var dry_time: float = 120.0

# Probabilità di passaggio da uno stato all'altro (righe: stato attuale)
const TRANSITIONS := {
	State.CLEAR: {State.CLOUDY: 1.0},
	State.CLOUDY: {State.CLEAR: 0.4, State.RAIN: 0.35, State.SNOW: 0.25},
	State.RAIN: {State.CLOUDY: 0.75, State.SNOW: 0.25},
	State.SNOW: {State.CLOUDY: 0.8, State.RAIN: 0.2},
}

# Parametri per stato. Le chiavi hanno un prefisso che dice dove finisce il valore:
#   sky:  parametro di sky_material   env:  proprietà dell'Environment
#   sun:  proprietà del nodo Sole     fx:   valore interno (vento, precipitazioni)
# Il sereno usa i valori attuali di scena e materiali; gli altri stati sovrascrivono.
const STATE_PARAMS := {
	State.CLOUDY: {
		"sky:cloud_coverage": 0.74,
		"sky:overcast": 0.35,
		"sky:cloud_shadow_color": Color(0.46, 0.5, 0.57),
		"sky:cloud_silver_lining": 0.8,
		"env:fog_density": 0.0022,
		"env:fog_light_color": Color(0.64, 0.69, 0.76),
		"env:volumetric_fog_density": 0.006,
		"env:adjustment_saturation": 1.0,
		"sun:light_energy": 0.8,
		"sun:light_color": Color(0.95, 0.93, 0.88),
		"fx:wind": 1.35,
		"fx:wind_speed": 1.2,
		"fx:pollen": 0.6,
	},
	State.RAIN: {
		"sky:cloud_coverage": 0.98,
		"sky:cloud_softness": 0.38,
		"sky:overcast": 0.88,
		"sky:overcast_color": Color(0.5, 0.53, 0.58),
		"sky:cloud_light_color": Color(0.66, 0.69, 0.73),
		"sky:cloud_shadow_color": Color(0.3, 0.33, 0.38),
		"sky:cloud_silver_lining": 0.0,
		"sky:exposure": 0.95,
		"env:fog_density": 0.0065,
		"env:fog_light_color": Color(0.48, 0.52, 0.57),
		"env:fog_sun_scatter": 0.0,
		"env:fog_sky_affect": 0.25,
		"env:volumetric_fog_density": 0.02,
		"env:volumetric_fog_albedo": Color(0.72, 0.75, 0.78),
		"env:adjustment_saturation": 0.84,
		"sun:light_energy": 0.22,
		"sun:light_color": Color(0.78, 0.84, 0.95),
		"fx:wind": 1.85,
		"fx:wind_speed": 1.55,
		"fx:rain": 1.0,
		"fx:pollen": 0.0,
	},
	State.SNOW: {
		"sky:cloud_coverage": 0.96,
		"sky:cloud_softness": 0.4,
		"sky:overcast": 0.82,
		"sky:overcast_color": Color(0.74, 0.77, 0.82),
		"sky:cloud_light_color": Color(0.86, 0.88, 0.92),
		"sky:cloud_shadow_color": Color(0.56, 0.59, 0.65),
		"sky:cloud_silver_lining": 0.0,
		"env:fog_density": 0.009,
		"env:fog_light_color": Color(0.76, 0.8, 0.87),
		"env:fog_sun_scatter": 0.0,
		"env:fog_sky_affect": 0.3,
		"env:volumetric_fog_density": 0.024,
		"env:volumetric_fog_albedo": Color(0.95, 0.96, 0.98),
		"env:adjustment_saturation": 0.78,
		"sun:light_energy": 0.32,
		"sun:light_color": Color(0.84, 0.9, 1.0),
		"fx:wind": 0.8,
		"fx:wind_speed": 0.85,
		"fx:snow": 1.0,
		"fx:pollen": 0.0,
	},
}

const FX_DEFAULTS := {"fx:wind": 1.0, "fx:wind_speed": 1.0, "fx:rain": 0.0, "fx:snow": 0.0, "fx:pollen": 1.0}

var state: State = State.CLEAR
var snow_cover: float = 0.0   ## accumulo di neve 0..1
var wetness: float = 0.0      ## bagnato 0..1

var _sky_mat: ShaderMaterial
var _targets := {}            # stato -> dizionario completo di parametri
var _current := {}
var _from := {}
var _to := {}
var _blend: float = 1.0
var _blend_time: float = 1.0
var _hold: float = 0.0
var _wind_time: float = 0.0
var _rng := RandomNumberGenerator.new()
var _gust_noise := FastNoiseLite.new()
var _time: float = 0.0
var _thunders_left: int = 0
var _thunder_timer: float = 0.0
var _flash: float = 0.0          # intensità del lampo in corso
var _flash_active := false
var _ambience_lowpass: AudioEffectLowPassFilter


func _ready() -> void:
	_rng.randomize()
	_gust_noise.frequency = 0.15
	_gust_noise.seed = 3   # stesso rumore delle raffiche del fiore
	var bus := AudioServer.get_bus_index(&"Ambience")
	if bus >= 0 and AudioServer.get_bus_effect_count(bus) > 0:
		_ambience_lowpass = AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter
	if environment and environment.sky:
		_sky_mat = environment.sky.sky_material as ShaderMaterial
	_build_targets()
	state = start_state
	_current = _targets[state].duplicate()
	_to = _current
	_apply_resources()
	_apply_effects()
	_hold = _rng.randf_range(min_hold_time, max_hold_time)
	_setup_terrain_snow.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_W:
		change_to(((state + 1) % State.size()) as State, forced_transition_time)


## Passa a un nuovo stato con una transizione graduale di `duration` secondi.
func change_to(new_state: State, duration: float = -1.0) -> void:
	state = new_state
	_from = _current.duplicate()
	_to = _targets[new_state]
	_blend = 0.0
	_blend_time = maxf(duration if duration > 0.0 else transition_time, 0.01)
	_hold = _blend_time + _rng.randf_range(min_hold_time, max_hold_time)
	if new_state == State.RAIN:
		_thunders_left = _rng.randi_range(1, max_thunders_per_rain)
		_thunder_timer = _blend_time + _rng.randf_range(10.0, 40.0)
	else:
		_thunders_left = 0
	print("Meteo: ", STATE_NAMES[new_state])


func _process(delta: float) -> void:
	_hold -= delta
	if _hold <= 0.0:
		change_to(_pick_next())

	if _blend < 1.0:
		_blend = minf(_blend + delta / _blend_time, 1.0)
		var k := smoothstep(0.0, 1.0, _blend)
		for key in _to:
			_current[key] = _lerp_value(_from[key], _to[key], k)
		_apply_resources()   # cielo, nebbia e sole cambiano solo durante le transizioni

	# bagnato e neve si accumulano / svaniscono lentamente, indipendenti dal crossfade
	var rain_amt: float = _current["fx:rain"]
	var snow_amt: float = _current["fx:snow"]
	if snow_amt > 0.3:
		snow_cover = minf(snow_cover + delta * snow_amt / snow_build_time, 1.0)
	else:
		snow_cover = maxf(snow_cover - delta / snow_melt_time, 0.0)
	if rain_amt > 0.3:
		wetness = minf(wetness + delta * rain_amt / wet_time, 1.0)
	else:
		# la neve che si scioglie lascia il terreno umido
		var target_wet := snow_cover * 0.5 if snow_amt <= 0.3 else 0.0
		wetness = move_toward(wetness, target_wet, delta / dry_time)

	_wind_time += delta * (float(_current["fx:wind_speed"]) - 1.0)
	_time += delta
	_update_thunder(delta)
	_apply_effects()
	_update_audio()


func _pick_next() -> State:
	var options: Dictionary = TRANSITIONS[state]
	var total := 0.0
	for s in options:
		total += options[s]
	var r := _rng.randf() * total
	for s in options:
		r -= options[s]
		if r <= 0.0:
			return s
	return options.keys()[0]


func _build_targets() -> void:
	# Il sereno è lo stato di partenza della scena: leggo i valori attuali.
	var keys := {}
	for s in STATE_PARAMS:
		for key in STATE_PARAMS[s]:
			keys[key] = true
	for key in FX_DEFAULTS:
		keys[key] = true
	var clear := {}
	for key in keys:
		clear[key] = _read_base(key)
	_targets[State.CLEAR] = clear
	for s in STATE_PARAMS:
		var d := clear.duplicate()
		d.merge(STATE_PARAMS[s], true)
		_targets[s] = d


func _read_base(key: String) -> Variant:
	var kind := key.get_slice(":", 0)
	var prop := key.get_slice(":", 1)
	match kind:
		"sky":
			var v: Variant = _sky_mat.get_shader_parameter(prop) if _sky_mat else null
			if v == null and _sky_mat:
				v = RenderingServer.shader_get_parameter_default(_sky_mat.shader.get_rid(), prop)
			if v is Vector3:   # i colori source_color tornano come Vector3 dai default
				v = Color(v.x, v.y, v.z)
			return v
		"env":
			return environment.get(prop) if environment else null
		"sun":
			return sun.get(prop) if sun else null
	return FX_DEFAULTS[key]


func _lerp_value(a: Variant, b: Variant, t: float) -> Variant:
	if a == null or b == null:
		return b
	if a is float or a is int:
		return lerpf(a, b, t)
	return a.lerp(b, t)   # Color / Vector


func _apply_resources() -> void:
	for key in _current:
		var v: Variant = _current[key]
		if v == null:
			continue
		var prop: String = key.get_slice(":", 1)
		match key.get_slice(":", 0):
			"sky":
				if _sky_mat:
					_sky_mat.set_shader_parameter(prop, v)
			"env":
				if environment:
					environment.set(prop, v)
			"sun":
				if sun:
					sun.set(prop, v)


func _apply_effects() -> void:
	var wind: float = _current["fx:wind"]
	RenderingServer.global_shader_parameter_set(&"weather_wind", wind)
	RenderingServer.global_shader_parameter_set(&"weather_wind_time", _wind_time)
	RenderingServer.global_shader_parameter_set(&"weather_snow", snow_cover)
	RenderingServer.global_shader_parameter_set(&"weather_wet", wetness)
	if flower:
		flower.set(&"wind_multiplier", wind)
		flower.set(&"wind_speed_multiplier", _current["fx:wind_speed"])

	var cam := get_viewport().get_camera_3d()
	_set_particles(rain, _current["fx:rain"], cam)
	_set_particles(snow, _current["fx:snow"], cam)
	_set_particles(pollen, _current["fx:pollen"], null)
	_apply_flash()


func _update_audio() -> void:
	var rain_amt: float = _current["fx:rain"]
	var snow_amt: float = _current["fx:snow"]
	var wind: float = _current["fx:wind"]
	if rain_sound:
		rain_sound.volume = pow(clampf(rain_amt, 0.0, 1.0), 0.8)
	if wind_sound:
		# volume legato alla forza del vento e alle raffiche (stesso ritmo del fiore)
		var gust := clampf(_gust_noise.get_noise_1d(_time * 4.0 * float(_current["fx:wind_speed"])) * 0.5 + 0.5, 0.0, 1.0)
		var strength := lerpf(0.3, 0.85, clampf(inverse_lerp(0.8, 1.85, wind), 0.0, 1.0))
		wind_sound.volume = strength * (0.7 + 0.45 * gust * gust) * (1.0 - 0.5 * snow_amt)
	if _ambience_lowpass:
		# con la neve il paesaggio sonoro si attutisce
		_ambience_lowpass.cutoff_hz = 20000.0 * pow(snow_muffle_hz / 20000.0, clampf(snow_amt, 0.0, 1.0))


# Tuoni isolati durante la pioggia forte, ciascuno con un lampo nel cielo.
func _update_thunder(delta: float) -> void:
	if _thunders_left <= 0 or float(_current["fx:rain"]) < 0.85:
		return
	_thunder_timer -= delta
	if _thunder_timer > 0.0:
		return
	_thunders_left -= 1
	_thunder_timer = _rng.randf_range(30.0, 70.0)
	var t := create_tween()
	t.tween_property(self, "_flash", 1.0, 0.05)
	t.tween_property(self, "_flash", 0.15, 0.08)
	t.tween_property(self, "_flash", 0.75, 0.05)
	t.tween_property(self, "_flash", 0.0, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	if thunder_sound and thunder_sound.stream:
		# il suono arriva dopo la luce: il fulmine è a qualche centinaio di metri
		get_tree().create_timer(_rng.randf_range(0.7, 2.5), false).timeout.connect(thunder_sound.play)


func _apply_flash() -> void:
	if _flash <= 0.0 and not _flash_active:
		return
	_flash_active = _flash > 0.0
	if _sky_mat:
		_sky_mat.set_shader_parameter(&"lightning", _flash)
	if sun:
		sun.light_energy = float(_current["sun:light_energy"]) + _flash * 3.0


func _set_particles(p: GPUParticles3D, amount: float, cam: Camera3D) -> void:
	if p == null:
		return
	p.amount_ratio = clampf(amount, 0.0, 1.0)
	p.emitting = amount > 0.01
	if cam:
		# segue la camera senza ruotare con lei
		p.global_position = cam.global_position


# Aggiunge neve e bagnato allo shader generato da Terrain3D (override a runtime).
func _setup_terrain_snow() -> void:
	if terrain == null:
		return
	var mat: Variant = terrain.get(&"material")
	if mat == null or not mat.has_method(&"get_shader_rid"):
		return
	var code := RenderingServer.shader_get_code(mat.get_shader_rid())
	if code.is_empty():   # renderer fittizio (--headless): niente da fare
		return
	const ANCHOR := "AO_LIGHT_AFFECT = mat.ao_affect;"
	var at := code.rfind(ANCHOR)
	var decl_at := code.find("\nuniform ")
	if at < 0 or decl_at < 0:
		push_warning("Meteo: shader di Terrain3D non riconosciuto, niente neve sul terreno.")
		return
	const SNOW_CODE := """
	{
		// meteo (scripts/weather.gd): bagnato e neve
		float w_snow_n = texture(noise_texture, uv * 0.025).r;
		float w_snow = clamp(weather_snow * 1.7 - w_snow_n * 0.7, 0.0, 1.0) * smoothstep(0.6, 0.88, w_normal.y);
		float w_wet = weather_wet * (1.0 - w_snow);
		ALBEDO *= 1.0 - w_wet * 0.35;
		ROUGHNESS = mix(ROUGHNESS, ROUGHNESS * 0.45, w_wet);
		ALBEDO = mix(ALBEDO, vec3(0.84, 0.86, 0.9), w_snow);
		ROUGHNESS = mix(ROUGHNESS, 0.6, w_snow);
		SPECULAR = mix(SPECULAR, 0.3, w_snow);
		NORMAL_MAP_DEPTH *= 1.0 - w_snow * 0.6;
	}
"""
	code = code.insert(at + ANCHOR.length(), SNOW_CODE)
	code = code.insert(decl_at, "\nglobal uniform float weather_snow;\nglobal uniform float weather_wet;")
	var sh := Shader.new()
	sh.code = code
	mat.set(&"shader_override", sh)
	mat.set(&"shader_override_enabled", true)
