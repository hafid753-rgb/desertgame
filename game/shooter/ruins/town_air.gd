class_name TownAir
extends Node
## The wind over the town, and the one that goes through its houses: AGLS's
## Atmo_Wind_Outside and Atmo_Wind_Inside (tools/agls/sounds.py), the one
## giving way to the other as he comes under a roof. Silent without them.
const OUT := -15.0
const IN := -21.0
var light: RoomLight                 # knows how much of a roof he has over him
var _p: Array[AudioStreamPlayer] = []
var _t := 0.0


func _ready() -> void:
	for n: String in ["wind_out", "wind_in"]:
		var f := ShooterFx.SOUNDS + n + ".wav"
		if not ResourceLoader.exists(f):
			return
		var s := (load(f) as AudioStreamWAV).duplicate() as AudioStreamWAV
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.volume_db = -60.0
		add_child(p)
		p.play()
		_p.append(p)


func _process(delta: float) -> void:
	if _p.size() < 2:
		set_process(false)
		return
	_t += delta
	var u := light.under if light else 0.0
	var gust := 2.5 * sin(_t * 0.31) + 1.5 * sin(_t * 0.83 + 1.0)
	var k := 1.0 - exp(-2.5 * delta)
	_p[0].volume_db = lerpf(_p[0].volume_db, OUT + gust - 17.0 * u, k)
	_p[1].volume_db = lerpf(_p[1].volume_db, IN + gust * 0.6 - 30.0 * (1.0 - u), k)
