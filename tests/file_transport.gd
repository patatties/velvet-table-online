extends "res://game/update_transport.gd"
## Nep-transport voor tests: urls worden uit een woordenboek beantwoord (tekst of bestandspad). Raakt geen netwerk.

var routes: Dictionary = {}      # url -> {"text": String} , {"file": pad}, {"offline": true} of {"status": 403, "retry_s": 90}
var requested: Array = []

func get_text(url: String, _timeout_s: float) -> Dictionary:
	requested.append(url)
	var r = routes.get(url)
	if r == null:
		return {"ok": false, "code": 404, "body": "", "error": "HTTP 404"}
	if r.has("status"):
		return {"ok": false, "code": r["status"], "body": "", "error": "HTTP %d" % r["status"], "retry_s": r.get("retry_s", 0)}
	if r.has("offline"):
		return {"ok": false, "code": 0, "body": "", "error": "time-out bij verbinden"}
	if r.has("text"):
		return {"ok": true, "code": 200, "body": r["text"], "error": ""}
	return {"ok": true, "code": 200, "body": FileAccess.get_file_as_string(r["file"]), "error": ""}

func download(url: String, dest: String, _timeout_s: float, _max_bytes: int) -> Dictionary:
	requested.append(url)
	var r = routes.get(url)
	if r == null or not r.has("file"):
		return {"ok": false, "code": 404, "error": "HTTP 404"}
	var ok := DirAccess.copy_absolute(r["file"], dest) == OK
	bytes_total = FileAccess.get_file_as_bytes(dest).size() if ok else 0
	bytes_done = bytes_total
	return {"ok": ok, "code": 200, "error": ""}
