## RCV-36. Exercise the existing tone window without writing the test's WAV preview.
extends "res://tests/test_rcv_nitro_audio.gd"


func _initialize() -> void:
	var single := NitroVoice.new()
	var blocks := NitroVoice.new()
	for voice in [single, blocks]:
		voice.observe(_telemetry(6000.0), {"throttle": 0.25}, false, true)
	var short_pcm := single.render(12000)
	var whole_pcm := _append_blocks(blocks, PackedVector2Array(), 12000)
	var short_window := _mono(short_pcm).slice(3000, 11000)
	var whole_window := _mono(whole_pcm).slice(3000, 11000)
	var sizes := [short_pcm.size(), short_window.size(), whole_pcm.size(), whole_window.size()]
	var prefix_equal := var_to_bytes(short_pcm) == var_to_bytes(whole_pcm.slice(0, short_pcm.size()))
	var tone_ok := _tone_power(whole_window, 100.0) > 1.5 * _tone_power(whole_window, 50.0)
	print("NITRO_WINDOWS ", JSON.stringify([sizes, prefix_equal, tone_ok]))
	quit(0 if sizes == [4096, 1096, 12000, 8000] and prefix_equal and tone_ok and _all_finite_and_bounded(whole_pcm) else 1)
