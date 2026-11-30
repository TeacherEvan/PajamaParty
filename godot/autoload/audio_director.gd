extends Node
## AudioDirector — procedural bureaucratic sound for the real-time sim.
##
## Owns no gameplay state. It finds the live GameDirector in the tree and
## subscribes to its signals; every cue is a short synthesized WAV bundled in
## res://audio/sfx/. Missing files or a missing director degrade to silence, so
## this autoload is safe in headless QA, exported builds and early startup.

const SFX := {
	"stamp": "res://audio/sfx/stamp.wav",
	"paper": "res://audio/sfx/paper.wav",
	"approval": "res://audio/sfx/approval.wav",
	"rejected": "res://audio/sfx/rejected.wav",
	"dig": "res://audio/sfx/dig.wav",
	"era": "res://audio/sfx/era.wav",
	"alert": "res://audio/sfx/alert.wav",
}

## cue name -> signal name. One wiring table keeps this file independent of
## whichever subsystems the sim worker adds next.
const CUES := {
	"attack_queued": "paper",
	"attack_released": "stamp",
	"copy_filed": "approval",
	"era_changed": "era",
	"agenda_played": "approval",
	"enemy_action": "alert",
	"wildlife_spawned": "paper",
	"technology_researched": "approval",
	"mission_completed": "approval",
	"dig_started": "dig",
	"dig_completed": "approval",
	"strata_reached": "era",
}

const MIN_INTERVAL := {
	"paper": 0.12,
	"stamp": 0.08,
	"alert": 1.5,
	"dig": 0.25,
}

## Adaptive music beds, synthesized with ffmpeg (aecho + EQ + loudnorm) from
## godot/tools/generate_music.py. Ogg Vorbis keeps the whole soundtrack under
## 1 MB while the loop points stay seamless.
const MUSIC := {
	"surface": "res://audio/music/surface_loop.ogg",
	"archives": "res://audio/music/archives_loop.ogg",
	"deep": "res://audio/music/deep_loop.ogg",
}
const MUSIC_VOLUME_DB: float = -6.0
const MUSIC_SILENT_DB: float = -60.0
## Re-scan cadence while no live GameDirector has been found yet.
const BIND_RETRY_INTERVAL: float = 0.25

var enabled: bool = true
var _streams: Dictionary = {}
var _player: AudioStreamPlayer = null
var _bound: Node = null
var _last_played: Dictionary = {}
var _elapsed: float = 0.0
## Pre-filled so the first frame still binds immediately; later retries throttle.
var _bind_retry_accum: float = BIND_RETRY_INTERVAL

var _music_streams: Dictionary = {}
var _music_players: Array[AudioStreamPlayer] = []
var _music_index: int = 0
var _music_tween: Tween = null
var _current_track: String = ""
var _era: int = 0
var _underground: bool = false
var _depth: int = 1


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.name = "SfxPlayer"
	add_child(_player)
	for cue in SFX.keys():
		var path: String = str(SFX[cue])
		var stream: AudioStream = null
		if FileAccess.file_exists(path):
			# Dev tree / PCK with forced raw *.wav: decode the bytes directly.
			stream = _load_wav(path)
		else:
			# Standard export stores only the imported .sample + .import, so the
			# source path is resolved by ResourceLoader through its .import file.
			stream = load(path) as AudioStream
		if stream != null:
			_streams[cue] = stream
	_setup_music()
	print("[AudioDirector] cues=%d music=%d ready" % [_streams.size(), _music_streams.size()])


func _setup_music() -> void:
	for i in range(2):
		var p := AudioStreamPlayer.new()
		p.name = "MusicPlayer%d" % i
		p.volume_db = MUSIC_SILENT_DB
		add_child(p)
		_music_players.append(p)
	for track in MUSIC.keys():
		var stream: AudioStream = load(str(MUSIC[track])) as AudioStream
		if stream == null:
			continue
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		_music_streams[track] = stream
	set_music("surface", 0.0)


## Crossfade to a bed. Two players keep the previous bed audible until the new
## one is up, so era/depth changes never cut the soundtrack dead.
func set_music(track: String, fade: float = 1.2) -> void:
	if track == _current_track or not _music_streams.has(track):
		return
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	var incoming: AudioStreamPlayer = _music_players[1 - _music_index]
	var outgoing: AudioStreamPlayer = _music_players[_music_index]
	incoming.stream = _music_streams[track] as AudioStream
	if fade <= 0.0:
		outgoing.stop()
		incoming.volume_db = MUSIC_VOLUME_DB
		incoming.play()
	else:
		incoming.volume_db = MUSIC_SILENT_DB
		incoming.play()
		_music_tween = create_tween()
		_music_tween.set_parallel(true)
		_music_tween.tween_property(incoming, "volume_db", MUSIC_VOLUME_DB, fade)
		_music_tween.tween_property(outgoing, "volume_db", MUSIC_SILENT_DB, fade)
		# chain() waits for both parallel fades, so outgoing stays audible for
		# the whole crossfade instead of being stopped at the very first frame.
		_music_tween.chain().tween_callback(func() -> void: outgoing.stop())
	_music_index = 1 - _music_index
	_current_track = track


