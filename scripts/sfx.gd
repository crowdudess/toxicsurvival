extends Node
## Autoload "Sfx": one-shot and looping sound effects.
## The listener sits on the player but takes the camera's orientation, so left/right panning
## matches the screen in the fixed isometric view. Sounds are placeholders made by
## tools/synth_sounds.py.

const NAMES := [
	"step_concrete", "step_ash", "breath_loop", "door_grind", "door_clunk", "generator_loop",
	"ghoul_shriek", "hit", "gunshot", "swing", "shower_loop", "decon_door", "click", "pickup", "reload",
	"hound_bark", "rain_loop", "wind_loop",
]

var _streams := {}
var _listener: AudioListener3D
var follow: Node3D                  # the player
var orient: Node3D                  # the camera
var _loops := {}                    # name -> player node


func _ready() -> void:
	for n in NAMES:
		var path := "res://assets/audio/%s.wav" % n
		if ResourceLoader.exists(path):
			_streams[n] = load(path)
	_listener = AudioListener3D.new()
	add_child(_listener)


func _process(_delta: float) -> void:
	if is_instance_valid(follow) and is_instance_valid(orient) and follow.is_inside_tree() and orient.is_inside_tree():
		_listener.global_transform = Transform3D(orient.global_transform.basis, follow.global_position + Vector3(0, 1.5, 0))
		if not _listener.is_current():
			_listener.make_current()


## One-shot. `pos` = world position for 3D sound, or leave it out for a flat (UI/player) sound.
func play(sound: String, pos = null, volume_db := 0.0, pitch_jitter := 0.08, pitch := 1.0) -> void:
	if not _streams.has(sound):
		return
	var p: Node
	if pos == null:
		var p2 := AudioStreamPlayer.new()
		p2.stream = _streams[sound]
		p2.volume_db = volume_db
		p2.pitch_scale = pitch + randf_range(-pitch_jitter, pitch_jitter)
		p = p2
	else:
		var p3 := AudioStreamPlayer3D.new()
		p3.stream = _streams[sound]
		p3.volume_db = volume_db
		p3.unit_size = 8.0
		p3.max_distance = 60.0
		p3.pitch_scale = pitch + randf_range(-pitch_jitter, pitch_jitter)
		p = p3
	add_child(p)
	if p is AudioStreamPlayer3D:
		(p as AudioStreamPlayer3D).global_position = pos
	p.finished.connect(p.queue_free)
	p.call("play")


## Flat one-shot at a given pitch (e.g. each gun's report).
func play_pitched(sound: String, pitch: float, volume_db := 0.0) -> void:
	if not _streams.has(sound):
		return
	var p := AudioStreamPlayer.new()
	p.stream = _streams[sound]
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.96, 1.04)
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## Starts/stops a looping sound. A loop with `pos` is positional (e.g. the generator).
func set_loop(sound: String, on: bool, pos = null, volume_db := 0.0, pitch := 1.0) -> void:
	if not on:
		if _loops.has(sound):
			_loops[sound].queue_free()
			_loops.erase(sound)
		return
	if not _streams.has(sound):
		return
	var p
	if _loops.has(sound):
		p = _loops[sound]
	else:
		if pos == null:
			p = AudioStreamPlayer.new()
		else:
			p = AudioStreamPlayer3D.new()
			p.unit_size = 6.0
			p.max_distance = 30.0
		p.stream = _streams[sound]
		add_child(p)
		if pos != null:
			p.global_position = pos
		p.finished.connect(p.play)            # loop by restarting (WAVs import without a loop point)
		p.play()
		_loops[sound] = p
	p.volume_db = volume_db
	p.pitch_scale = pitch


func stop_all_loops() -> void:
	for k in _loops.keys():
		_loops[k].queue_free()
	_loops.clear()
