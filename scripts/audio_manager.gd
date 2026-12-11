class_name AudioManager
extends Node

## Stage 6 audio: original cheerful arcade music + all sound effects,
## synthesised in code as 16-bit PCM AudioStreamWAV. No audio files,
## no licensed audio, no downloads, nothing copied from anywhere.
##
## Music: an 8-bar loop in C major at 132 BPM — a bouncy pentatonic
## melody (sine + 3rd harmonic, mellow square-ish voice), a root/fifth
## bass line, a kick on beats 1 and 3 and a noise hat on the off-beats.
## The melody, bass roots and chord progression are original (composed
## for this game, not transcribed). The loop is generated once, lazily,
## on the first user gesture that starts a run, and loops seamlessly
## (loop ends at a bar boundary, last note decayed, 80 ms edge fades).
##
## SFX: short synthesised tones / noise bursts, each with its own
## shape so they are distinguishable by ear (see the play_* methods).
## Every stream is cached after its first generation.
##
## Browser rule: nothing plays before a user gesture. Music starts in
## Main._begin_run (PLAY click / Space / Enter / PLAY AGAIN) and never
## before; the engine's audio context is resumed by that same gesture.
## Pause: Main pauses the music stream explicitly while the tree is
## paused (Godot does not pause audio on tree pause by itself).
##
## Volumes: apply_settings() maps the Stage 5 SettingsManager values
## (0-100, mute) onto real player volumes. Music sits 8 dB under the
## SFX so the track never drowns the cues. 0 / muted = -80 dB (silent).
##
## Test visibility: cue_log records every cue that fired (in order)
## and last_cue the most recent one, so headless tests and the browser
## test-copy hook can assert the right cue fired for each event.

const SFX_POOL_SIZE: int = 8

# Cue names (also the values recorded in cue_log).
const CUE_PLACE: String = "place"
const CUE_PERFECT: String = "perfect"
const CUE_COMBO: String = "combo"
const CUE_GOLDEN: String = "golden"
const CUE_SPEED: String = "speed"
const CUE_SLOW_MO: String = "slow_mo"
const CUE_WIDTH_BOOST: String = "width_boost"
const CUE_FALL: String = "fall"
const CUE_COLLAPSE: String = "collapse"
const CUE_FANFARE: String = "fanfare"

# Original 8-bar melody, eighth-note grid (MIDI note numbers; C major
# pentatonic, bars: C | G | Am | F | C | G | F | G->C). Composed for
# this game; the last note (C5) leads back into the first (C5), so the
# loop closes on itself.
const MUSIC_MELODY: Array = [
	72, 76, 79, 76, 81, 79, 76, 72,
	74, 79, 83, 79, 81, 79, 74, 71,
	76, 81, 84, 81, 79, 76, 72, 76,
	81, 84, 81, 77, 76, 77, 79, 76,
	72, 76, 79, 76, 81, 79, 76, 72,
	74, 79, 83, 79, 81, 79, 74, 71,
	77, 81, 84, 81, 79, 76, 77, 74,
	79, 83, 86, 83, 79, 74, 67, 72,
]
# Bass root per bar (MIDI): C3 G2 A2 F2 C3 G2 F2 G2. Beats 2 and 4
# play the fifth above the root.
const MUSIC_BASS_ROOTS: Array = [48, 43, 45, 41, 48, 43, 41, 43]

var cue_log: Array[String] = []
var last_cue: String = ""
# Applied volumes, in dB, for tests and the browser hook.
var music_db: float = GameConfig.AUDIO_SILENCE_DB
var sfx_db: float = GameConfig.AUDIO_SILENCE_DB

var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _music_player: AudioStreamPlayer = null
var _cache: Dictionary = {}
var _music_started: bool = false
var _music_paused: bool = false


func _ready() -> void:
	for i in SFX_POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.volume_db = sfx_db
		add_child(p)
		_players.append(p)
	_music_player = AudioStreamPlayer.new()
	_music_player.volume_db = music_db
	add_child(_music_player)


## Map a 0-100 volume to dB (0 = silence). linear_to_db(1.0) = 0 dB.
static func volume_to_db(v: int) -> float:
	if v <= 0:
		return GameConfig.AUDIO_SILENCE_DB
	return linear_to_db(float(v) / 100.0)


