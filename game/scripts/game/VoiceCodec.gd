extends RefCounted
class_name VoiceCodec

# Pure-GDScript 16 kHz mono IMA-ADPCM (4-bit) voice codec and binary packet framing.
# Packet layout (9-byte header + 4-bit ADPCM payload; ~329 bytes per 40ms frame = ~8.2 KB/s):
#   [0]     uint8   magic = 0x56 ('V')
#   [1..2]  uint16  peer_id (LE, stamped authoritatively by relay / LAN host)
#   [3..4]  uint16  seq (LE, wrapping sequence number)
#   [5]     uint8   flags (bit 0: 2D lobby/post-game, bit 1: end-of-speech, bit 2: team-only)
#   [6..7]  int16   IMA-ADPCM predictor (LE, makes every packet self-contained across drops)
#   [8]     uint8   IMA-ADPCM step_index (0..88)
#   [9..]   bytes   4-bit ADPCM nibbles (2 samples/byte, low nibble first)

const VOICE_MAGIC := 0x56
const HEADER_SIZE := 9
const VOICE_SAMPLE_RATE := 16000
const FRAME_SAMPLES := 640 # 40 ms @ 16,000 Hz

const FLAG_LOBBY_2D := 1 << 0
const FLAG_END_OF_SPEECH := 1 << 1
const FLAG_TEAM_ONLY := 1 << 2

const INDEX_TABLE := [
	-1, -1, -1, -1, 2, 4, 6, 8,
	-1, -1, -1, -1, 2, 4, 6, 8,
]

const STEP_TABLE := [
	7, 8, 9, 10, 11, 12, 13, 14, 16, 17,
	19, 21, 23, 25, 28, 31, 34, 37, 41, 45,
	50, 55, 60, 66, 73, 80, 88, 97, 107, 118,
	130, 143, 157, 173, 190, 209, 230, 253, 279, 307,
	337, 371, 408, 449, 494, 544, 598, 658, 724, 796,
	876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066,
	2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358,
	5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899,
	15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767,
]


static func downsample_stereo_to_mono_16k(frames: PackedVector2Array, src_rate: float) -> PackedFloat32Array:
	var n := frames.size()
	if n <= 0:
		return PackedFloat32Array()
	var safe_src := maxf(8000.0, src_rate)
	var ratio := safe_src / float(VOICE_SAMPLE_RATE)
	var out_count := maxi(1, int(floor(float(n) / ratio)))
	var out := PackedFloat32Array()
	out.resize(out_count)
	var max_idx := n - 1
	for i in range(out_count):
		var src_pos := float(i) * ratio
		var i0 := mini(max_idx, int(floor(src_pos)))
		var i1 := mini(max_idx, i0 + 1)
		var frac := src_pos - float(i0)
		var f0 := frames[i0]
		var f1 := frames[i1]
		var m0 := (f0.x + f0.y) * 0.5
		var m1 := (f1.x + f1.y) * 0.5
		out[i] = clampf(m0 + (m1 - m0) * frac, -1.0, 1.0)
	return out


static func compute_rms(samples: PackedFloat32Array) -> float:
	var n := samples.size()
	if n <= 0:
		return 0.0
	var acc := 0.0
	for i in range(n):
		var s := samples[i]
		acc += s * s
	return clampf(sqrt(acc / float(n)), 0.0, 1.0)


static func encode_ima_adpcm(samples: PackedFloat32Array, peer_id: int, seq: int, flags: int = 0) -> PackedByteArray:
	var n := samples.size()
	if n <= 0:
		return PackedByteArray()
	var payload_bytes := (n + 1) >> 1
	var out := PackedByteArray()
	out.resize(HEADER_SIZE + payload_bytes)

	var predictor := clampi(int(round(samples[0] * 32767.0)), -32768, 32767)
	var step_index := 12 # Mid-low initial step avoids slow ramp-up on speech onset

	out[0] = VOICE_MAGIC
	out.encode_u16(1, peer_id & 0xFFFF)
	out.encode_u16(3, seq & 0xFFFF)
	out[5] = flags & 0xFF
	out.encode_s16(6, predictor)
	out[8] = step_index

	var byte_idx := HEADER_SIZE
	var low_nibble := 0
	var has_low := false

	for i in range(n):
		var sample := clampi(int(round(samples[i] * 32767.0)), -32768, 32767)
		var step: int = STEP_TABLE[step_index]
		var diff := sample - predictor
		var nibble := 0
		if diff < 0:
			nibble = 8
			diff = -diff

		var delta := step >> 3
		if diff >= step:
			nibble |= 4
			diff -= step
			delta += step
		step >>= 1
		if diff >= step:
			nibble |= 2
			diff -= step
			delta += step
		step >>= 1
		if diff >= step:
			nibble |= 1
			delta += step

		if (nibble & 8) != 0:
			predictor -= delta
		else:
			predictor += delta
		predictor = clampi(predictor, -32768, 32767)
		step_index = clampi(step_index + int(INDEX_TABLE[nibble]), 0, 88)

		if not has_low:
			low_nibble = nibble & 0x0F
			has_low = true
		else:
			out[byte_idx] = low_nibble | ((nibble & 0x0F) << 4)
			byte_idx += 1
			has_low = false

	if has_low:
		out[byte_idx] = low_nibble

	return out


static func decode_ima_adpcm(packet: PackedByteArray) -> Dictionary:
	if packet.size() < HEADER_SIZE + 1 or packet[0] != VOICE_MAGIC:
		return {"ok": false}

	var peer_id := int(packet.decode_u16(1))
	var seq := int(packet.decode_u16(3))
	var flags := int(packet[5])
	var predictor := int(packet.decode_s16(6))
	var step_index := clampi(int(packet[8]), 0, 88)

	var payload_bytes := packet.size() - HEADER_SIZE
	var sample_count := payload_bytes * 2
	var samples := PackedFloat32Array()
	samples.resize(sample_count)

	var s_idx := 0
	var energy_acc := 0.0
	for b_i in range(HEADER_SIZE, packet.size()):
		var packed := int(packet[b_i])
		for half in range(2):
			var nibble: int = (packed & 0x0F) if half == 0 else ((packed >> 4) & 0x0F)
			var step: int = STEP_TABLE[step_index]
			var delta := step >> 3
			if (nibble & 4) != 0:
				delta += step
			if (nibble & 2) != 0:
				delta += step >> 1
			if (nibble & 1) != 0:
				delta += step >> 2

			if (nibble & 8) != 0:
				predictor -= delta
			else:
				predictor += delta
			predictor = clampi(predictor, -32768, 32767)
			step_index = clampi(step_index + int(INDEX_TABLE[nibble]), 0, 88)

			var f_val := float(predictor) / 32768.0
			samples[s_idx] = f_val
			energy_acc += f_val * f_val
			s_idx += 1

	var rms := clampf(sqrt(energy_acc / float(maxi(1, sample_count))), 0.0, 1.0)
	return {
		"ok": true,
		"peer_id": peer_id,
		"seq": seq,
		"flags": flags,
		"samples": samples,
		"rms": rms,
	}