func _pick_track() -> String:
	if _underground:
		return "deep" if _depth >= 2 else "archives"
	if _era >= 3:
		return "deep"
	if _era >= 2:
		return "archives"
	return "surface"


## Called by the map when the excavation cutaway or depth changes.
func set_underground(active: bool, depth: int = 1) -> void:
	_underground = active
	_depth = depth
	set_music(_pick_track())


func _on_era_changed(era: Dictionary) -> void:
	_era = int(era.get("index", 0))
	set_music(_pick_track())


## The bundled WAVs are raw PCM with no .import metadata, so ResourceLoader has
## no loader for them (notably in exported PCKs). Decode the RIFF chunks by hand
## and build an AudioStreamWAV instead — self-contained, no import step needed.
func _load_wav(path: String) -> AudioStreamWAV:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var total: int = file.get_length()
	if total < 44:
		file.close()
		return null
	file.seek(0)
	var riff: String = _read_tag(file)
	file.seek(8)
	var wave_tag: String = _read_tag(file)
	if riff != "RIFF" or wave_tag != "WAVE":
		file.close()
		return null
	var channels: int = 1
	var mix_rate: int = 22050
	var bits: int = 16
	var pcm: PackedByteArray = PackedByteArray()
	var pos: int = 12
	while pos + 8 <= total:
		file.seek(pos)
		var chunk_id: String = _read_tag(file)
		var chunk_len: int = file.get_32()
		var body: int = pos + 8
		if chunk_id == "fmt " and chunk_len >= 16 and body + 16 <= total:
			file.seek(body)
			file.get_16() # audio format (PCM)
			channels = file.get_16()
			mix_rate = file.get_32()
			file.get_32() # byte rate
			file.get_16() # block alignment
			bits = file.get_16()
		elif chunk_id == "data" and body + chunk_len <= total:
			file.seek(body)
			pcm = file.get_buffer(chunk_len)
		pos = body + chunk_len + (chunk_len & 1)
	file.close()
	if pcm.size() == 0 or bits != 16:
		return null
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix_rate
	stream.stereo = channels > 1
	stream.data = pcm
	return stream


## FileAccess.get_8() builds a 4-byte chunk tag without needing the byte-array
## string helpers (which this engine build does not expose to GDScript).
func _read_tag(file: FileAccess) -> String:
	var out: String = ""
	for i in range(4):
		out += char(file.get_8())
	return out


func _process(delta: float) -> void:
	_elapsed += delta
	if _bound != null and not is_instance_valid(_bound):
		_bound = null
	if _bound == null:
		_bind_retry_accum += delta
		if _bind_retry_accum >= BIND_RETRY_INTERVAL:
			_bind_retry_accum = 0.0
			_bind_director()


func _bind_director() -> void:
	if get_tree() == null:
		return
	# GameDirector is created fresh on every faction swap, so re-scan until a
	# valid one is found. Scanning the shallow tree is cheap (one node per swap).
	var stack: Array[Node] = []
	# Scan from the root viewport so QA harnesses that add the map directly
	# under root (no current_scene) bind exactly like normal gameplay does.
	stack.append(get_tree().root)
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node == null or not is_instance_valid(node):
			continue
		if node.name == "GameDirector":
			_wire(node)
			return
		for child in node.get_children():
			stack.append(child)


func _wire(director: Node) -> void:
	_bound = director
	for signal_name in CUES.keys():
		if not director.has_signal(signal_name):
			continue
		# A bound cue lands after the signal's own arguments, so one generic
		# callable cannot work across 1/2/3-argument signals. Match each
		# signal's arity and keep the cue as a defaulted trailing parameter.
		var cue_name: String = str(CUES[signal_name])
		var cb: Callable
		match _signal_arity(director, signal_name):
			0: cb = func(cue = cue_name): play(str(cue))
			1: cb = func(_a, cue = cue_name): play(str(cue))
			2: cb = func(_a, _b, cue = cue_name): play(str(cue))
			_: cb = func(_a, _b, _c, cue = cue_name): play(str(cue))
		if not director.is_connected(signal_name, cb):
			director.connect(signal_name, cb)
	# Music follows era progression as well as the excavation view.
	if director.has_signal("era_changed"):
		director.connect("era_changed", func(era): _on_era_changed(era))


func _signal_arity(director: Node, signal_name: String) -> int:
	for info in director.get_signal_list():
		if str(info.get("name", "")) == signal_name:
			var args: Array = info.get("args", [])
			return args.size()
	return 0


func play(cue: String) -> void:
	if not enabled or _player == null:
		return
	var stream: AudioStream = _streams.get(cue, null) as AudioStream
	if stream == null:
		return
	var min_gap: float = float(MIN_INTERVAL.get(cue, 0.0))
	var last: float = float(_last_played.get(cue, -1000.0))
	if _elapsed - last < min_gap:
		return
	_last_played[cue] = _elapsed
	_player.stream = stream
	_player.play()


func get_status() -> Dictionary:
	return {
		"enabled": enabled,
		"cues": _streams.size(),
		"music": _music_streams.size(),
		"track": _current_track,
		"underground": _underground,
		"depth": _depth,
		"bound": _bound != null and is_instance_valid(_bound),
		"last": _last_played.duplicate(true),
	}
