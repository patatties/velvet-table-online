extends RefCounted
## Korte "ongevoeligheid" na een wissel van bediening: staat er na een klik op Bet ineens een ander paneel onder de muis,
## dan mag een tweede klik (dubbelklik) of toetsaanslag daar niets doen. Puur gedrag (de tijd wordt meegegeven).

const DEFAULT_MS := 600

var until_ms := 0

## Vanaf nu `dur_ms` lang geblokkeerd (een langere blokkade die al loopt blijft staan).
func arm(now_ms: int, dur_ms := DEFAULT_MS) -> void:
	until_ms = maxi(until_ms, now_ms + dur_ms)

func blocked(now_ms: int) -> bool:
	return now_ms < until_ms
