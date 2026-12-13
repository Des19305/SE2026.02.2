extends RefCounted
## Background music (Issue #69, group 1): one loop for normal rooms and one for
## the boss room.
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
const TRACKS: Array[String] = ["explore", "boss"]

enum Wave { SQUARE, TRIANGLE, SAW, SINE, NOISE, KICK }

# A4 = 440 Hz is MIDI note 69.
const A2 := 45
const D3 := 50

static var _cache: Dictionary = {}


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
	if not _cache.has(track):
		var notes: Array = []
		var seconds := 0.0
		match track:
			"explore":
				seconds = _explore_notes(notes)
			"boss":
				seconds = _boss_notes(notes)
		_cache[track] = _render(notes, seconds)
	return _cache[track]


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
