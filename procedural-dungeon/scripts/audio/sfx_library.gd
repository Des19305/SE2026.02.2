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
## Headroom for layered attack sounds: a swing, a blow and a death often overlap.
const LAYERED_GAIN := 0.8

## Every sound the game plays. SoundManager accepts only these names.
const NAMES: Array[String] = [
	"shoot",
	"slash",
	"slash_finisher",
	"hit",
	"hit_heavy",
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
	"level_up",
	"boss_death",
	"victory",
	"defeat",
	"ui_click",
	"core_card",
	"core_pick",
	"crawler_bite",
	"spitter_spit",
	"spitter_impact",
	"rusher_warning",
	"rusher_charge",
	"rusher_wall",
	"poison_pool",
	"exploder_warning",
	"exploder_blast",
	"boss_energy",
	"boss_spread",
	"boss_slam_warning",
	"boss_slam",
	"boss_charge_warning",
	"boss_charge",
	"boss_phase2",
	"boss_summon",
	"boss_burst_warning",
	"boss_burst",
	"enemy_spawn",
	"enemy_aggro",
	"crawler_death",
	"spitter_death",
	"rusher_death",
	"poison_slime_death",
	"arrow_rain",
	"earthshatter",
	"crypt_guard_swing",
	"bone_archer_shot",
	"bone_archer_impact",
	"crypt_guard_death",
	"bone_archer_death",
	"crypt_guard_slam",
	"grave_witch_cast",
	"grave_witch_death",
	"crypt_resurrect",
	"warden_spawn",
	"warden_step",
	"warden_slash",
	"warden_slam",
	"warden_projectile",
	"warden_projectile_bounce",
	"warden_spikes",
	"warden_spirit_summon",
	"warden_spirit_chase",
	"warden_phase2",
	"warden_death",
	"infernal_spawn",
	"infernal_transition",
	"infernal_dash_windup",
	"infernal_dash",
	"infernal_wall_impact",
	"infernal_barrage",
	"infernal_pursuit",
	"infernal_death",
	"warden_ambience",
	"fire_imp_shot",
	"fire_imp_impact",
	"fire_imp_death",
	"lava_orc_swing",
	"lava_orc_death",
]

enum Wave { SQUARE, TRIANGLE, SAW, SINE, NOISE }

## Streams already built, so entering the game does not build them again after the menu.
static var _cache: Dictionary = {}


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
	if not _cache.has(sound_name):
		_cache[sound_name] = synthesize(sound_name)
	return _cache[sound_name]


