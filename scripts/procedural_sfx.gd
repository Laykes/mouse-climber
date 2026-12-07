class_name ProceduralSFX
extends RefCounted

## Generates short procedural AudioStreamWAV sound effects in memory
## so the prototype works out of the box without external audio assets.

const MIX_RATE: int = 22050


static func create_grab_sound() -> AudioStreamWAV:
	# Warm meaty palm-on-rock slap + crisp dry chalk tap (low-pass smoothed for natural foley)
	return _build_filtered_wav(0.095, 0.34, func(t: float, duration: float) -> float:
		var env: float = minf(t / 0.0025, 1.0) * exp(-t * 36.0) * (1.0 - t / duration)
		var sub_phase: float = _sweep_phase(195.0, 74.0, t, duration)
		var meat_thump: float = sin(sub_phase) * 0.72 + sin(sub_phase * 2.0) * 0.16
		var wood_knock: float = sin(TAU * 420.0 * t + sin(TAU * 180.0 * t) * 0.6) * exp(-t * 115.0) * 0.34
		var chalk_slap: float = _hash_noise(t * 22050.0 + 17.0) * exp(-t * 78.0) * 0.42
		return _soft_clip((meat_thump + wood_knock + chalk_slap) * env * 0.85)
	)


static func create_release_sound() -> AudioStreamWAV:
	# Soft chalky brush-off & fabric rustle
	return _build_filtered_wav(0.078, 0.28, func(t: float, duration: float) -> float:
		var env: float = minf(t / 0.005, 1.0) * exp(-t * 34.0) * (1.0 - t / duration)
		var phase: float = _sweep_phase(240.0, 122.0, t, duration)
		var body: float = sin(phase) * 0.48 + sin(phase * 1.5) * 0.14
		var chalk_brush: float = _hash_noise(t * 22050.0 + 73.0) * exp(-t * 52.0) * 0.32
		return _soft_clip((body + chalk_brush) * env * 0.56)
	)


static func create_slip_sound() -> AudioStreamWAV:
	return _build_filtered_wav(0.15, 0.30, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = minf(t / 0.006, 1.0) * exp(-t * 18.0) * (1.0 - p * 0.85)
		var phase: float = _sweep_phase(480.0, 140.0, t, duration)
		var tone: float = sin(phase) * 0.46 + 0.26 * sin(phase * 1.49)
		var scrape: float = _hash_noise(t * 14000.0 + 211.0) * (0.34 + 0.16 * sin(TAU * 44.0 * t))
		return _soft_clip((tone + scrape) * env * 0.62)
	)


static func create_land_sound() -> AudioStreamWAV:
	# Grounded weighty sneaker thud + loose gravel grit
	return _build_filtered_wav(0.16, 0.26, func(t: float, duration: float) -> float:
		var env: float = minf(t / 0.003, 1.0) * exp(-t * 19.0) * (1.0 - t / duration)
		var sub_phase: float = _sweep_phase(135.0, 42.0, t, duration)
		var thump: float = sin(sub_phase) * 0.88 + sin(sub_phase * 2.0) * 0.20
		var grit: float = _hash_noise(t * 16000.0 + 331.0) * exp(-t * 48.0) * 0.38
		return _soft_clip((thump + grit) * env * 0.78)
	)


