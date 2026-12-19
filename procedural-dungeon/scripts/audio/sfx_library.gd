extends RefCounted
## Sound effects for the game (Issue #69, group 1).
##
## Every sound is synthesised here from a few oscillators, so the project ships
## no third-party audio and needs no licence notice for these sounds. When a
## file named res://assets/audio/<name>.ogg (or .wav) exists, it is used
## instead, so recorded sounds can replace the synthesised ones without code
## changes.
##
## Synthesis is fully deterministic (noise uses a fixed-seed RNG) and never
## touches gameplay state, so sounds cannot change a replay.

const MIX_RATE := 22050
const AUDIO_DIR := "res://assets/audio/"
const NOISE_SEED := 69

## Every sound the game plays. SoundManager accepts only these names.
const NAMES: Array[String] = [
	"shoot",
	"hit",
	"enemy_death",
	"player_hurt",
	"footstep_1",
	"footstep_2",
	"footstep_3",
	"dash",
	"stairs",
	"door_close",
	"door_open",
	"coin",
	"heal",
	"boss_death",
	"victory",
	"defeat",
	"ui_click",
]

enum Wave { SQUARE, TRIANGLE, SAW, SINE, NOISE }


## Returns the stream for [param sound_name]: a file from AUDIO_DIR when one
## exists, otherwise the synthesised sound. Null for unknown names.
static func load_stream(sound_name: String) -> AudioStream:
	if not NAMES.has(sound_name):
		return null
	for extension in ["ogg", "wav"]:
		var path := "%s%s.%s" % [AUDIO_DIR, sound_name, extension]
		if ResourceLoader.exists(path):
			var stream: Variant = load(path)
			if stream is AudioStream:
				return stream
	return synthesize(sound_name)


## Builds the synthesised version of [param sound_name]. Null for unknown names.
static func synthesize(sound_name: String) -> AudioStreamWAV:
	# Each segment: [wave, start Hz, end Hz, seconds, volume 0..1].
	var segments: Array = []
	match sound_name:
		"shoot":
			segments = [[Wave.SQUARE, 880.0, 440.0, 0.08, 0.35]]
		"footstep_1":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.055, 0.14], [Wave.TRIANGLE, 95.0, 55.0, 0.05, 0.12]]
		"footstep_2":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.045, 0.12], [Wave.TRIANGLE, 110.0, 62.0, 0.055, 0.11]]
		"footstep_3":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.06, 0.10], [Wave.SINE, 82.0, 48.0, 0.05, 0.10]]
		"dash":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.11, 0.18], [Wave.SAW, 180.0, 70.0, 0.12, 0.14]]
		"stairs":
			segments = [[Wave.TRIANGLE, 130.0, 190.0, 0.10, 0.16], [Wave.NOISE, 0.0, 0.0, 0.08, 0.10]]
		"hit":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.03, 0.5], [Wave.SQUARE, 220.0, 140.0, 0.05, 0.4]]
		"enemy_death":
			segments = [[Wave.SQUARE, 420.0, 70.0, 0.22, 0.4], [Wave.NOISE, 0.0, 0.0, 0.08, 0.25]]
		"player_hurt":
			segments = [[Wave.SAW, 190.0, 95.0, 0.18, 0.5]]
		"door_close":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.04, 0.4], [Wave.TRIANGLE, 110.0, 70.0, 0.18, 0.7]]
		"door_open":
			segments = [[Wave.TRIANGLE, 300.0, 620.0, 0.16, 0.5]]
		"coin":
			segments = [[Wave.SQUARE, 988.0, 988.0, 0.06, 0.3], [Wave.SQUARE, 1319.0, 1319.0, 0.12, 0.3]]
		"heal":
			segments = [
				[Wave.SINE, 523.0, 523.0, 0.08, 0.5],
				[Wave.SINE, 659.0, 659.0, 0.08, 0.5],
				[Wave.SINE, 784.0, 784.0, 0.14, 0.5],
			]
		"boss_death":
			segments = [[Wave.SAW, 300.0, 40.0, 0.7, 0.5], [Wave.NOISE, 0.0, 0.0, 0.3, 0.35]]
		"victory":
			segments = [
				[Wave.SQUARE, 523.0, 523.0, 0.12, 0.3],
				[Wave.SQUARE, 659.0, 659.0, 0.12, 0.3],
				[Wave.SQUARE, 784.0, 784.0, 0.12, 0.3],
				[Wave.SQUARE, 1047.0, 1047.0, 0.35, 0.3],
			]
		"defeat":
			segments = [
				[Wave.TRIANGLE, 392.0, 392.0, 0.2, 0.6],
				[Wave.TRIANGLE, 330.0, 330.0, 0.2, 0.6],
				[Wave.TRIANGLE, 262.0, 196.0, 0.45, 0.6],
			]
		"ui_click":
			segments = [
				[Wave.TRIANGLE, 660.0, 880.0, 0.025, 0.28],
				[Wave.SQUARE, 1047.0, 784.0, 0.03, 0.22],
			]
		_:
			return null
	return _render(segments)


static func _render(segments: Array) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = NOISE_SEED
	var data := PackedByteArray()
	var phase := 0.0
	for segment in segments:
		var wave: int = segment[0]
		var from_hz: float = segment[1]
		var to_hz: float = segment[2]
		var count := int(float(segment[3]) * MIX_RATE)
		var volume: float = segment[4]
		for i in count:
			var t := float(i) / float(maxi(count - 1, 1))
			phase = fmod(phase + lerpf(from_hz, to_hz, t) / MIX_RATE, 1.0)
			# Short attack, linear release: no clicks at segment edges.
			var envelope := minf(1.0, float(i) / (MIX_RATE * 0.004)) * (1.0 - t)
			var sample := _oscillator(wave, phase, rng) * volume * envelope
			var value := clampi(int(sample * 32767.0), -32768, 32767)
			data.append(value & 0xFF)
			data.append((value >> 8) & 0xFF)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	return stream


static func _oscillator(wave: int, phase: float, rng: RandomNumberGenerator) -> float:
	match wave:
		Wave.SQUARE:
			return 1.0 if phase < 0.5 else -1.0
		Wave.TRIANGLE:
			return 4.0 * absf(phase - 0.5) - 1.0
		Wave.SAW:
			return 2.0 * phase - 1.0
		Wave.SINE:
			return sin(phase * TAU)
		_:
			return rng.randf_range(-1.0, 1.0)
