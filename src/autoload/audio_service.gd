extends Node
## Audio playback (autoload "AudioService"): creates the Music and SFX buses, plays pooled
## SFX with pitch variation, and crossfades music. Files live under res://assets/audio/.
## The SFX files are synthesized by tools/audio/gen_sfx.py (`make assets`).
## Missing files never error: SFX fall back to a tiny generated blip (or silence when
## placeholder_sfx_enabled is false) and missing music is silent.
##
## Some SFX are played automatically from Events (do NOT also play these yourself):
##   coin_collected -> &"coin", extra_life_gained -> &"one_up",
##   checkpoint_reached -> &"checkpoint", time_running_out -> &"time_warning",
##   game_paused(true) -> &"pause" + Music bus ducked (restored on false),
##   player_damaged -> &"hurt" (one sound: hit + shrinking tail),
##   player_died -> music stops + &"die" sting + &"jingle_death",
##   level_completed -> &"jingle_level_complete",
##   game_over -> &"jingle_game_over" (after jingle_death finishes, if it is playing).
## UI: a UiSounds child auto-connects every button's `pressed` to ui_accept (dropped when
## the screen already played a ui_* sound, see play_ui_auto) and gives focus sounds to
## controls outside UiKit roots.
##
## Web: browsers start the AudioContext suspended until the first user gesture. Godot's
## web audio driver resumes it on the first input event, and anything requested before
## that (the title music) simply starts playing then. Nothing here may block that.

const BUS_MASTER: StringName = &"Master"
const BUS_MUSIC: StringName = &"Music"
const BUS_SFX: StringName = &"SFX"

const SFX_DIR: String = "res://assets/audio/sfx/"
const MUSIC_DIR: String = "res://assets/audio/music/"

## SFX id -> file. Ids are part of the contract; file names may change freely.
const SFX_PATHS: Dictionary = {
	&"jump": SFX_DIR + "jump.ogg",
	&"jump_big": SFX_DIR + "jump_big.ogg",
	&"double_jump": SFX_DIR + "double_jump.ogg",
	&"land": SFX_DIR + "land.ogg",
	&"skid": SFX_DIR + "skid.ogg",
	&"coin": SFX_DIR + "coin.ogg",
	&"one_up": SFX_DIR + "one_up.ogg",
	&"stomp": SFX_DIR + "stomp.ogg",
	&"kick": SFX_DIR + "kick.ogg",
	&"bump": SFX_DIR + "bump.ogg",
	&"brick_break": SFX_DIR + "brick_break.ogg",
	&"power_seed_appear": SFX_DIR + "power_seed_appear.ogg",
	&"power_up": SFX_DIR + "power_up.ogg",
	&"power_down": SFX_DIR + "power_down.ogg",
	&"throw": SFX_DIR + "throw.ogg",
	&"enemy_hit": SFX_DIR + "enemy_hit.ogg",
	&"spring": SFX_DIR + "spring.ogg",
	&"checkpoint": SFX_DIR + "checkpoint.ogg",
	&"flag": SFX_DIR + "flag.ogg",
	&"tally": SFX_DIR + "tally.ogg",
	&"time_warning": SFX_DIR + "time_warning.ogg",
	&"pause": SFX_DIR + "pause.ogg",
	&"ui_move": SFX_DIR + "ui_move.ogg",
	&"ui_accept": SFX_DIR + "ui_accept.ogg",
	&"ui_back": SFX_DIR + "ui_back.ogg",
	&"hurt": SFX_DIR + "hurt.ogg",
	&"die": SFX_DIR + "die.ogg",
	&"countdown": SFX_DIR + "countdown.ogg",
	&"countdown_go": SFX_DIR + "countdown_go.ogg",
	&"shell_bounce": SFX_DIR + "shell_bounce.ogg",
}

## Music id -> file. Level tracks loop; jingle_* play once.
const MUSIC_PATHS: Dictionary = {
	&"title": MUSIC_DIR + "title.ogg",
	&"level_grass": MUSIC_DIR + "level_grass.ogg",
	&"level_sky": MUSIC_DIR + "level_sky.ogg",
	&"jingle_level_complete": MUSIC_DIR + "jingle_level_complete.ogg",
	&"jingle_death": MUSIC_DIR + "jingle_death.ogg",
	&"jingle_game_over": MUSIC_DIR + "jingle_game_over.ogg",
}