## Builds the synthesised version of [param sound_name]. Null for unknown names.
static func synthesize(sound_name: String) -> AudioStreamWAV:
	# Each segment: [wave, start Hz, end Hz, seconds, volume 0..1]. Segments play one
	# after another. A sixth value is a start time in seconds and makes the segment a
	# layer that sounds together with the others (see _render_layers).
	var segments: Array = []
	match sound_name:
		"shoot":
			# Bowstring snap over a low thump, then the arrow's hiss.
			segments = [
				[Wave.NOISE, 9000.0, 3000.0, 0.03, 0.5, 0.0],
				[Wave.TRIANGLE, 420.0, 150.0, 0.12, 0.42, 0.0],
				[Wave.SINE, 170.0, 62.0, 0.13, 0.6, 0.0],
				[Wave.NOISE, 7000.0, 2500.0, 0.12, 0.14, 0.02],
			]
		"slash":
			segments = [
				[Wave.NOISE, 8000.0, 1800.0, 0.15, 0.36, 0.0],
				[Wave.TRIANGLE, 520.0, 150.0, 0.13, 0.22, 0.0],
				[Wave.SINE, 150.0, 60.0, 0.13, 0.42, 0.01],
			]
		"slash_finisher":
			segments = [
				[Wave.NOISE, 6500.0, 1000.0, 0.22, 0.44, 0.0],
				[Wave.TRIANGLE, 380.0, 90.0, 0.2, 0.3, 0.0],
				[Wave.SINE, 135.0, 42.0, 0.24, 0.72, 0.02],
			]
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
			segments = [
				[Wave.NOISE, 6000.0, 1200.0, 0.05, 0.6, 0.0],
				[Wave.SQUARE, 240.0, 90.0, 0.06, 0.2, 0.0],
				[Wave.SINE, 185.0, 55.0, 0.15, 0.85, 0.0],
			]
		"hit_heavy":
			segments = [
				[Wave.NOISE, 5000.0, 600.0, 0.11, 0.7, 0.0],
				[Wave.SQUARE, 180.0, 55.0, 0.1, 0.26, 0.0],
				[Wave.SINE, 150.0, 36.0, 0.26, 1.0, 0.0],
			]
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
		"level_up":
			segments = [[Wave.TRIANGLE, 523.0, 523.0, 0.08, 0.4], [Wave.TRIANGLE, 784.0, 784.0, 0.08, 0.4], [Wave.SINE, 1047.0, 1047.0, 0.16, 0.4]]
		"core_card":
			segments = [
				[Wave.NOISE, 5200.0, 1400.0, 0.09, 0.16, 0.0],
				[Wave.TRIANGLE, 330.0, 165.0, 0.10, 0.30, 0.01],
			]
		"core_pick":
			segments = [
				[Wave.SINE, 130.0, 60.0, 0.20, 0.5, 0.0],
				[Wave.TRIANGLE, 784.0, 784.0, 0.22, 0.26, 0.0],
				[Wave.TRIANGLE, 1175.0, 1175.0, 0.26, 0.22, 0.05],
				[Wave.SINE, 1568.0, 1568.0, 0.34, 0.20, 0.10],
			]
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
		"crawler_bite":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.045, 0.38], [Wave.SQUARE, 150.0, 78.0, 0.09, 0.32]]
		"spitter_spit":
			segments = [[Wave.SINE, 620.0, 310.0, 0.12, 0.32], [Wave.NOISE, 0.0, 0.0, 0.045, 0.16]]
		"spitter_impact":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.08, 0.26], [Wave.SINE, 420.0, 160.0, 0.12, 0.22]]
		"rusher_warning":
			segments = [[Wave.TRIANGLE, 95.0, 185.0, 0.18, 0.42], [Wave.SQUARE, 280.0, 410.0, 0.10, 0.24]]
		"rusher_charge":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.10, 0.24], [Wave.SAW, 240.0, 92.0, 0.18, 0.24]]
		"rusher_wall":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.12, 0.48], [Wave.SQUARE, 115.0, 48.0, 0.16, 0.42]]
		"poison_pool":
			segments = [[Wave.SINE, 210.0, 390.0, 0.13, 0.28], [Wave.SINE, 390.0, 150.0, 0.13, 0.22]]
		"exploder_warning":
			segments = [[Wave.SQUARE, 210.0, 360.0, 0.12, 0.28], [Wave.SQUARE, 275.0, 455.0, 0.12, 0.34]]
		"exploder_blast":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.16, 0.58], [Wave.SAW, 105.0, 38.0, 0.28, 0.48]]
		"boss_energy":
			segments = [[Wave.SINE, 180.0, 520.0, 0.28, 0.3], [Wave.TRIANGLE, 660.0, 740.0, 0.12, 0.2]]
		"boss_spread":
			segments = [[Wave.SAW, 440.0, 180.0, 0.13, 0.33], [Wave.NOISE, 0.0, 0.0, 0.045, 0.12]]
		"boss_slam_warning":
			segments = [[Wave.TRIANGLE, 135.0, 92.0, 0.24, 0.42], [Wave.SQUARE, 185.0, 185.0, 0.055, 0.28]]
		"boss_slam":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.12, 0.48], [Wave.SAW, 92.0, 42.0, 0.25, 0.46]]
		"boss_charge_warning":
			segments = [[Wave.SAW, 105.0, 245.0, 0.27, 0.4], [Wave.TRIANGLE, 280.0, 390.0, 0.10, 0.26]]
		"boss_charge":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.12, 0.3], [Wave.SAW, 195.0, 72.0, 0.22, 0.36]]
		"boss_phase2":
			segments = [[Wave.SAW, 125.0, 460.0, 0.28, 0.38], [Wave.SINE, 690.0, 520.0, 0.24, 0.28]]
		"boss_summon":
			segments = [[Wave.SINE, 330.0, 660.0, 0.18, 0.28], [Wave.TRIANGLE, 780.0, 440.0, 0.22, 0.32]]
		"boss_burst_warning":
			segments = [[Wave.SINE, 110.0, 330.0, 0.75, 0.34], [Wave.TRIANGLE, 620.0, 880.0, 0.16, 0.2]]
		"boss_burst":
			segments = [[Wave.SAW, 480.0, 120.0, 0.24, 0.38], [Wave.NOISE, 0.0, 0.0, 0.14, 0.25]]
		"enemy_spawn":
			segments = [[Wave.SINE, 250.0, 410.0, 0.09, 0.20], [Wave.TRIANGLE, 520.0, 620.0, 0.08, 0.16]]
		"enemy_aggro":
			segments = [[Wave.SQUARE, 310.0, 470.0, 0.07, 0.24]]
		"crawler_death":
			segments = [[Wave.SQUARE, 350.0, 92.0, 0.18, 0.34], [Wave.NOISE, 0.0, 0.0, 0.07, 0.18]]
		"spitter_death":
			segments = [[Wave.SINE, 560.0, 130.0, 0.24, 0.32], [Wave.NOISE, 0.0, 0.0, 0.06, 0.18]]
		"rusher_death":
			segments = [[Wave.SAW, 250.0, 58.0, 0.20, 0.36], [Wave.NOISE, 0.0, 0.0, 0.06, 0.18]]
		"poison_slime_death":
			segments = [[Wave.SINE, 390.0, 115.0, 0.24, 0.3], [Wave.SINE, 510.0, 170.0, 0.18, 0.18]]
		"arrow_rain":
			segments = [
				[Wave.NOISE, 0.0, 0.0, 0.14, 0.24],
				[Wave.TRIANGLE, 760.0, 320.0, 0.08, 0.22],
				[Wave.NOISE, 0.0, 0.0, 0.10, 0.20],
				[Wave.TRIANGLE, 640.0, 260.0, 0.08, 0.18],
			]
		"earthshatter":
			segments = [[Wave.SAW, 170.0, 48.0, 0.22, 0.42], [Wave.NOISE, 0.0, 0.0, 0.18, 0.34]]
		"crypt_guard_swing":
			segments = [[Wave.TRIANGLE, 115.0, 62.0, 0.16, 0.42], [Wave.NOISE, 0.0, 0.0, 0.06, 0.28]]
		"bone_archer_shot":
			segments = [[Wave.SINE, 520.0, 270.0, 0.10, 0.28], [Wave.NOISE, 0.0, 0.0, 0.035, 0.18]]
		"bone_archer_impact":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.07, 0.3], [Wave.TRIANGLE, 330.0, 110.0, 0.12, 0.24]]
		"crypt_guard_death":
			segments = [[Wave.SAW, 145.0, 42.0, 0.28, 0.42], [Wave.NOISE, 0.0, 0.0, 0.12, 0.3]]
		"bone_archer_death":
			segments = [[Wave.SINE, 620.0, 105.0, 0.28, 0.34], [Wave.NOISE, 0.0, 0.0, 0.07, 0.24]]
		"crypt_guard_slam":
			segments = [[Wave.SAW, 130.0, 40.0, 0.24, 0.46], [Wave.NOISE, 0.0, 0.0, 0.16, 0.36]]
		"grave_witch_cast":
			segments = [[Wave.SINE, 380.0, 210.0, 0.22, 0.30], [Wave.TRIANGLE, 240.0, 160.0, 0.18, 0.22]]
		"grave_witch_death":
			segments = [[Wave.SINE, 480.0, 115.0, 0.30, 0.34], [Wave.NOISE, 0.0, 0.0, 0.08, 0.22]]
		"crypt_resurrect":
			segments = [[Wave.TRIANGLE, 160.0, 340.0, 0.26, 0.34], [Wave.SINE, 340.0, 520.0, 0.20, 0.26]]
		"warden_spawn":
			segments = [[Wave.SINE, 120.0, 260.0, 0.28, 0.32], [Wave.TRIANGLE, 260.0, 180.0, 0.22, 0.24]]
		"infernal_spawn":
			segments = [[Wave.SAW, 95.0, 180.0, 0.30, 0.34], [Wave.NOISE, 0.0, 0.0, 0.18, 0.26]]
		"infernal_transition":
			segments = [[Wave.SAW, 80.0, 240.0, 0.35, 0.44], [Wave.NOISE, 0.0, 0.0, 0.28, 0.42]]
		"infernal_dash_windup":
			segments = [[Wave.TRIANGLE, 190.0, 420.0, 0.18, 0.28]]
		"infernal_dash":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.14, 0.34], [Wave.SAW, 260.0, 110.0, 0.16, 0.30]]
		"infernal_wall_impact":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.18, 0.48], [Wave.SAW, 110.0, 42.0, 0.24, 0.46]]
		"infernal_barrage":
			segments = [[Wave.SAW, 420.0, 220.0, 0.12, 0.28], [Wave.NOISE, 0.0, 0.0, 0.08, 0.20]]
		"infernal_pursuit":
			segments = [[Wave.SINE, 160.0, 320.0, 0.24, 0.34], [Wave.TRIANGLE, 240.0, 140.0, 0.18, 0.26]]
		"infernal_death":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.36, 0.46], [Wave.SAW, 140.0, 38.0, 0.42, 0.44]]
		"warden_step":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.045, 0.14], [Wave.TRIANGLE, 78.0, 48.0, 0.06, 0.16]]
		"warden_slash":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.10, 0.30], [Wave.SAW, 540.0, 170.0, 0.12, 0.28]]
		"warden_slam":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.14, 0.48], [Wave.SAW, 88.0, 36.0, 0.28, 0.48]]
		"warden_projectile":
			segments = [[Wave.SINE, 520.0, 760.0, 0.11, 0.26], [Wave.TRIANGLE, 640.0, 320.0, 0.10, 0.20]]
		"warden_projectile_bounce":
			segments = [[Wave.TRIANGLE, 780.0, 420.0, 0.08, 0.24], [Wave.SINE, 980.0, 620.0, 0.07, 0.18]]
		"warden_spikes":
			segments = [[Wave.SQUARE, 260.0, 520.0, 0.09, 0.28], [Wave.NOISE, 0.0, 0.0, 0.08, 0.26]]
		"warden_spirit_summon":
			segments = [[Wave.SINE, 380.0, 720.0, 0.20, 0.28], [Wave.TRIANGLE, 720.0, 460.0, 0.20, 0.24]]
		"warden_spirit_chase":
			segments = [[Wave.SINE, 480.0, 620.0, 0.16, 0.16], [Wave.SINE, 620.0, 440.0, 0.16, 0.14]]
		"warden_phase2":
			segments = [[Wave.SAW, 110.0, 480.0, 0.32, 0.40], [Wave.SINE, 720.0, 540.0, 0.28, 0.30]]
		"warden_death":
			segments = [[Wave.SAW, 280.0, 42.0, 0.65, 0.48], [Wave.NOISE, 0.0, 0.0, 0.30, 0.32]]
		"warden_ambience":
			segments = [[Wave.SINE, 68.0, 82.0, 0.45, 0.12], [Wave.TRIANGLE, 136.0, 118.0, 0.40, 0.08]]
		"fire_imp_shot":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.05, 0.22], [Wave.SAW, 520.0, 240.0, 0.11, 0.28]]
		"fire_imp_impact":
			segments = [[Wave.NOISE, 0.0, 0.0, 0.09, 0.30], [Wave.SAW, 360.0, 120.0, 0.12, 0.26]]
		"fire_imp_death":
			segments = [[Wave.SAW, 640.0, 140.0, 0.24, 0.34], [Wave.NOISE, 0.0, 0.0, 0.09, 0.24]]
		"lava_orc_swing":
			segments = [[Wave.SAW, 125.0, 58.0, 0.17, 0.42], [Wave.NOISE, 0.0, 0.0, 0.08, 0.30]]
		"lava_orc_death":
			segments = [[Wave.SAW, 130.0, 36.0, 0.30, 0.44], [Wave.NOISE, 0.0, 0.0, 0.16, 0.32]]
		_:
			return null
	if (segments[0] as Array).size() > 5:
		return _render_layers(segments)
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
	return _make_stream(data)


