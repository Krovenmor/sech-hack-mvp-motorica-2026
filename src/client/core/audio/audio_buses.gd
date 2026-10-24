class_name AudioBuses
extends RefCounted
## Шины звука: музыка (с фильтром для Ожидания), голоса подсказок, эффекты.

const MUSIC := &"Music"
const VOICE := &"Voice"
const SFX := &"Sfx"
## Ожидание: музыка тише и глуше (ГДД 15.5).
const MUFFLED_DB := -9.0
const MUFFLED_CUTOFF_HZ := 900.0


static func ensure() -> void:
	for bus_name: StringName in [MUSIC, VOICE, SFX]:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		var index := AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, &"Master")
		if bus_name == MUSIC:
			var lowpass := AudioEffectLowPassFilter.new()
			lowpass.cutoff_hz = MUFFLED_CUTOFF_HZ
			AudioServer.add_bus_effect(index, lowpass)
			AudioServer.set_bus_effect_enabled(index, 0, false)


static func set_music_muffled(muffled: bool) -> void:
	ensure()
	var index := AudioServer.get_bus_index(MUSIC)
	AudioServer.set_bus_effect_enabled(index, 0, muffled)
	AudioServer.set_bus_volume_db(index, MUFFLED_DB if muffled else 0.0)