static func create_victory_sound() -> AudioStreamWAV:
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.50] # C5 - E5 - G5 - C6
	return _build_wav(0.82, func(t: float, duration: float) -> float:
		var signal_sum: float = 0.0
		for i in range(notes.size()):
			var onset: float = float(i) * 0.085
			if t >= onset:
				var local_t: float = t - onset
				var note_freq: float = notes[i]
				var env: float = minf(local_t / 0.010, 1.0) * exp(-local_t * 3.8)
				var voice: float = (
					sin(TAU * note_freq * local_t) * 0.62
					+ sin(TAU * note_freq * 2.0 * local_t) * 0.24 * exp(-local_t * 6.0)
					+ sin(TAU * note_freq * 3.0 * local_t) * 0.10 * exp(-local_t * 9.0)
				)
				signal_sum += voice * env * 0.34
		# Warm sparkle chord sustain on final hit
		if t >= 0.255:
			var chord_t: float = t - 0.255
			var chord_env: float = minf(chord_t / 0.025, 1.0) * exp(-chord_t * 3.0)
			var shimmer: float = (
				sin(TAU * 1318.51 * chord_t) * 0.14
				+ sin(TAU * 1567.98 * chord_t) * 0.10
			)
			signal_sum += shimmer * chord_env
		var tail: float = clampf((duration - t) / 0.09, 0.0, 1.0)
		return _soft_clip(signal_sum * tail)
	)


static func create_dyno_sound() -> AudioStreamWAV:
	return _build_wav(0.15, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = minf(t / 0.008, 1.0) * exp(-t * 17.0) * (1.0 - p * 0.45)
		var pop_phase: float = _sweep_phase(175.0, 680.0, t, duration)
		var pop: float = sin(pop_phase) * 0.60 + sin(pop_phase * 2.0) * 0.16
		var whoosh_freq: float = lerpf(320.0, 1180.0, p)
		var air: float = (
			sin(TAU * (whoosh_freq + 95.0 * sin(TAU * 39.0 * t)) * t) * 0.22
			+ _hash_noise(t * 18000.0 + 409.0) * 0.20 * sin(PI * p)
		)
		return _soft_clip((pop + air) * env * 0.66)
	)


static func create_crumble_sound() -> AudioStreamWAV:
	return _build_filtered_wav(0.24, 0.32, func(t: float, duration: float) -> float:
		var env: float = minf(t / 0.004, 1.0) * exp(-t * 11.5) * (1.0 - t / duration)
		var rumble: float = sin(_sweep_phase(118.0, 38.0, t, duration)) * 0.64
		var crack_pulse: float = exp(-fmod(t, 0.036) * 85.0)
		var grit: float = (
			sin(TAU * 620.0 * t + sin(TAU * 210.0 * t) * 3.1) * 0.24
			+ sin(TAU * 1080.0 * t) * crack_pulse * 0.32
			+ _hash_noise(t * 20000.0 + 521.0) * (0.34 + 0.36 * crack_pulse)
		)
		return _soft_clip((rumble + grit) * env * 0.72)
	)


static func create_bounce_sound() -> AudioStreamWAV:
	return _build_wav(0.22, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = minf(t / 0.006, 1.0) * exp(-t * 11.5) * (1.0 - p * 0.35)
		var base_phase: float = _sweep_phase(210.0, 860.0, pow(p, 0.72) * duration, duration)
		var wobble: float = sin(TAU * 26.0 * t) * 1.15 * exp(-t * 8.0)
		var tone: float = (
			sin(base_phase + wobble) * 0.65
			+ sin(base_phase * 2.0 + wobble * 1.4) * 0.26
			+ sin(base_phase * 3.0) * 0.09 * exp(-t * 22.0)
		)
		var kick: float = sin(_sweep_phase(190.0, 70.0, t, 0.045)) * exp(-t * 75.0) * 0.35
		return _soft_clip((tone + kick) * env * 0.64)
	)


static func create_big_fall_sound() -> AudioStreamWAV:
	return _build_wav(0.28, func(t: float, duration: float) -> float:
		var env: float = minf(t / 0.004, 1.0) * exp(-t * 10.0) * (1.0 - t / duration)
		var thud: float = (
			sin(_sweep_phase(122.0, 32.0, t, duration)) * 0.82
			+ sin(_sweep_phase(64.0, 26.0, t, duration)) * 0.34
		)
		var crunch: float = (
			sin(TAU * 421.0 * t + sin(TAU * 157.0 * t) * 2.8) * exp(-t * 32.0) * 0.34
			+ _hash_noise(t * 18000.0 + 643.0) * exp(-t * 28.0) * 0.38
		)
		return _soft_clip((thud + crunch) * env * 0.76)
	)