## Apply the persisted Stage 5 settings to the real players. Call on
## boot and whenever the settings screen changes a value.
func apply_settings(settings: SettingsManager) -> void:
	var mdb: float = volume_to_db(settings.effective_music_volume())
	# Muted / 0 stays exactly at silence (-80 dB), not -8 + -80.
	music_db = GameConfig.AUDIO_SILENCE_DB if mdb <= GameConfig.AUDIO_SILENCE_DB else GameConfig.AUDIO_MUSIC_BASE_DB + mdb
	sfx_db = volume_to_db(settings.effective_sfx_volume())
	if _music_player != null:
		_music_player.volume_db = music_db
	for p in _players:
		p.volume_db = sfx_db


## True once music has been started and is not currently paused.
func is_music_playing() -> bool:
	return _music_started and not _music_paused


## Start the looping music. Idempotent: calling it while the music is
## already playing only unpauses it. The stream is generated lazily
## here (first user gesture), never at boot, so nothing plays before
## the player interacts.
func start_music() -> void:
	_music_paused = false
	if _music_player != null:
		_music_player.stream_paused = false
	if _music_started:
		return
	_music_player.stream = _music_stream()
	_music_player.play()
	_music_started = true


func stop_music() -> void:
	_music_started = false
	_music_paused = false
	if _music_player != null:
		_music_player.stop()


## Pause / resume the music stream (used by Main on pause/resume and
## around the abandon-confirm dialog, which also pauses the tree).
func set_music_paused(paused: bool) -> void:
	_music_paused = paused
	if _music_player != null:
		_music_player.stream_paused = paused


# ------------------------------------------------------------------ SFX

## Play one stream on the round-robin pool. Skipped (silently) when
## the SFX bus is effectively silent — muted or volume 0.
func _play(stream: AudioStreamWAV) -> void:
	if stream == null:
		return
	if sfx_db <= GameConfig.AUDIO_SILENCE_DB + 0.01:
		return
	var p: AudioStreamPlayer = null
	for i in _players.size():
		var idx: int = (_next_player + i) % _players.size()
		if not _players[idx].playing:
			p = _players[idx]
			_next_player = (idx + 1) % _players.size()
			break
	if p == null:
		p = _players[_next_player]
		_next_player = (_next_player + 1) % _players.size()
	p.stream = stream
	p.play()


func _log(cue: String) -> void:
	last_cue = cue
	cue_log.append(cue)


## Normal (Good / Normal) placement: a short low "thock" — a sine
## falling 340 -> 190 Hz plus a tiny click. Clearly lower and shorter
## than the Perfect chime.
func play_place() -> void:
	_log(CUE_PLACE)
	_play(_tone("place", 340.0, 190.0, 0.10, 0.55))
	_play(_noise("place-click", 0.03, 0.30, 0.005, 0.5))


## Perfect placement: a bright two-note chime, C6 -> G6, higher and
## longer than the place thock, with a soft high shimmer on top.
func play_perfect() -> void:
	_log(CUE_PERFECT)
	_play(_sequence("perfect", [1046.5, 1567.98], 0.11, 0.5))
	_play(_tone("perfect-shimmer", 2093.0, 2093.0, 0.30, 0.12))


## Combo progression: a quick three-note rising run whose pitch climbs
## with the streak (one semitone per Perfect past streak 3, capped at
## +12), so a long streak sounds higher than a short one. Only called
## for streaks >= 3.
func play_combo(streak: int) -> void:
	_log(CUE_COMBO)
	var semis: float = float(mini(streak - 3, 12))
	var lift: float = pow(2.0, semis / 12.0)
	_play(_sequence("combo-%d" % streak, [659.25 * lift, 830.61 * lift, 987.77 * lift], 0.07, 0.45))


## Golden Bonus platform landed: a fast four-note sparkle, higher and
## quicker than the Perfect chime.
func play_golden() -> void:
	_log(CUE_GOLDEN)
	_play(_sequence("golden", [1318.5, 1568.0, 2093.0, 2637.0], 0.06, 0.5))


## Speed Platform landed: a rising sweep 400 -> 1250 Hz under a noise
## whoosh — the whoosh is what sets it apart from the Width Boost.
func play_speed() -> void:
	_log(CUE_SPEED)
	_play(_tone("speed-sweep", 400.0, 1250.0, 0.18, 0.45))
	_play(_noise("speed-whoosh", 0.18, 0.35, 0.02, 0.4))


## Slow Motion activated: a descending swell 700 -> 280 Hz (with a
## quiet octave above) — falling pitch reads as "slowing down".
func play_slow_mo() -> void:
	_log(CUE_SLOW_MO)
	_play(_tone("slowmo", 700.0, 280.0, 0.40, 0.45))
	_play(_tone("slowmo-hi", 1400.0, 560.0, 0.40, 0.15))


