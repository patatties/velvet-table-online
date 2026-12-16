extends RefCounted
## Uitgestelde aanroepen die bij een node horen. Verdwijnt de node (Leave table, Play Again), dan gebeurt er niets meer.
##
## Niet doen: `get_tree().create_timer(s).timeout.connect(func(): ...)`. Zo'n timer hoort bij het spel en niet bij de tafel.
## Godot verbreekt de verbinding alleen als de lambda `self` gebruikt; anders gaat hij na het vertrek gewoon af, met
## vrijgegeven nodes in zijn variabelen. Een release-exe controleert dat niet en crasht (0xC0000005 in v0.5.0 t/m v0.5.2).
## Ook `Callable.is_valid()` helpt dan niet: bij een lambda van een vrijgegeven object leest dat zelf vrijgegeven geheugen.

## Roept `fn` na `secs` seconden (speltijd) aan, zolang `owner` in de boom staat. `owner` is de node waar de lambda in
## staat, of een node die minstens zo vroeg verdwijnt.
static func run(owner: Node, secs: float, fn: Callable) -> void:
	var t := owner.create_tween()      # een tween van een node stopt en verdwijnt met die node
	t.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	t.tween_callback(fn).set_delay(maxf(secs, 0.0))
