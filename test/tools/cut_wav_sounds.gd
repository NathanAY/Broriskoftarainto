# Cuts a recording that holds several one-shot sounds into one WAV per sound,
# splitting wherever the signal stays quiet for a while. Reads 16-bit PCM WAV.
#   godot --headless --path . -s res://test/tools/cut_wav_sounds.gd -- <in.wav> <out_dir> <prefix> [threshold] [min_gap_s]
# Without an out_dir it only prints the segments it found.
extends SceneTree

const WINDOW_S := 0.01
const PAD_S := 0.02
const FADE_S := 0.005


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var f := FileAccess.open(args[0], FileAccess.READ)
	var data := f.get_buffer(f.get_length())
	var channels := 2
	var rate := 48000
	var pcm := PackedByteArray()
	var pos := 12
	while pos + 8 <= data.size():
		var id := data.slice(pos, pos + 4).get_string_from_ascii()
		var size := data.decode_u32(pos + 4)
		if id == "fmt ":
			channels = data.decode_u16(pos + 10)
			rate = data.decode_u32(pos + 12)
		elif id == "data":
			pcm = data.slice(pos + 8, pos + 8 + size)
		pos += 8 + size + (size & 1)
	var frames := pcm.size() / (2 * channels)
	var threshold := float(args[3]) if args.size() > 3 else 0.02
	var min_gap := float(args[4]) if args.size() > 4 else 0.15
	var win := int(WINDOW_S * rate)
	var segments: Array[Vector2i] = []
	var start := -1
	var last_loud := -1
	for w in range(0, frames, win):
		var peak := 0.0
		for i in range(w, mini(w + win, frames)):
			for c in channels:
				peak = maxf(peak, absf(pcm.decode_s16((i * channels + c) * 2) / 32768.0))
		if peak > threshold:
			if start < 0:
				start = w
			last_loud = w + win
		elif start >= 0 and (w - last_loud) > min_gap * rate:
			segments.append(Vector2i(start, last_loud))
			start = -1
	if start >= 0:
		segments.append(Vector2i(start, last_loud))
	print("%d frames, %d Hz, %d ch, %d segments" % [frames, rate, channels, segments.size()])
	for s in segments:
		print("  %.3f - %.3f s (%.3f long)" % [float(s.x) / rate, float(s.y) / rate, float(s.y - s.x) / rate])
	if args.size() > 2:
		var n := 1
		for s in segments:
			var a := maxi(0, s.x - int(PAD_S * rate))
			var b := mini(frames, s.y + int(PAD_S * rate))
			_write("%s/%s_%02d.wav" % [args[1], args[2], n], pcm, a, b, channels, rate)
			n += 1
	quit()


func _write(path: String, pcm: PackedByteArray, a: int, b: int, channels: int, rate: int) -> void:
	var out := pcm.slice(a * channels * 2, b * channels * 2)
	var fade := int(FADE_S * rate)
	var count := b - a
	for i in range(count):
		var g := minf(1.0, minf(float(i) / fade, float(count - 1 - i) / fade))
		if g < 1.0:
			for c in channels:
				var o := (i * channels + c) * 2
				out.encode_s16(o, int(out.decode_s16(o) * g))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + out.size())
	f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16)
	f.store_16(1)
	f.store_16(channels)
	f.store_32(rate)
	f.store_32(rate * channels * 2)
	f.store_16(channels * 2)
	f.store_16(16)
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(out.size())
	f.store_buffer(out)