static func create_clutch_save_sound() -> AudioStreamWAV:
	return _build_wav(0.36, func(t: float, duration: float) -> float:
		var out: float = 0.0
		# Crisp grab snap transient at t = 0
		var snap_env: float = minf(t / 0.002, 1.0) * exp(-t * 55.0)
		var snap: float = (
			sin(_sweep_phase(290.0, 110.0, t, 0.06)) * 0.58
			+ sin(TAU * 920.0 * t) * exp(-t * 120.0) * 0.38
			+ _hash_noise(t * 22050.0 + 701.0) * exp(-t * 105.0) * 0.30
		)
		out += snap * snap_env * 0.78

		# Triumphant rising 2-note chord: G5+B5 -> C6+E6
		if t >= 0.025:
			var t1: float = t - 0.025
			var env1: float = minf(t1 / 0.008, 1.0) * exp(-t1 * 12.0)
			var chord1: float = (
				sin(TAU * 783.99 * t1) * 0.42
				+ sin(TAU * 987.77 * t1) * 0.32
				+ sin(TAU * 1567.98 * t1) * 0.14 * exp(-t1 * 18.0)
			)
			out += chord1 * env1 * 0.56

		if t >= 0.110:
			var t2: float = t - 0.110
			var env2: float = minf(t2 / 0.010, 1.0) * exp(-t2 * 7.2)
			var chord2: float = (
				sin(TAU * 1046.50 * t2) * 0.46
				+ sin(TAU * 1318.51 * t2) * 0.36
				+ sin(TAU * 2093.00 * t2) * 0.16 * exp(-t2 * 14.0)
			)
			out += chord2 * env2 * 0.64

		var tail: float = clampf((duration - t) / 0.045, 0.0, 1.0)
		return _soft_clip(out * tail)
	)


static func create_scream_fall_sound() -> AudioStreamWAV:
	return _build_wav(0.45, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var attack: float = minf(t / 0.028, 1.0)
		var release: float = clampf((duration - t) / 0.085, 0.0, 1.0)
		var env: float = attack * release * (1.0 - p * 0.25)
		# Comical descending whistle / vocal gasp with panicky vibrato
		var base_phase: float = _sweep_phase(980.0, 215.0, pow(p, 0.85) * duration, duration)
		var vibrato: float = sin(TAU * 15.5 * t) * (1.45 + 0.9 * p)
		var whistle: float = (
			sin(base_phase + vibrato) * 0.54
			+ sin(base_phase * 2.0 + vibrato * 1.8) * 0.22
			+ sin(base_phase * 3.0 + vibrato * 2.4) * 0.09
		)
		# Airy gasp breath on onset and fall
		var breath_env: float = exp(-t * 6.5) * 0.26 + 0.10
		var breath: float = _hash_noise(t * 16000.0 + 823.0) * breath_env * sin(TAU * 6.0 * t + 1.2)
		return _soft_clip((whistle + breath) * env * 0.56)
	)


static func create_splat_sound() -> AudioStreamWAV:
	return _build_wav(0.38, func(t: float, duration: float) -> float:
		var out: float = 0.0
		# Meaty low impact thud
		var thud_env: float = minf(t / 0.003, 1.0) * exp(-t * 18.0)
		var thud: float = (
			sin(_sweep_phase(138.0, 34.0, t, 0.18)) * 0.80
			+ sin(_sweep_phase(260.0, 62.0, t, 0.11)) * 0.34
		)
		out += thud * thud_env * 0.78

		# Wet comedic slap/splat noise burst
		var slap_env: float = minf(t / 0.004, 1.0) * exp(-t * 28.0)
		var slap_mod: float = 0.55 + 0.45 * sin(TAU * 185.0 * t)
		var slap: float = (
			_hash_noise(t * 19000.0 + 911.0) * 0.55 * slap_mod
			+ sin(_sweep_phase(480.0, 140.0, t, 0.09)) * 0.30
		)
		out += slap * slap_env * 0.65

		# Comical dizzy warble tail
		if t >= 0.055:
			var wt: float = t - 0.055
			var warble_env: float = minf(wt / 0.025, 1.0) * exp(-wt * 6.2)
			var dizzy_phase: float = TAU * 315.0 * wt + sin(TAU * 13.5 * wt) * 3.4
			var dizzy: float = (
				sin(dizzy_phase) * 0.38
				+ sin(dizzy_phase * 1.505) * 0.18
			)
			out += dizzy * warble_env * 0.48

		var tail: float = clampf((duration - t) / 0.04, 0.0, 1.0)
		return _soft_clip(out * tail)
	)