## Width Boost activated: a rising "inflate" 300 -> 720 Hz, no noise
## layer — the opposite shape to Slow Motion and no whoosh, so it
## cannot be confused with the Speed Platform sound.
func play_width_boost() -> void:
	_log(CUE_WIDTH_BOOST)
	_play(_tone("width", 300.0, 720.0, 0.22, 0.5))


## An overhang fragment falls away: a descending whistle 900 -> 300 Hz
## with a soft rustle underneath.
func play_fall() -> void:
	_log(CUE_FALL)
	_play(_tone("fall", 900.0, 300.0, 0.45, 0.35))
	_play(_noise("fall-rustle", 0.45, 0.18, 0.01, 0.3))


## Tower collapse (complete miss): a noise crash plus a low boom
## falling 170 -> 32 Hz — the longest and loudest cue in the game.
func play_collapse() -> void:
	_log(CUE_COLLAPSE)
	_play(_noise("collapse-noise", 1.1, 0.9, 0.02, 0.6))
	_play(_tone("collapse-low", 170.0, 32.0, 1.0, 0.9))


## New personal best: a five-note ascending fanfare (C E G C' E')
## followed by a held four-note chord — the only cue with a chord.
func play_fanfare() -> void:
	_log(CUE_FANFARE)
	_play(_sequence("fanfare", [523.25, 659.25, 783.99, 1046.5, 1318.5, [523.25, 659.25, 783.99, 1046.5]], 0.12, 0.5))


# ------------------------------------------------------------- synthesis

