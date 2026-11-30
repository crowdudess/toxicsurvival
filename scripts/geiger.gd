extends AudioStreamPlayer
## Procedural Geiger counter: click rate follows Game.dose_rate. The primary radiation UI (GDD §2.4).

const MIX_RATE := 22050.0
const CLICK_LEN := 60

var _pb: AudioStreamGeneratorPlayback
var _click_left := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.1
	stream = gen
	volume_db = -10.0
	play()
	_pb = get_stream_playback() as AudioStreamGeneratorPlayback


func _process(_delta: float) -> void:
	if _pb == null:
		return
	var clicks_per_sec := clampf(0.3 + Game.dose_rate * 1.2, 0.0, 300.0)
	var p := clicks_per_sec / MIX_RATE
	var frames := _pb.get_frames_available()
	for i in frames:
		var v := 0.0
		if _click_left > 0:
			v = _rng.randf_range(-1.0, 1.0) * (float(_click_left) / CLICK_LEN)
			_click_left -= 1
		elif _rng.randf() < p:
			_click_left = CLICK_LEN
		_pb.push_frame(Vector2(v, v))
