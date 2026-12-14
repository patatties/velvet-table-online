extends RefCounted
## RNG die Crypto gebruikt (voor echte spellen). Zelfde interface als RandomNumberGenerator.randi_range.

var _crypto := Crypto.new()

func randi_range(from: int, to: int) -> int:
	var span := to - from + 1
	if span <= 1:
		return from
	# rejection sampling op 32 bit, zonder modulo-bias
	var limit := (0x100000000 / span) * span
	while true:
		var b := _crypto.generate_random_bytes(4)
		var v := b[0] | (b[1] << 8) | (b[2] << 16) | (b[3] << 24)
		if v < limit:
			return from + v % span
	return from

func randf() -> float:
	return float(randi_range(0, 0xFFFFFF)) / float(0x1000000)