static func create_tension_creak_sound() -> AudioStreamWAV:
	return _build_wav(0.15, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = minf(t / 0.012, 1.0) * clampf((duration - t) / 0.032, 0.0, 1.0)
		# Stick-slip amplitude gating creates convincing rope/grip strain creak
		var pulse_rate: float = lerpf(34.0, 56.0, p)
		var stick_slip: float = pow(0.5 + 0.5 * sin(TAU * pulse_rate * t), 2.6)
		var core_phase: float = _sweep_phase(255.0, 365.0, t, duration)
		var creak: float = (
			sin(core_phase + sin(core_phase * 2.13) * 1.4) * 0.52
			+ sin(core_phase * 3.17) * 0.24
			+ _hash_noise(t * 15000.0 + 1013.0) * 0.18
		)
		return _soft_clip(creak * (0.28 + 0.72 * stick_slip) * env * 0.58)
	)


static func create_sticky_grab_sound() -> AudioStreamWAV:
	return _build_wav(0.14, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = minf(t / 0.008, 1.0) * exp(-t * 16.0) * (1.0 - p * 0.5)
		# Squelchy honey dip: bends down then bubbles up
		var squelch_freq: float = 280.0 - 110.0 * sin(PI * p) + 190.0 * p * p
		var squelch_phase: float = TAU * squelch_freq * t + sin(TAU * 46.0 * t) * 1.6 * (1.0 - p)
		var goo_tone: float = (
			sin(squelch_phase) * 0.54
			+ sin(squelch_phase * 2.04) * 0.28
		)
		var wet_crackle: float = _hash_noise(t * 17000.0 + 1129.0) * pow(0.5 + 0.5 * sin(TAU * 62.0 * t), 2.0) * 0.34
		return _soft_clip((goo_tone + wet_crackle) * env * 0.68)
	)


static func create_sticky_pop_sound() -> AudioStreamWAV:
	return _build_wav(0.115, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var out: float = 0.0
		# Brief wet suction tug before the pop
		if t < 0.032:
			var tug_env: float = sin(PI * (t / 0.032))
			out += sin(_sweep_phase(170.0, 290.0, t, 0.032)) * tug_env * 0.28
			out += _hash_noise(t * 14000.0 + 1237.0) * tug_env * 0.16
		# Crisp upward suction cork-pop
		if t >= 0.022:
			var pt: float = t - 0.022
			var pop_dur: float = duration - 0.022
			var pop_env: float = minf(pt / 0.003, 1.0) * exp(-pt * 34.0)
			var pop_phase: float = _sweep_phase(220.0, 840.0, pow(clampf(pt / pop_dur, 0.0, 1.0), 0.65) * pop_dur, pop_dur)
			var pop: float = (
				sin(pop_phase) * 0.68
				+ sin(pop_phase * 1.98) * 0.24 * exp(-pt * 50.0)
				+ _hash_noise(pt * 21000.0 + 1301.0) * exp(-pt * 85.0) * 0.22
			)
			out += pop * pop_env * 0.78
		var tail: float = clampf((duration - t) / 0.015, 0.0, 1.0)
		return _soft_clip(out * tail * (1.0 - p * 0.15))
	)