## The looping music track (see the header comment). Generated once
## and cached; ~14.5 s at 132 BPM, 8 bars of 4 beats.
func _music_stream() -> AudioStreamWAV:
	if _cache.has("music"):
		return _cache["music"]
	var bpm: float = GameConfig.AUDIO_MUSIC_BPM
	var beat: float = 60.0 / bpm
	var eighth: float = beat * 0.5
	var total: float = float(GameConfig.AUDIO_MUSIC_BARS) * 4.0 * beat
	var n: int = int(GameConfig.AUDIO_MIX_RATE * total)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261211
	var mel_phase := 0.0
	var bass_phase := 0.0
	var kick_phase := 0.0
	var kick_age := 999.0
	var hat_last := 0.0
	var hat_age := 999.0
	var prev_slot := -1
	var prev_beat := -1
	var fade_n: int = int(GameConfig.AUDIO_MIX_RATE * GameConfig.AUDIO_LOOP_FADE_S)
	for i in n:
		var t: float = float(i) / GameConfig.AUDIO_MIX_RATE
		# Melody: one note per eighth slot, exponential decay inside
		# the slot, sine + 3rd harmonic for a mellow square-ish voice.
		var slot: int = int(t / eighth)
		var slot_t: float = t - float(slot) * eighth
		if slot != prev_slot:
			prev_slot = slot
			hat_age = 0.0 if slot % 2 == 1 else 999.0
		var midi: int = int(MUSIC_MELODY[slot % MUSIC_MELODY.size()])
		var mel_freq: float = _midi_freq(midi)
		mel_phase += TAU * mel_freq / GameConfig.AUDIO_MIX_RATE
		var mel_env: float = exp(-3.0 * slot_t / eighth)
		var mel: float = (sin(mel_phase) + 0.25 * sin(mel_phase * 3.0)) * mel_env * 0.26
		# Bass: quarter-note grid, root on beats 1 and 3, fifth on 2
		# and 4, sine with a gentle decay.
		var beat_idx: int = int(t / beat)
		var beat_t: float = t - float(beat_idx) * beat
		if beat_idx != prev_beat:
			prev_beat = beat_idx
			var beat_in_bar: int = beat_idx % 4
			if beat_in_bar == 0 or beat_in_bar == 2:
				kick_phase = 0.0
				kick_age = 0.0
		var bar: int = beat_idx / 4
		var root: int = int(MUSIC_BASS_ROOTS[bar % MUSIC_BASS_ROOTS.size()])
		var bass_midi: int = root + (7 if (beat_idx % 4) == 1 or (beat_idx % 4) == 3 else 0)
		var bass_freq: float = _midi_freq(bass_midi)
		bass_phase += TAU * bass_freq / GameConfig.AUDIO_MIX_RATE
		var bass_env: float = exp(-2.0 * beat_t / beat)
		var bass: float = sin(bass_phase) * bass_env * 0.28
		# Kick: sine falling 150 -> 45 Hz over 0.12 s, fast decay.
		var kick := 0.0
		if kick_age < 0.14:
			kick_age += 1.0 / GameConfig.AUDIO_MIX_RATE
			var kf: float = lerpf(150.0, 45.0, clampf(kick_age / 0.12, 0.0, 1.0))
			kick_phase += TAU * kf / GameConfig.AUDIO_MIX_RATE
			kick = sin(kick_phase) * exp(-25.0 * kick_age) * 0.42
		# Hat: smoothed noise burst on off-beat eighths.
		var hat := 0.0
		if hat_age < 0.05:
			hat_age += 1.0 / GameConfig.AUDIO_MIX_RATE
			var w: float = rng.randf_range(-1.0, 1.0)
			hat_last = lerpf(hat_last, w, 0.3)
			hat = hat_last * exp(-50.0 * hat_age) * 0.10
		# Edge fades so the loop point is seamless. The whole mix is
		# scaled by 0.85 so the four voices together never clip.
		var edge: float = minf(float(i), float(n - i)) / float(maxi(fade_n, 1))
		edge = clampf(edge, 0.0, 1.0)
		var s: float = (mel + bass + kick + hat) * edge * 0.85
		var v: int = int(clampf(s, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = GameConfig.AUDIO_MIX_RATE
	stream.stereo = false
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = n
	stream.data = data
	_cache["music"] = stream
	return stream


static func _midi_freq(midi: int) -> float:
	return 440.0 * pow(2.0, float(midi - 69) / 12.0)


## A single swept tone with an exponential decay envelope.
func _tone(key: String, f0: float, f1: float, dur: float, vol: float = 0.5) -> AudioStreamWAV:
	if _cache.has(key):
		return _cache[key]
	var n: int = int(GameConfig.AUDIO_MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var frac: float = float(i) / float(maxi(n - 1, 1))
		var freq: float = lerpf(f0, f1, frac)
		phase += TAU * freq / GameConfig.AUDIO_MIX_RATE
		var env: float = exp(-4.0 * frac)
		var s: float = sin(phase) * env * vol
		var v: int = int(clampf(s, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var stream := _make_stream(data)
	_cache[key] = stream
	return stream


## A sequence of notes (each entry a single frequency) or chords (an
## entry that is an Array of frequencies, played simultaneously).
## Each segment lasts note_dur; the last segment lasts 4x note_dur so
## a final chord rings out.
func _sequence(key: String, segments: Array, note_dur: float, vol: float = 0.4) -> AudioStreamWAV:
	if _cache.has(key):
		return _cache[key]
	var seg_durs: Array[float] = []
	for si in segments.size():
		seg_durs.append(note_dur * (4.0 if si == segments.size() - 1 else 1.0))
	var total_dur: float = 0.0
	for d in seg_durs:
		total_dur += d
	var total: int = int(GameConfig.AUDIO_MIX_RATE * total_dur)
	var data := PackedByteArray()
	data.resize(total * 2)
	var pos := 0
	for si in segments.size():
		var seg: Variant = segments[si]
		var freqs: Array = seg if seg is Array else [seg]
		var count: int = int(GameConfig.AUDIO_MIX_RATE * seg_durs[si])
		var phases: Array[float] = []
		for fi in freqs.size():
			phases.append(0.0)
		for i in count:
			var frac: float = float(i) / float(maxi(count - 1, 1))
			var env: float = exp(-3.0 * frac)
			var s := 0.0
			for fi in freqs.size():
				phases[fi] += TAU * float(freqs[fi]) / GameConfig.AUDIO_MIX_RATE
				s += sin(phases[fi])
			s = s / float(freqs.size()) * env * vol
			var v: int = int(clampf(s, -1.0, 1.0) * 32767.0)
			data.encode_s16((pos + i) * 2, v)
		pos += count
	var stream := _make_stream(data)
	_cache[key] = stream
	return stream


## Smoothed noise burst with an attack/decay envelope. The seed is
## fixed per key, so the same cue always sounds the same.
func _noise(key: String, dur: float, vol: float, attack: float, decay: float) -> AudioStreamWAV:
	if _cache.has(key):
		return _cache[key]
	var n: int = int(GameConfig.AUDIO_MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var last := 0.0
	for i in n:
		var t: float = float(i) / GameConfig.AUDIO_MIX_RATE
		var frac: float = float(i) / float(maxi(n - 1, 1))
		var env: float = clampf(t / maxf(attack, 0.01), 0.0, 1.0) * exp(-decay * frac * 4.0)
		var w: float = rng.randf_range(-1.0, 1.0)
		last = lerpf(last, w, 0.25)
		var s: float = last * env * vol
		var v: int = int(clampf(s, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var stream := _make_stream(data)
	_cache[key] = stream
	return stream


func _make_stream(data: PackedByteArray) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = GameConfig.AUDIO_MIX_RATE
	stream.stereo = false
	stream.data = data
	return stream
