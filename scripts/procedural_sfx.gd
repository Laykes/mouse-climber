class_name ProceduralSFX
extends RefCounted

## Generates short procedural AudioStreamWAV sound effects in memory
## so the prototype works out of the box without external audio assets.

const MIX_RATE: int = 22050


static func create_grab_sound() -> AudioStreamWAV:
	return _build_wav(0.075, func(t: float, duration: float) -> float:
		var env: float = exp(-t * 48.0) * (1.0 - t / duration)
		var tone: float = sin(TAU * lerpf(210.0, 95.0, t / duration) * t)
		var click: float = sin(TAU * 620.0 * t) * exp(-t * 140.0) * 0.45
		return (tone * 0.55 + click) * env * 0.45
	)


static func create_release_sound() -> AudioStreamWAV:
	return _build_wav(0.065, func(t: float, duration: float) -> float:
		var env: float = exp(-t * 42.0) * (1.0 - t / duration)
		var tone: float = sin(TAU * lerpf(280.0, 150.0, t / duration) * t)
		return tone * env * 0.30
	)


static func create_slip_sound() -> AudioStreamWAV:
	return _build_wav(0.12, func(t: float, duration: float) -> float:
		var env: float = exp(-t * 24.0) * (1.0 - t / duration)
		var freq: float = lerpf(460.0, 170.0, t / duration)
		var tone: float = sin(TAU * freq * t) + 0.35 * sin(TAU * freq * 1.47 * t)
		return tone * env * 0.35
	)


static func create_land_sound() -> AudioStreamWAV:
	return _build_wav(0.13, func(t: float, duration: float) -> float:
		var env: float = exp(-t * 26.0) * (1.0 - t / duration)
		var freq: float = lerpf(135.0, 52.0, t / duration)
		return sin(TAU * freq * t) * env * 0.50
	)


static func create_victory_sound() -> AudioStreamWAV:
	var notes := [523.25, 659.25, 783.99, 1046.50] # C5 - E5 - G5 - C6
	return _build_wav(0.68, func(t: float, duration: float) -> float:
		var signal_sum: float = 0.0
		for i in notes.size():
			var onset: float = float(i) * 0.085
			if t >= onset:
				var local_t: float = t - onset
				var env: float = minf(local_t / 0.012, 1.0) * exp(-local_t * 5.2)
				signal_sum += sin(TAU * notes[i] * local_t) * env * 0.28
		var tail: float = clampf((duration - t) / 0.08, 0.0, 1.0)
		return signal_sum * tail
	)


static func create_dyno_sound() -> AudioStreamWAV:
	return _build_wav(0.135, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = minf(t / 0.012, 1.0) * exp(-t * 20.0) * (1.0 - p * 0.5)
		var freq: float = lerpf(190.0, 620.0, p)
		var pop: float = sin(TAU * freq * t) * 0.55
		var air: float = sin(TAU * (freq * 1.9 + 90.0 * sin(TAU * 37.0 * t)) * t) * 0.25
		return (pop + air) * env * 0.45
	)


static func create_crumble_sound() -> AudioStreamWAV:
	return _build_wav(0.18, func(t: float, duration: float) -> float:
		var env: float = exp(-t * 16.0) * (1.0 - t / duration)
		var rumble: float = sin(TAU * lerpf(115.0, 48.0, t / duration) * t) * 0.55
		# Deterministic crunchy crackle via high-frequency inharmonic partials
		var grit: float = (
			sin(TAU * 713.0 * t + sin(TAU * 231.0 * t) * 3.2) * 0.28
			+ sin(TAU * 1193.0 * t) * exp(-fmod(t, 0.045) * 90.0) * 0.35
		)
		return (rumble + grit) * env * 0.50
	)


static func create_bounce_sound() -> AudioStreamWAV:
	return _build_wav(0.19, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = minf(t / 0.008, 1.0) * exp(-t * 13.5) * (1.0 - p * 0.4)
		var freq: float = lerpf(240.0, 880.0, sqrt(p))
		var tone: float = sin(TAU * freq * t) + 0.3 * sin(TAU * freq * 2.0 * t)
		return tone * env * 0.42
	)


static func create_big_fall_sound() -> AudioStreamWAV:
	return _build_wav(0.24, func(t: float, duration: float) -> float:
		var env: float = minf(t / 0.006, 1.0) * exp(-t * 12.0) * (1.0 - t / duration)
		var thud: float = sin(TAU * lerpf(110.0, 34.0, t / duration) * t) * 0.78
		var crunch: float = sin(TAU * 421.0 * t + sin(TAU * 157.0 * t) * 2.5) * exp(-t * 36.0) * 0.35
		return (thud + crunch) * env * 0.62
	)


static func _build_wav(duration_sec: float, sample_fn: Callable) -> AudioStreamWAV:
	var sample_count: int = maxi(1, int(round(duration_sec * float(MIX_RATE))))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in sample_count:
		var t: float = float(i) / float(MIX_RATE)
		var raw: float = clampf(float(sample_fn.call(t, duration_sec)), -1.0, 1.0)
		var pcm: int = clampi(int(round(raw * 32767.0)), -32768, 32767)
		data.encode_s16(i * 2, pcm)

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	return stream