static func create_bell_ding_sound() -> AudioStreamWAV:
	return _build_wav(0.64, func(t: float, duration: float) -> float:
		var fundamental: float = 1174.66 # D6 bright metallic bell
		var attack: float = minf(t / 0.0025, 1.0)
		# Classic metallic bell inharmonic partial ratios
		var body: float = (
			sin(TAU * fundamental * t) * exp(-t * 4.4) * 0.48
			+ sin(TAU * (fundamental * 2.002) * t) * exp(-t * 6.8) * 0.26
			+ sin(TAU * (fundamental * 2.756) * t) * exp(-t * 9.5) * 0.18
			+ sin(TAU * (fundamental * 4.07) * t) * exp(-t * 14.0) * 0.11
			+ sin(TAU * (fundamental * 5.404) * t) * exp(-t * 21.0) * 0.07
		)
		# Subtle metallic shimmer beat + crisp clapper click
		var shimmer: float = 0.90 + 0.10 * sin(TAU * 7.5 * t)
		var strike: float = sin(TAU * 3650.0 * t) * exp(-t * 140.0) * 0.26
		var tail: float = clampf((duration - t) / 0.06, 0.0, 1.0)
		return _soft_clip((body * shimmer + strike) * attack * tail * 0.76)
	)


static func create_bumper_sound() -> AudioStreamWAV:
	return _build_wav(0.24, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = minf(t / 0.003, 1.0) * exp(-t * 10.5) * (1.0 - p * 0.35)
		# Arcade pinball solenoid kick
		var kick: float = sin(_sweep_phase(220.0, 62.0, t, 0.05)) * exp(-t * 62.0) * 0.45
		# Vibrant FM pinball bumper boing
		var pitch_phase: float = _sweep_phase(310.0, 920.0, pow(p, 0.55) * duration, duration)
		var mod: float = sin(TAU * 52.0 * t) * 1.9 * exp(-t * 7.5)
		var boing: float = (
			sin(pitch_phase + mod) * 0.56
			+ sin(pitch_phase * 2.0 + mod * 0.8) * 0.26
			+ sin(TAU * 1320.0 * t) * exp(-t * 22.0) * 0.18
		)
		return _soft_clip((kick + boing) * env * 0.72)
	)


static func create_bird_squawk_sound() -> AudioStreamWAV:
	return _build_wav(0.28, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = minf(t / 0.015, 1.0) * clampf((duration - t) / 0.055, 0.0, 1.0)
		# Seagull rise-then-drop nasal pitch contour
		var arch: float = sin(PI * pow(p, 0.75))
		var freq: float = 680.0 + 580.0 * arch - 140.0 * p
		var flutter: float = 1.0 + 0.22 * sin(TAU * 36.0 * t)
		var ph: float = TAU * freq * t + sin(TAU * 42.0 * t) * 1.3
		# Raspy nasal formant harmonic stack
		var nasal: float = (
			sin(ph) * 0.42
			+ sin(ph * 2.0) * 0.34
			+ sin(ph * 3.0) * 0.22
			+ sin(ph * 4.0) * 0.11
		)
		var rasp: float = _hash_noise(t * 15000.0 + 1511.0) * 0.14
		return _soft_clip((nasal * flutter + rasp) * env * 0.58)
	)


static func create_splash_sound() -> AudioStreamWAV:
	return _build_wav(0.28, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = minf(t / 0.008, 1.0) * exp(-t * 8.5) * (1.0 - p * 0.35)
		var plop: float = sin(_sweep_phase(360.0, 115.0, t, 0.10)) * exp(-t * 24.0) * 0.45
		var bubble_lfo: float = 0.65 + 0.35 * sin(TAU * 28.0 * t)
		var spray: float = _hash_noise(t * 19000.0 + 1609.0) * 0.58 * bubble_lfo
		var bloop: float = sin(_sweep_phase(420.0, 760.0, maxf(0.0, t - 0.05), 0.16)) * exp(-maxf(0.0, t - 0.05) * 16.0) * 0.25
		return _soft_clip((plop + spray + bloop) * env * 0.72)
	)


