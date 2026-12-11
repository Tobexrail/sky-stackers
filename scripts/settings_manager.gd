class_name SettingsManager
extends RefCounted

## Stage 5 settings: separate music and SFX volumes (0-100) plus
## separate mute toggles, persisted in user:// (survives refresh).
##
## Stage 6: AudioManager.apply_settings() maps these values onto the
## real audio buses (effective_*_volume() is 0 when muted).
##
## Pure logic: every rule is directly unit-testable headlessly.

var music_volume: int = GameConfig.SETTINGS_MUSIC_DEFAULT
var sfx_volume: int = GameConfig.SETTINGS_SFX_DEFAULT
var music_muted: bool = false
var sfx_muted: bool = false


static func _clamp_volume(v: int) -> int:
	return clampi(v, GameConfig.SETTINGS_VOLUME_MIN, GameConfig.SETTINGS_VOLUME_MAX)


func set_music_volume(v: int) -> void:
	music_volume = _clamp_volume(v)


func set_sfx_volume(v: int) -> void:
	sfx_volume = _clamp_volume(v)


## Effective volume actually heard (Stage 6): 0 when muted.
func effective_music_volume() -> int:
	return 0 if music_muted else music_volume


func effective_sfx_volume() -> int:
	return 0 if sfx_muted else sfx_volume


func to_dict() -> Dictionary:
	return {
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,
		"music_muted": music_muted,
		"sfx_muted": sfx_muted,
	}


func from_dict(d: Dictionary) -> void:
	music_volume = _clamp_volume(int(d.get("music_volume", GameConfig.SETTINGS_MUSIC_DEFAULT)))
	sfx_volume = _clamp_volume(int(d.get("sfx_volume", GameConfig.SETTINGS_SFX_DEFAULT)))
	music_muted = bool(d.get("music_muted", false))
	sfx_muted = bool(d.get("sfx_muted", false))


static func load_settings() -> SettingsManager:
	var s := SettingsManager.new()
	if not FileAccess.file_exists(GameConfig.SETTINGS_PATH):
		return s
	var f := FileAccess.open(GameConfig.SETTINGS_PATH, FileAccess.READ)
	if f == null:
		return s
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		s.from_dict(parsed)
	return s


func save() -> void:
	var f := FileAccess.open(GameConfig.SETTINGS_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(to_dict()))
