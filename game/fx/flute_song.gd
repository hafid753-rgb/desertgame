class_name FluteSong
extends RefCounted
## A Mauritanian-style reed flute, synthesised (no samples). The physics of
## an end-blown flute's tone: an air jet across the open end drives the air
## column, so the sound is a strong fundamental with weak harmonics (the
## column is open at both ends: all harmonics, falling off), breath noise
## from the jet's turbulence, a short noisy "chiff" while the jet locks onto
## the column at each attack, and a slow vibrato from the breath (~5 Hz,
## +-0.6 %). The melody stays in a mode with a flat second and flat sixth
## (D Eb F G A Bb C), the minor colour of the "black" side of Moorish
## music, with grace notes. A short comb-filter reverb gives the oasis air.

const SR := 22050
const MELODY := [
	# [midi, seconds, grace-note midi or 0]
	[81, 0.7, 0], [79, 0.35, 77], [77, 0.45, 0], [79, 0.35, 0], [81, 1.1, 82],
	[79, 0.3, 0], [77, 0.3, 0], [75, 0.35, 0], [74, 1.5, 0], [0, 0.4, 0],
	[74, 0.3, 0], [77, 0.3, 0], [79, 0.3, 0], [81, 0.65, 0], [84, 0.55, 0],
	[82, 0.3, 0], [81, 0.3, 0], [79, 0.9, 81], [77, 0.3, 0], [79, 0.3, 0],
	[75, 0.45, 0], [74, 1.8, 0], [0, 0.6, 0],
]


static func _note(buf: PackedFloat32Array, at: int, midi: int, dur: float, rng: RandomNumberGenerator) -> void:
	var f0 := 440.0 * pow(2.0, (midi - 69) / 12.0)
	var n := int(dur * SR)
	var ph := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / SR
		var vib := 1.0 + 0.006 * sin(TAU * 5.1 * t) * smoothstep(0.15, 0.4, t)
		ph += TAU * f0 * vib / SR
		var tone := sin(ph) + 0.3 * sin(2.0 * ph) + 0.12 * sin(3.0 * ph) + 0.05 * sin(4.0 * ph)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.25        # one-pole low-passed breath
		var chiff := exp(-t / 0.035)
		var env := (1.0 - exp(-t / 0.05)) * clampf((dur - t) / 0.07, 0.0, 1.0)
		var s := (tone * 0.28 + lp * (0.05 + 0.25 * chiff)) * env
		if at + i < buf.size():
			buf[at + i] += s


static func make(repeats: int = 2) -> AudioStreamWAV:
	var total := 0.0
	for nt in MELODY:
		total += float(nt[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var buf := PackedFloat32Array()
	buf.resize(int((total * repeats + 2.0) * SR))
	var at := 0
	for r in repeats:
		for nt in MELODY:
			var d: float = nt[1]
			if int(nt[0]) > 0:
				var g := int(nt[2])
				if g > 0:
					_note(buf, at, g, 0.07, rng)
					_note(buf, at + int(0.07 * SR), int(nt[0]), d - 0.07, rng)
				else:
					_note(buf, at, int(nt[0]), d, rng)
			at += int(d * SR)
	# oasis air: three feedback combs (prime delays) mixed in
	var out := buf.duplicate()
	for dl in [0.037, 0.053, 0.071]:
		var k := int(dl * SR)
		var comb := PackedFloat32Array()
		comb.resize(buf.size())
		for i in buf.size():
			comb[i] = buf[i] + (0.45 * comb[i - k] if i >= k else 0.0)
		for i in buf.size():
			out[i] += comb[i] * 0.12
	var bytes := PackedByteArray()
	bytes.resize(out.size() * 2)
	for i in out.size():
		bytes.encode_s16(i * 2, int(clampf(out[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = bytes
	return w