static func create_swim_stroke_sound() -> AudioStreamWAV:
	return _build_wav(0.16, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = sin(PI * p) * exp(-t * 6.0)
		var sweep: float = sin(_sweep_phase(210.0, 105.0, t, duration)) * 0.46
		var swoosh: float = _hash_noise(t * 11000.0 + 1709.0) * 0.38 * (0.5 + 0.5 * sin(TAU * 18.0 * t))
		var bloop: float = sin(_sweep_phase(340.0, 540.0, t, duration)) * 0.22 * (1.0 - p)
		return _soft_clip((sweep + swoosh + bloop) * env * 0.68)
	)


static func create_wing_flap_sound() -> AudioStreamWAV:
	return _build_wav(0.18, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = minf(t / 0.018, 1.0) * exp(-t * 11.5) * (1.0 - p * 0.4)
		var air_whoosh: float = _hash_noise(t * 14500.0 + 1811.0) * (0.48 + 0.32 * sin(PI * p))
		var feather_thump: float = sin(_sweep_phase(195.0, 78.0, t, 0.09)) * exp(-t * 28.0) * 0.52
		return _soft_clip((air_whoosh + feather_thump) * env * 0.68)
	)


static func create_slingshot_sound() -> AudioStreamWAV:
	return _build_wav(0.26, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = minf(t / 0.004, 1.0) * exp(-t * 10.5) * (1.0 - p * 0.25)
		var twang_freq: float = lerpf(185.0, 620.0, pow(p, 0.45)) + sin(TAU * 42.0 * t) * 45.0 * (1.0 - p)
		var twang: float = sin(TAU * twang_freq * t) * 0.62 + sin(TAU * twang_freq * 2.0 * t) * 0.26
		var snap_zip: float = _hash_noise(t * 21000.0 + 1907.0) * exp(-t * 32.0) * 0.30
		return _soft_clip((twang + snap_zip) * env * 0.72)
	)


static func create_sizzle_sound() -> AudioStreamWAV:
	return _build_wav(0.24, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = minf(t / 0.006, 1.0) * exp(-t * 8.0) * (1.0 - p * 0.3)
		var hiss: float = _hash_noise(t * 22050.0 + 2011.0) * (0.62 + 0.28 * sin(TAU * 65.0 * t))
		var crackle: float = sin(TAU * 1680.0 * t + sin(TAU * 312.0 * t) * 2.8) * exp(-fmod(t, 0.045) * 75.0) * 0.28
		return _soft_clip((hiss + crackle) * env * 0.64)
	)


static func create_laser_zap_sound() -> AudioStreamWAV:
	return _build_wav(0.22, func(t: float, duration: float) -> float:
		var p: float = t / duration
		var env: float = minf(t / 0.003, 1.0) * exp(-t * 14.0) * (1.0 - p * 0.2)
		var zap_phase: float = _sweep_phase(1650.0, 190.0, pow(p, 0.52) * duration, duration)
		var mod: float = sin(TAU * 120.0 * t) * 2.2 * (1.0 - p * 0.6)
		var zap: float = sin(zap_phase + mod) * 0.64 + sin(zap_phase * 2.0) * 0.24
		var spark: float = _hash_noise(t * 20000.0 + 2113.0) * exp(-t * 36.0) * 0.25
		return _soft_clip((zap + spark) * env * 0.72)
	)


static func create_phase_tick_sound() -> AudioStreamWAV:
	return _build_wav(0.08, func(t: float, duration: float) -> float:
		var env: float = minf(t / 0.002, 1.0) * exp(-t * 48.0) * (1.0 - t / duration)
		var tone: float = sin(TAU * 880.0 * t) * 0.56 + sin(TAU * 1320.0 * t) * 0.34
		return _soft_clip(tone * env * 0.65)
	)