## Placeholder tones: id -> Vector3(start_hz, duration_s, hz_slide_over_duration).
const PLACEHOLDER_TONES: Dictionary = {
	&"jump": Vector3(330.0, 0.12, 330.0),
	&"jump_big": Vector3(260.0, 0.14, 260.0),
	&"double_jump": Vector3(520.0, 0.12, 520.0),
	&"land": Vector3(110.0, 0.05, -40.0),
	&"skid": Vector3(160.0, 0.10, -40.0),
	&"coin": Vector3(988.0, 0.10, 330.0),
	&"one_up": Vector3(660.0, 0.30, 660.0),
	&"stomp": Vector3(220.0, 0.08, -120.0),
	&"kick": Vector3(180.0, 0.07, 120.0),
	&"bump": Vector3(140.0, 0.08, -60.0),
	&"brick_break": Vector3(90.0, 0.15, -60.0),
	&"power_seed_appear": Vector3(440.0, 0.25, 440.0),
	&"power_up": Vector3(392.0, 0.35, 600.0),
	&"power_down": Vector3(500.0, 0.35, -380.0),
	&"throw": Vector3(700.0, 0.06, -300.0),
	&"enemy_hit": Vector3(300.0, 0.10, -200.0),
	&"spring": Vector3(200.0, 0.20, 500.0),
	&"checkpoint": Vector3(523.0, 0.20, 262.0),
	&"flag": Vector3(262.0, 0.40, 523.0),
	&"tally": Vector3(1200.0, 0.03, 0.0),
	&"time_warning": Vector3(880.0, 0.25, 0.0),
	&"pause": Vector3(600.0, 0.08, 0.0),
	&"ui_move": Vector3(700.0, 0.03, 0.0),
	&"ui_accept": Vector3(800.0, 0.06, 200.0),
	&"ui_back": Vector3(500.0, 0.06, -150.0),
	&"hurt": Vector3(700.0, 0.18, -500.0),
	&"die": Vector3(520.0, 0.35, -400.0),
	&"countdown": Vector3(880.0, 0.12, 0.0),
	&"countdown_go": Vector3(1760.0, 0.25, 0.0),
	&"shell_bounce": Vector3(260.0, 0.08, -80.0),
}

const SFX_POOL_SIZE: int = 12
const DEFAULT_PITCH_VARIATION: float = 0.06
const SILENT_DB: float = -60.0
const PLACEHOLDER_MIX_RATE: int = 22050
## An automatic UI sound is dropped if any ui_* sound played within this window.
const UI_AUTO_WINDOW_MS: int = 120
## Volume offset for the automatic UI sounds (matches the screens' own calls).
const UI_AUTO_DB: float = -2.0
## Music bus duck while the game is paused (dB) and its fade time (s).
const PAUSE_DUCK_DB: float = -10.0
const PAUSE_DUCK_TIME: float = 0.25
## Longest wait for jingle_death to finish before jingle_game_over starts (s).
const MAX_JINGLE_WAIT: float = 1.5

## When true, SFX without a file use a generated blip instead of silence.
var placeholder_sfx_enabled: bool = true
## Id of the music currently playing (or requested but missing), &"" if none.
var current_music_id: StringName = &""
## Current Music bus duck in dB (pause); added on top of the music volume setting.
var music_duck_db: float = 0.0

var _sfx_players: Array[AudioStreamPlayer] = []
var _next_sfx_index: int = 0
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _active_music: AudioStreamPlayer
var _jingle: AudioStreamPlayer
var _music_preview: AudioStreamPlayer
var _music_tween: Tween
var _duck_tween: Tween
var _jingle_id: StringName = &""
var _stream_cache: Dictionary[String, AudioStream] = {}
var _missing_paths: Dictionary[String, bool] = {}
var _placeholder_cache: Dictionary[StringName, AudioStream] = {}
## id -> process frame it last started on (the same SFX never stacks within one frame).
var _sfx_frame: Dictionary[StringName, int] = {}
var _last_ui_ms: int = -100000


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_buses()
	for i: int in SFX_POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.name = "Sfx%d" % i
		player.bus = BUS_SFX
		add_child(player)
		_sfx_players.append(player)
	_music_a = _make_music_player("MusicA")
	_music_b = _make_music_player("MusicB")
	_jingle = _make_music_player("Jingle")
	_music_preview = _make_music_player("MusicPreview")
	_active_music = _music_a
	var ui_sounds := UiSounds.new()
	ui_sounds.name = "UiSounds"
	add_child(ui_sounds)
	Events.coin_collected.connect(_on_coin_collected)
	Events.extra_life_gained.connect(play_sfx.bind(&"one_up", 0.0, 0.0))
	Events.checkpoint_reached.connect(_on_checkpoint_reached)
	Events.time_running_out.connect(play_sfx.bind(&"time_warning", 0.0, 0.0))
	Events.game_paused.connect(_on_game_paused)
	Events.player_damaged.connect(play_sfx.bind(&"hurt", 0.03, 0.0))
	Events.player_died.connect(_on_player_died)
	Events.level_completed.connect(_on_level_completed)
	Events.game_over.connect(_on_game_over)