## Mixes [param layers] so they sound together. Noise layers use their pitch as a
## sample-and-hold rate, so a low one is a dull crunch instead of a hiss. The decay
## is squared and the attack is short: the energy sits at the start, like a blow.
static func _render_layers(layers: Array) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = NOISE_SEED
	var total := 0
	for layer in layers:
		total = maxi(total, int((float(layer[5]) + float(layer[3])) * MIX_RATE))
	var mix := PackedFloat32Array()
	mix.resize(total)
	for layer in layers:
		var wave: int = layer[0]
		var count := int(float(layer[3]) * MIX_RATE)
		var start := int(float(layer[5]) * MIX_RATE)
		var phase := 0.0
		var held_noise := rng.randf_range(-1.0, 1.0)
		for i in count:
			if start + i >= total:
				break
			var t := float(i) / float(maxi(count - 1, 1))
			# The pitch falls fast at first, which is what makes a thump.
			var hz := lerpf(float(layer[2]), float(layer[1]), (1.0 - t) * (1.0 - t))
			phase += hz / MIX_RATE
			if phase >= 1.0:
				phase = fmod(phase, 1.0)
				held_noise = rng.randf_range(-1.0, 1.0)
			var envelope := minf(1.0, float(i) / (MIX_RATE * 0.001)) * (1.0 - t) * (1.0 - t)
			var sample := held_noise if wave == Wave.NOISE else _oscillator(wave, phase, rng)
			mix[start + i] += sample * float(layer[4]) * envelope
	var data := PackedByteArray()
	data.resize(total * 2)
	for i in total:
		# tanh rounds loud peaks off instead of clipping them.
		data.encode_s16(i * 2, int(tanh(mix[i]) * LAYERED_GAIN * 32767.0))
	return _make_stream(data)


static func _make_stream(data: PackedByteArray) -> AudioStreamWAV:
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
