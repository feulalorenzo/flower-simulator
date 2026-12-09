class_name AmbientLoop
extends Node
## Suono d'ambiente in loop senza stacchi: due AudioStreamPlayer che si passano
## il testimone con una dissolvenza incrociata (a potenza costante) verso la fine del file.
## Così non si sente il salto alla ripartenza anche se inizio e fine del file non combaciano
## o se l'MP3 ha silenzio di riempimento.
## Il volume si regola con `volume` (lineare 0..1); a 0 i player si fermano.

@export var stream: AudioStream
@export var bus: StringName = &"Ambience"
@export var crossfade_time: float = 2.5
@export var max_volume_db: float = 0.0

var volume: float = 0.0

var _players: Array[AudioStreamPlayer] = []
var _active: int = 0
var _length: float = 0.0


func _ready() -> void:
	_length = stream.get_length() if stream else 0.0
	crossfade_time = clampf(crossfade_time, 0.1, maxf(_length * 0.4, 0.1))
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.stream = stream
		p.bus = bus
		add_child(p)
		_players.append(p)


func _process(_delta: float) -> void:
	if stream == null or _length <= 0.0:
		return
	var a := _players[_active]
	var b := _players[1 - _active]
	if volume <= 0.001:
		a.stop()
		b.stop()
		return
	if not a.playing and not b.playing:
		# parte da un punto a caso, così ogni volta suona un po' diverso
		a.play(randf() * maxf(_length - crossfade_time * 2.0, 0.0))

	var fade_start := _length - crossfade_time
	var pos := a.get_playback_position() if a.playing else _length
	var k := 0.0
	if pos >= fade_start:
		if not b.playing:
			b.play(0.0)
		k = clampf((pos - fade_start) / crossfade_time, 0.0, 1.0)
	if k >= 1.0 or not a.playing:
		a.stop()
		_active = 1 - _active
		a = _players[_active]
		b = _players[1 - _active]
		k = 0.0
	_set_gain(a, volume * cos(k * PI * 0.5))
	if b.playing:
		_set_gain(b, volume * sin(k * PI * 0.5))


func _set_gain(p: AudioStreamPlayer, g: float) -> void:
	p.volume_db = linear_to_db(maxf(g, 0.00001)) + max_volume_db


func _exit_tree() -> void:
	# ferma i player prima di uscire, così l'AudioServer non trattiene i playback
	for p in _players:
		p.stop()
