extends Node
## Plays the recorded effects in assets/sfx (made by tools/sfx/make_sfx.py). Several takes of a
## sound are numbered: step1.wav, step2.wav...

const DIR := "res://assets/sfx/"
const NAMES := ["swing", "spin", "hit", "hurt", "roll", "lock", "charged", "shard", "heart", "blip", "swipe", "groan", "die", "gameover", "stomp", "land", "jump", "block", "parry", "break",
	"thunk", "boom", "bowshot", "draw", "fuse", "cough", "door", "cluck", "bark", "meow", "step", "dig", "toll", "ash"]
const VOL := {"step": -13.0, "blip": -12.0, "lock": -11.0, "toll": 0.0, "parry": 0.0, "hit": -1.0, "cluck": -10.0, "ash": -9.0, "swing": -5.0}

var streams := {}
var pool: Array = []
var next := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in NAMES:
		var takes := []
		if ResourceLoader.exists(DIR + n + ".wav"):
			takes.append(load(DIR + n + ".wav"))
		var i := 1
		while ResourceLoader.exists(DIR + n + str(i) + ".wav"):
			takes.append(load(DIR + n + str(i) + ".wav"))
			i += 1
		if not takes.is_empty():
			streams[n] = takes
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)


func get_stream(sname: String) -> AudioStream:
	return streams[sname].pick_random() if streams.has(sname) else null


func play(sname: String, pitch: float = 1.0) -> void:
	if not streams.has(sname):
		return
	var p: AudioStreamPlayer = pool[next]
	next = (next + 1) % pool.size()
	p.stream = get_stream(sname)
	p.volume_db = -4.0 + float(VOL.get(sname, 0.0))
	p.pitch_scale = pitch * randf_range(0.96, 1.04)
	p.play()


func play_at(sname: String, pos: Vector3, pitch: float = 1.0) -> void:
	if not streams.has(sname) or DisplayServer.get_name() == "headless":
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = get_stream(sname)
	p.max_distance = 45.0
	p.unit_size = 7.0
	p.volume_db = float(VOL.get(sname, 0.0))
	p.pitch_scale = pitch * randf_range(0.93, 1.07)
	add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
