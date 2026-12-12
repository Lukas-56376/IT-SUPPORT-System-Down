extends Node
## Central audio playback: pooled one-shot SFX players, background music and
## a looping server-room ambience. Volumes follow SettingsManager.

const SFX := {
	"keyboard": preload("res://assets/audio/sfx_keyboard.wav"),
	"click": preload("res://assets/audio/sfx_click.wav"),
	"boot": preload("res://assets/audio/sfx_boot.wav"),
	"notify": preload("res://assets/audio/sfx_notify.wav"),
	"ticket": preload("res://assets/audio/sfx_ticket.wav"),
	"alarm": preload("res://assets/audio/sfx_alarm.wav"),
	"door": preload("res://assets/audio/sfx_door.wav"),
	"step": preload("res://assets/audio/sfx_step.wav"),
	"step2": preload("res://assets/audio/sfx_step2.wav"),
	"printer": preload("res://assets/audio/sfx_printer.wav"),
	"error": preload("res://assets/audio/sfx_error.wav"),
	"phone": preload("res://assets/audio/sfx_phone.wav"),
	"levelup": preload("res://assets/audio/sfx_levelup.wav"),
	"coin": preload("res://assets/audio/sfx_coin.wav"),
	"pickup": preload("res://assets/audio/sfx_pickup.wav"),
	"success": preload("res://assets/audio/sfx_success.wav"),
}
const MUSIC := preload("res://assets/audio/music_office.ogg")
const HUM := preload("res://assets/audio/amb_server_hum.wav")
const POOL_SIZE := 10

var _pool: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _last_played := {}
var _ambience_target := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_music = AudioStreamPlayer.new()
	var music_stream: AudioStreamOggVorbis = MUSIC.duplicate()
	music_stream.loop = true
	_music.stream = music_stream
	add_child(_music)
	_ambience = AudioStreamPlayer.new()
	var hum_stream: AudioStreamWAV = HUM.duplicate()
	hum_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	hum_stream.loop_end = hum_stream.data.size() / 2
	_ambience.stream = hum_stream
	_ambience.volume_db = -80.0
	add_child(_ambience)
	SettingsManager.settings_changed.connect(_apply_volumes)
	_apply_volumes()


func _process(delta: float) -> void:
	if not _ambience.playing:
		return
	var target_db := linear_to_db(maxf(_ambience_target * SettingsManager.sfx_volume * SettingsManager.master_volume, 0.0001))
	_ambience.volume_db = move_toward(_ambience.volume_db, target_db, delta * 30.0)


func play(sfx_name: String, volume_db := 0.0, pitch := 1.0) -> void:
	if not SFX.has(sfx_name):
		push_warning("Unknown SFX: %s" % sfx_name)
		return
	var now := Time.get_ticks_msec()
	if _last_played.get(sfx_name, -1000) > now - 40:
		return
	_last_played[sfx_name] = now
	for p in _pool:
		if not p.playing:
			p.stream = SFX[sfx_name]
			p.pitch_scale = pitch
			p.volume_db = volume_db + linear_to_db(maxf(SettingsManager.sfx_volume * SettingsManager.master_volume, 0.0001))
			p.play()
			return


func play_music() -> void:
	if not _music.playing:
		_music.play()


func stop_music() -> void:
	_music.stop()


func set_ambience(level: float) -> void:
	_ambience_target = clampf(level, 0.0, 1.0)
	if level > 0.0 and not _ambience.playing:
		_ambience.play()


func _apply_volumes() -> void:
	_music.volume_db = linear_to_db(maxf(SettingsManager.music_volume * SettingsManager.master_volume, 0.0001)) - 6.0