## Creates the Music and SFX buses (sending to Master) if they do not exist. Idempotent.
## Fallback only: the buses ship in res://default_bus_layout.tres. Runtime-created buses are
## silent on the Web export (sample playback mirrors the static layout), see test_audio_buses.
func ensure_buses() -> void:
	for bus_name: StringName in [BUS_MUSIC, BUS_SFX]:
		if AudioServer.get_bus_index(bus_name) != -1:
			continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, BUS_MASTER)


## Sets a bus volume from a linear 0..1 value (0 mutes the bus).
func set_bus_volume_linear(bus_name: StringName, linear: float) -> void:
	ensure_buses()
	var index := AudioServer.get_bus_index(bus_name)
	if index == -1:
		return
	var value := clampf(linear, 0.0, 1.0)
	var duck := music_duck_db if bus_name == BUS_MUSIC else 0.0
	AudioServer.set_bus_mute(index, value <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value, 0.0001)) + duck)


## Plays a one-shot SFX. pitch_variation is the +/- random pitch range (0 = none).
func play_sfx(
	id: StringName, pitch_variation: float = DEFAULT_PITCH_VARIATION, volume_db: float = 0.0
) -> void:
	var stream := _get_sfx_stream(id)
	if stream == null:
		return
	var frame := Engine.get_process_frames()
	if _sfx_frame.get(id, -1) == frame:
		return
	_sfx_frame[id] = frame
	if String(id).begins_with("ui_"):
		_last_ui_ms = Time.get_ticks_msec()
	var player := _next_sfx_player()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = maxf(0.05, 1.0 + randf_range(-pitch_variation, pitch_variation))
	player.play()


## Plays an automatic UI sound (UiSounds) unless a screen played a ui_* sound itself
## within UI_AUTO_WINDOW_MS. Returns true if it played.
func play_ui_auto(id: StringName) -> bool:
	if Time.get_ticks_msec() - _last_ui_ms < UI_AUTO_WINDOW_MS:
		return false
	play_sfx(id, 0.0, UI_AUTO_DB)
	return true


## True if `id` has a real (non-placeholder) audio file.
func has_sfx_file(id: StringName) -> bool:
	return _load_stream(_lookup(SFX_PATHS, id)) != null


## Crossfades to a looping music track. Re-requesting the current track does nothing.
func play_music(id: StringName, fade_time: float = 0.8) -> void:
	if id == current_music_id and _active_music.playing:
		return
	current_music_id = id
	_jingle.stop()
	var stream := _load_stream(_lookup(MUSIC_PATHS, id))
	if stream == null:
		stop_music(fade_time)
		current_music_id = id
		return
	_set_loop(stream, true)
	var outgoing := _active_music
	var incoming := _music_b if _active_music == _music_a else _music_a
	_active_music = incoming
	incoming.stream = stream
	incoming.volume_db = SILENT_DB if fade_time > 0.0 else 0.0
	incoming.play()
	_kill_music_tween()
	if fade_time <= 0.0:
		outgoing.stop()
		return
	_music_tween = create_tween().set_parallel(true).set_ignore_time_scale(true)
	_music_tween.tween_property(incoming, "volume_db", 0.0, fade_time)
	if outgoing.playing:
		_music_tween.tween_property(outgoing, "volume_db", SILENT_DB, fade_time)
	_music_tween.chain().tween_callback(outgoing.stop)


## Fades out and stops the current music.
func stop_music(fade_time: float = 0.5) -> void:
	current_music_id = &""
	_kill_music_tween()
	var players: Array[AudioStreamPlayer] = [_music_a, _music_b]
	if fade_time <= 0.0:
		for player: AudioStreamPlayer in players:
			player.stop()
		return
	_music_tween = create_tween().set_parallel(true).set_ignore_time_scale(true)
	var any_playing := false
	for player: AudioStreamPlayer in players:
		if player.playing:
			any_playing = true
			_music_tween.tween_property(player, "volume_db", SILENT_DB, fade_time)
	if not any_playing:
		_music_tween.kill()
		return
	_music_tween.chain().tween_callback(_stop_music_players)


## Stops music and plays a one-shot jingle on the Music bus.
func play_jingle(id: StringName) -> void:
	stop_music(0.15)
	var stream := _load_stream(_lookup(MUSIC_PATHS, id))
	if stream == null:
		return
	_set_loop(stream, false)
	_jingle_id = id
	_jingle.stream = stream
	_jingle.volume_db = 0.0
	_jingle.play()


## Audible feedback for the Music volume slider. Live music already reflects the new
## volume, so this only plays a short blip on the Music bus when nothing is playing.
func preview_music_volume() -> void:
	if is_music_playing() or _jingle.playing:
		return
	var stream := _get_sfx_stream(&"ui_accept")
	if stream == null:
		return
	_music_preview.stream = stream
	_music_preview.volume_db = 0.0
	_music_preview.play()


