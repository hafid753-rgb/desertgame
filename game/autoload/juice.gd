extends Node
## Game feel: sound effects, hit-stop and camera shake in one place.
## Hit-stop dips Engine.time_scale; in multiplayer this becomes a
## client-only presentation effect (the server never pauses).

const SOUNDS := [
	"swing", "hit", "parry", "block", "dodge", "perfect", "hurt", "tier1", "tier2", "tier3",
	"fire", "wind", "jump", "land", "glide", "grab", "tel_swipe", "tel_lunge", "tel_burst", "banish",
	"step1", "step2", "step3", "wade1", "wade2", "wade3", "dip", "skid",
	"cut1", "cut2", "cut3", "fall", "struck1", "struck2",
]
const POOL_SIZE := 12

var enabled_hitstop: bool = true
var camera: Node  # CameraRig
var volume_db: float = 0.0

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer3D] = []
var _flat: Array[AudioStreamPlayer] = []
var _next: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for s in SOUNDS:
		var path := "res://game/audio/%s.wav" % s
		if ResourceLoader.exists(path):
			_streams[s] = load(path)
	for i in POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 6.0
		p.max_distance = 45.0
		add_child(p)
		_pool.append(p)
	for i in 4:
		var f := AudioStreamPlayer.new()
		add_child(f)
		_flat.append(f)


## Positional sound. pos = null plays it flat (UI-style).
func play(name: String, pos: Variant = null, pitch: float = 1.0, db: float = 0.0) -> void:
	var stream: AudioStream = _streams.get(name)
	if stream == null:
		return
	var p_scale := pitch * randf_range(0.94, 1.06)
	if pos == null:
		for f in _flat:
			if not f.playing:
				f.stream = stream
				f.pitch_scale = p_scale
				f.volume_db = db + volume_db
				f.play()
				return
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = stream
	p.global_position = pos
	p.pitch_scale = p_scale
	p.volume_db = db + volume_db
	p.play()


## The freeze is counted in UNSCALED game time (this node always
## processes; its delta is scaled by time_scale, so delta / time_scale is the
## real step). It used to end on the wall clock, which never caught up when
## frames ran faster than real time (headless tests) and left the world stuck
## at 5 % speed.
const HITSTOP_SCALE := 0.05
var _hold := 0.0


func hitstop(seconds: float) -> void:
	if not enabled_hitstop or seconds <= 0.0:
		return
	_hold = maxf(_hold, seconds)
	Engine.time_scale = HITSTOP_SCALE


var _slow := 0.0
var _slow_for := 1.0
var _slow_pace := 1.0


## The world goes slowly for a moment (somebody falls), then finds back to its
## own pace: `seconds` as one looks at it.
func slow(seconds: float, pace: float) -> void:
	if not enabled_hitstop or seconds <= 0.0:
		return
	_slow = seconds
	_slow_for = seconds
	_slow_pace = pace
	Engine.time_scale = minf(Engine.time_scale, pace)


func _process(delta: float) -> void:
	if _hold <= 0.0 and _slow <= 0.0 or Engine.time_scale <= 0.0:          # (nothing, or the menu is open)
		return
	var real := delta / maxf(Engine.time_scale, 1e-3)
	_hold = maxf(_hold - real, 0.0)
	_slow = maxf(_slow - real, 0.0)
	var pace := lerpf(1.0, _slow_pace, smoothstep(0.0, 0.55, _slow / _slow_for))
	Engine.time_scale = minf(HITSTOP_SCALE, pace) if _hold > 0.0 else pace


func shake(amount: float) -> void:
	if camera and camera.has_method("shake"):
		camera.shake(amount)
