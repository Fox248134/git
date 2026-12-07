extends Node

const SAMPLE_RATE := 22050
const SOUND_PRESETS := {
	"shot": [210.0, 76.0, 0.09, 0.16],
	"sonar": [680.0, 95.0, 0.62, 0.24],
	"rewind": [140.0, 720.0, 0.38, 0.17],
	"quantum": [440.0, 900.0, 0.24, 0.14],
	"collect": [520.0, 1040.0, 0.27, 0.15],
	"hit": [150.0, 54.0, 0.32, 0.23],
	"win": [390.0, 780.0, 0.8, 0.16],
	"lose": [240.0, 60.0, 0.8, 0.18],
	"ambient": [54.0, 49.0, 4.0, 0.055],
}

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player := 0
var _ambient_player: AudioStreamPlayer


func _ready() -> void:
	for sound_name in SOUND_PRESETS:
		_streams[sound_name] = _make_tone(SOUND_PRESETS[sound_name], sound_name == "ambient")
	for _index in range(5):
		var player := AudioStreamPlayer.new()
		player.bus = "Master"
		add_child(player)
		_players.append(player)
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.stream = _streams["ambient"]
	_ambient_player.volume_db = linear_to_db(float(GameState.settings.get("master_volume", 0.72)) * 0.24)
	add_child(_ambient_player)
	_ambient_player.play()


func _process(_delta: float) -> void:
	var volume: float = float(GameState.settings.get("master_volume", 0.72))
	_ambient_player.volume_db = linear_to_db(volume * 0.24) if volume > 0.001 else -80.0


func play(sound_name: String) -> void:
	if not _streams.has(sound_name):
		push_warning("Unknown procedural sound: %s" % sound_name)
		return
	var volume: float = float(GameState.settings.get("master_volume", 0.72))
	if volume <= 0.001:
		return
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stop()
	player.stream = _streams[sound_name]
	player.volume_db = linear_to_db(volume)
	player.play()


func _make_tone(preset: Array, looping := false) -> AudioStreamWAV:
	var start_frequency: float = float(preset[0])
	var end_frequency: float = float(preset[1])
	var duration: float = float(preset[2])
	var amplitude: float = float(preset[3])
	var frame_count: int = int(SAMPLE_RATE * duration)
	var data: PackedByteArray = PackedByteArray()
	data.resize(frame_count * 2)
	for frame in range(frame_count):
		var progress: float = float(frame) / float(frame_count)
		var frequency: float = start_frequency if looping else lerpf(start_frequency, end_frequency, progress)
		var envelope: float = 1.0 if looping else pow(1.0 - progress, 2.2)
		var sample: int = int(sin(TAU * frequency * float(frame) / SAMPLE_RATE) * envelope * amplitude * 32767.0)
		data.encode_s16(frame * 2, sample)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	if looping:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = frame_count
	return stream
