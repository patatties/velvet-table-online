extends RefCounted
## Transport voor de updater: synchroon (draait in een achtergrond-thread) en vervangbaar in tests.
## Deze basisklasse doet niets; HttpTransport is de echte implementatie.

var cancelled := false
## Voortgang van de lopende download (voor een voortgangsbalk); het transport werkt dit bij.
var bytes_done := 0
var bytes_total := 0   # 0 = onbekend

## -> {ok: bool, code: int, body: String, error: String}
func get_text(_url: String, _timeout_s: float) -> Dictionary:
	return {"ok": false, "code": 0, "body": "", "error": "niet geimplementeerd"}

## Schrijft de download naar dest. -> {ok: bool, code: int, error: String}
func download(_url: String, _dest: String, _timeout_s: float, _max_bytes: int) -> Dictionary:
	return {"ok": false, "code": 0, "error": "niet geimplementeerd"}
