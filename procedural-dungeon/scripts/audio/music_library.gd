extends RefCounted
## Background music loops for exploration, boss phases, and shops (Issue #147).
##
## Both loops are synthesised here from a few oscillators, so the project ships
## no third-party music and needs no licence notice for them. When a file named
## res://assets/audio/music_<track>.ogg (or .wav) exists, it is used instead and
## set to loop, so recorded music can replace the synthesised loops without
## code changes.
##
## Synthesis is deterministic (noise uses a fixed-seed RNG) and never touches
## gameplay state, so music cannot change a replay. A rendered loop is cached
## for the whole process: it takes a fraction of a second to build.

const MIX_RATE := 16000
const AUDIO_DIR := "res://assets/audio/"
const NOISE_SEED := 4242

## Every track the game plays. MusicPlayer accepts only these names.
const TRACKS: Array[String] = ["explore", "boss", "boss_phase2", "shop"]

enum Wave { SQUARE, TRIANGLE, SAW, SINE, NOISE, KICK }

# A4 = 440 Hz is MIDI note 69.
const A2 := 45
const D3 := 50

static var _cache: Dictionary = {}
## Loops being built in the background: track -> {"id": task id, "stream": result}.
static var _tasks: Dictionary = {}


## Builds every loop on worker threads, so the first one does not freeze the
## game for a second when a run starts. The menu calls this.
static func prepare_all() -> void:
	if not OS.has_feature("threads"):
		return
	var root := (Engine.get_main_loop() as SceneTree).root
	if not root.tree_exiting.is_connected(finish_all):
		root.tree_exiting.connect(finish_all)
	for track in TRACKS:
		if _cache.has(track) or _tasks.has(track):
			continue
		var task := {"stream": null}
		task["id"] = WorkerThreadPool.add_task(func() -> void: task["stream"] = _build(track))
		_tasks[track] = task


## Collects every loop still in the background. Godot crashes when the game quits
## with a script task left in the pool, so this runs as the scene tree closes.
static func finish_all() -> void:
	for track in _tasks.keys():
		synthesize(track)


static func is_preparing(track: String) -> bool:
	return _tasks.has(track) and not WorkerThreadPool.is_task_completed(_tasks[track]["id"])


## Returns the looping stream for [param track]: a file from AUDIO_DIR when one
## exists, otherwise the synthesised loop. Null for unknown names.
static func load_stream(track: String) -> AudioStream:
	if not TRACKS.has(track):
		return null
	for extension in ["ogg", "wav"]:
		var path := "%smusic_%s.%s" % [AUDIO_DIR, track, extension]
		if ResourceLoader.exists(path):
			var stream: Variant = load(path)
			if stream is AudioStream:
				_make_looping(stream)
				return stream
	return synthesize(track)


## Builds (or returns the cached) synthesised loop for [param track].
## Null for unknown names.
static func synthesize(track: String) -> AudioStreamWAV:
	if not TRACKS.has(track):
		return null
	if _tasks.has(track):
		var task: Dictionary = _tasks[track]
		WorkerThreadPool.wait_for_task_completion(task["id"])
		_tasks.erase(track)
		_cache[track] = task["stream"]
	if not _cache.has(track):
		_cache[track] = _build(track)
	return _cache[track]


static func _build(track: String) -> AudioStreamWAV:
	var notes: Array = []
	var seconds := 0.0
	match track:
		"explore":
			seconds = _explore_notes(notes)
		"boss":
			seconds = _boss_notes(notes)
		"boss_phase2":
			seconds = _boss_phase2_notes(notes)
		"shop":
			seconds = _shop_notes(notes)
	return _render(notes, seconds)


static func _make_looping(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		if wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)


# --- Composition ----------------------------------------------------------
# A note is [start s, length s, MIDI note, wave, volume 0..1, decay 0..1].
# decay 0 holds the note, 1 fades it out over its length.

## Calm A minor arpeggio over a soft bass: Am F C G, 84 BPM, 8 bars.
static func _explore_notes(notes: Array) -> float:
	var beat := 60.0 / 84.0
	var eighth := beat / 2.0
	# Chord tones relative to A2, one chord per bar.
	var chords := [[0, 3, 7], [-4, 0, 3], [3, 7, 10], [-2, 2, 5]]
	var pattern := [0, 1, 2, 1, 0, 2, 1, 2]
	for bar in 8:
		var chord: Array = chords[bar % 4]
		var bar_start := bar * 4 * beat
		var octave := 24 if bar < 4 else 24 + 12 * int(bar % 2 == 1)
		for step in 8:
			var tone: int = chord[pattern[step]]
			notes.append([bar_start + step * eighth, eighth * 1.6,
				A2 + octave + tone, Wave.TRIANGLE, 0.16, 0.8])
		notes.append([bar_start, beat * 3.6, A2 + chord[0], Wave.SINE, 0.32, 0.5])
		notes.append([bar_start, beat * 3.6, A2 + 12 + chord[1], Wave.SINE, 0.08, 0.3])
	return 8 * 4 * beat