func is_music_playing() -> bool:
	return _music_a.playing or _music_b.playing


func _make_music_player(player_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = BUS_MUSIC
	add_child(player)
	return player


func _next_sfx_player() -> AudioStreamPlayer:
	for i: int in _sfx_players.size():
		var index := (_next_sfx_index + i) % _sfx_players.size()
		if not _sfx_players[index].playing:
			_next_sfx_index = (index + 1) % _sfx_players.size()
			return _sfx_players[index]
	var oldest := _sfx_players[_next_sfx_index]
	_next_sfx_index = (_next_sfx_index + 1) % _sfx_players.size()
	return oldest


func _get_sfx_stream(id: StringName) -> AudioStream:
	var stream := _load_stream(_lookup(SFX_PATHS, id))
	if stream != null or not placeholder_sfx_enabled:
		return stream
	if _placeholder_cache.has(id):
		return _placeholder_cache[id]
	var tone: Variant = PLACEHOLDER_TONES.get(id, null)
	if not (tone is Vector3):
		return null
	var spec: Vector3 = tone
	var generated := _make_tone(spec.x, spec.y, spec.z)
	_placeholder_cache[id] = generated
	return generated


func _lookup(table: Dictionary, id: StringName) -> String:
	var value: Variant = table.get(id, "")
	if value is String:
		var path: String = value
		return path
	return ""


func _load_stream(path: String) -> AudioStream:
	if path.is_empty() or _missing_paths.has(path):
		return null
	if _stream_cache.has(path):
		return _stream_cache[path]
	if not ResourceLoader.exists(path):
		_missing_paths[path] = true
		return null
	var stream := load(path) as AudioStream
	if stream == null:
		_missing_paths[path] = true
		return null
	_stream_cache[path] = stream
	return stream


func _set_loop(stream: AudioStream, enabled: bool) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = enabled
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = enabled
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if enabled else AudioStreamWAV.LOOP_DISABLED


## Square-wave blip with a linear pitch slide and decay envelope (8-bit mono PCM).
func _make_tone(start_hz: float, duration: float, slide_hz: float) -> AudioStreamWAV:
	var count := maxi(1, int(PLACEHOLDER_MIX_RATE * duration))
	var data := PackedByteArray()
	data.resize(count)
	var phase := 0.0
	for i: int in count:
		var progress := float(i) / float(count)
		var freq := maxf(20.0, start_hz + slide_hz * progress)
		phase = fmod(phase + freq / PLACEHOLDER_MIX_RATE, 1.0)
		var envelope := (1.0 - progress) * (1.0 - progress)
		var sample := (0.22 if phase < 0.5 else -0.22) * envelope
		data[i] = roundi(sample * 127.0) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = PLACEHOLDER_MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


func _kill_music_tween() -> void:
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = null


func _stop_music_players() -> void:
	_music_a.stop()
	_music_b.stop()


func _on_coin_collected(_world_position: Vector2) -> void:
	play_sfx(&"coin", 0.03)


func _on_checkpoint_reached(_world_position: Vector2) -> void:
	play_sfx(&"checkpoint", 0.0)


func _on_game_paused(paused: bool) -> void:
	if paused:
		play_sfx(&"pause", 0.0)
	_tween_music_duck(PAUSE_DUCK_DB if paused else 0.0)


## Ducks the Music bus by db (0 = none) on top of Settings.music_volume, smoothly.
func _tween_music_duck(db: float) -> void:
	if _duck_tween != null:
		_duck_tween.kill()
	_duck_tween = create_tween().set_ignore_time_scale(true)
	_duck_tween.tween_method(_set_music_duck, music_duck_db, db, PAUSE_DUCK_TIME)


func _set_music_duck(db: float) -> void:
	music_duck_db = db
	set_bus_volume_linear(BUS_MUSIC, Settings.music_volume)


## Game over after a death: let jingle_death finish its last note before the game-over
## jingle starts (the Level changes scene ~1.6 s after the death jingle began).
func _on_game_over() -> void:
	if _jingle.playing and _jingle_id == &"jingle_death":
		var left := _jingle.stream.get_length() - _jingle.get_playback_position()
		if left > 0.0 and left < MAX_JINGLE_WAIT:
			await get_tree().create_timer(left, true, false, true).timeout
	play_jingle(&"jingle_game_over")


func _on_player_died() -> void:
	play_jingle(&"jingle_death")
	play_sfx(&"die", 0.0, -2.0)


func _on_level_completed(_result: LevelResult) -> void:
	play_jingle(&"jingle_level_complete")