static func create_wind_loop() -> AudioStreamWAV:
	var duration_sec: float = 1.6
	var sample_count: int = maxi(1, int(round(duration_sec * float(MIX_RATE))))

	# Deterministic white noise base
	var rng := RandomNumberGenerator.new()
	rng.seed = 424219
	var raw_noise: PackedFloat32Array = PackedFloat32Array()
	raw_noise.resize(sample_count)
	for i in range(sample_count):
		raw_noise[i] = rng.randf_range(-1.0, 1.0)

	# Run two-pole low-pass + high-pass DC-blocking filter circularly (2 passes)
	# so filter state at sample 0 seamlessly matches sample_count - 1.
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp_prev_in: float = 0.0
	var hp_prev_out: float = 0.0
	var filtered: PackedFloat32Array = PackedFloat32Array()
	filtered.resize(sample_count)

	for pass_idx in range(2):
		for i in range(sample_count):
			var phase_frac: float = float(i) / float(sample_count)
			# Integer-cycle cutoff modulation guarantees seamless loop boundary
			var gust: float = (
				0.55
				+ 0.28 * sin(TAU * 1.0 * phase_frac + 0.4)
				+ 0.17 * sin(TAU * 2.0 * phase_frac + 1.9)
			)
			var alpha: float = clampf(0.032 + 0.055 * gust, 0.02, 0.14)
			var x: float = raw_noise[i]
			lp1 += alpha * (x - lp1)
			lp2 += alpha * (lp1 - lp2)
			# Gentle high-pass to prevent low-frequency rumble/DC drift
			var hp: float = 0.992 * (hp_prev_out + lp2 - hp_prev_in)
			hp_prev_in = lp2
			hp_prev_out = hp
			if pass_idx == 1:
				var howl: float = sin(TAU * (360.0 * phase_frac + 2.0 * sin(TAU * phase_frac))) * 0.018 * gust
				var sample_val: float = _soft_clip((hp * (1.85 + 0.75 * gust) + howl) * 0.48)
				filtered[i] = sample_val

	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in range(sample_count):
		var clamped: float = clampf(filtered[i], -1.0, 1.0)
		var pcm: int = clampi(int(round(clamped * 32767.0)), -32768, 32767)
		data.encode_s16(i * 2, pcm)

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = sample_count
	return stream


static func _sweep_phase(f0: float, f1: float, t: float, duration: float) -> float:
	var safe_dur: float = maxf(duration, 0.0001)
	var clamped_t: float = clampf(t, 0.0, safe_dur)
	return TAU * (f0 * clamped_t + 0.5 * (f1 - f0) * clamped_t * clamped_t / safe_dur)


static func _hash_noise(n: float) -> float:
	var s: float = sin(n * 12.9898 + 78.233) * 43758.5453
	return (s - floor(s)) * 2.0 - 1.0


static func _soft_clip(x: float) -> float:
	return clampf(tanh(x), -1.0, 1.0)


static func _build_filtered_wav(duration_sec: float, lp_alpha: float, sample_fn: Callable) -> AudioStreamWAV:
	var sample_count: int = maxi(1, int(round(duration_sec * float(MIX_RATE))))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var lp: float = 0.0
	var a: float = clampf(lp_alpha, 0.04, 1.0)
	for i in range(sample_count):
		var t: float = float(i) / float(MIX_RATE)
		var raw: float = clampf(float(sample_fn.call(t, duration_sec)), -1.0, 1.0)
		lp += a * (raw - lp)
		var pcm: int = clampi(int(round(clampf(lp, -1.0, 1.0) * 32767.0)), -32768, 32767)
		data.encode_s16(i * 2, pcm)

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	return stream


static func _build_wav(duration_sec: float, sample_fn: Callable) -> AudioStreamWAV:
	var sample_count: int = maxi(1, int(round(duration_sec * float(MIX_RATE))))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in range(sample_count):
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