## Driving D minor ostinato with kick and hats: Dm Bb Gm A, 148 BPM, 8 bars.
static func _boss_notes(notes: Array) -> float:
	var beat := 60.0 / 148.0
	var sixteenth := beat / 4.0
	var roots := [0, -4, -7, -5]
	var melody := [12, 10, 12, 15, 17, 15, 13, 12]
	for bar in 8:
		var root: int = roots[bar % 4]
		var bar_start := bar * 4 * beat
		for step in 16:
			var octave := 12 if step % 4 == 2 else 0
			notes.append([bar_start + step * sixteenth, sixteenth * 0.9,
				D3 - 12 + root + octave, Wave.SQUARE, 0.13, 0.6])
		for beat_index in 4:
			var t := bar_start + beat_index * beat
			notes.append([t, beat * 0.45, 0, Wave.KICK, 0.55, 1.0])
			notes.append([t + beat * 0.5, sixteenth * 0.7, 0, Wave.NOISE, 0.12, 1.0])
		if bar >= 4:
			var lift := 12 if bar % 4 == 3 else 0
			for i in 8:
				notes.append([bar_start + i * beat * 0.5, beat * 0.45,
					D3 + root + melody[(i + bar) % 8] - 12 + lift, Wave.SAW, 0.09, 0.4])
		else:
			notes.append([bar_start, beat * 3.8, D3 + root, Wave.SAW, 0.07, 0.2])
	return 8 * 4 * beat


## Faster, denser version of the boss ostinato for its second phase.
static func _boss_phase2_notes(notes: Array) -> float:
	var beat := 60.0 / 172.0
	var sixteenth := beat / 4.0
	var roots := [0, -4, -7, -5]
	var melody := [12, 15, 17, 15, 19, 17, 15, 22]
	for bar in 8:
		var root: int = roots[bar % roots.size()]
		var bar_start := bar * 4 * beat
		for step in 16:
			var octave := 12 if step % 4 == 2 else 0
			notes.append([bar_start + step * sixteenth, sixteenth * 0.9,
				D3 - 12 + root + octave, Wave.SQUARE, 0.16, 0.5])
		for beat_index in 4:
			var t := bar_start + beat_index * beat
			notes.append([t, beat * 0.42, 0, Wave.KICK, 0.62, 1.0])
			notes.append([t + beat * 0.5, sixteenth * 0.7, 0, Wave.NOISE, 0.16, 1.0])
		for i in 8:
			notes.append([bar_start + i * beat * 0.5, beat * 0.42,
				D3 + root + melody[(i + bar) % melody.size()] - 12, Wave.SAW, 0.12, 0.35])
	return 8 * 4 * beat


## Quiet, warm shop loop: soft triads with a slower arpeggio.
static func _shop_notes(notes: Array) -> float:
	var beat := 60.0 / 72.0
	var chords := [[0, 4, 7], [-5, -1, 2], [-2, 2, 5], [-7, -3, 0]]
	for bar in 8:
		var chord: Array = chords[bar % chords.size()]
		var bar_start := bar * 4 * beat
		for step in 4:
			var note: int = chord[step % chord.size()]
			notes.append([bar_start + step * beat, beat * 1.4,
				A2 + 24 + note, Wave.TRIANGLE, 0.1, 0.7])
		notes.append([bar_start, beat * 3.8, A2 + chord[0], Wave.SINE, 0.22, 0.35])
		notes.append([bar_start, beat * 3.8, A2 + 12 + chord[1], Wave.SINE, 0.06, 0.3])
	return 8 * 4 * beat


# --- Rendering ------------------------------------------------------------

static func _render(notes: Array, seconds: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = NOISE_SEED
	var frames := int(seconds * MIX_RATE)
	var mix := PackedFloat32Array()
	mix.resize(frames)
	var attack := MIX_RATE * 0.005
	var release := MIX_RATE * 0.03
	for note in notes:
		var first := int(float(note[0]) * MIX_RATE)
		# Every note ends inside the loop, so the loop point never clicks.
		var count := mini(int(float(note[1]) * MIX_RATE), frames - first)
		var wave: int = note[3]
		var hz := 440.0 * pow(2.0, (float(note[2]) - 69.0) / 12.0)
		var volume: float = note[4]
		var decay: float = note[5]
		var phase := 0.0
		for i in count:
			var t := float(i) / float(count)
			var envelope := minf(1.0, i / attack) * minf(1.0, (count - i) / release)
			envelope *= 1.0 - decay * t
			var sample := 0.0
			match wave:
				Wave.KICK:
					phase = fmod(phase + lerpf(140.0, 40.0, sqrt(t)) / MIX_RATE, 1.0)
					sample = sin(phase * TAU)
				Wave.NOISE:
					sample = rng.randf_range(-1.0, 1.0)
				_:
					phase = fmod(phase + hz / MIX_RATE, 1.0)
					sample = _oscillator(wave, phase)
			mix[first + i] += sample * volume * envelope
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		data.encode_s16(i * 2, clampi(int(mix[i] * 32767.0), -32768, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream


static func _oscillator(wave: int, phase: float) -> float:
	match wave:
		Wave.SQUARE:
			return 1.0 if phase < 0.5 else -1.0
		Wave.TRIANGLE:
			return 4.0 * absf(phase - 0.5) - 1.0
		Wave.SAW:
			return 2.0 * phase - 1.0
		_:
			return sin(phase * TAU)
