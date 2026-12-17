extends "update_transport.gd"
## HTTP(S)-transport met HTTPClient. Volgt redirects (GitHub-assets lopen via een redirect), maar praat alleen over
## https en alleen met hosts van GitHub, ook na een redirect. Gewone http mag alleen naar localhost (tests), en van
## https naar localhost springen mag niet.

const MAX_REDIRECTS := 6
const USER_AGENT := "VelvetTable-Updater"

static func parse_url(url: String) -> Dictionary:
	var tls := url.begins_with("https://")
	if not tls and not url.begins_with("http://"):
		return {}
	var rest := url.substr(8 if tls else 7)
	var slash := rest.find("/")
	var hostport := rest if slash < 0 else rest.substr(0, slash)
	var path := "/" if slash < 0 else rest.substr(slash)
	var host := hostport
	var port := 443 if tls else 80
	var colon := hostport.rfind(":")
	if colon > 0:
		host = hostport.substr(0, colon)
		port = int(hostport.substr(colon + 1))
	if host == "":
		return {}
	return {"tls": tls, "host": host, "port": port, "path": path}

static func is_local_host(host: String) -> bool:
	return host == "127.0.0.1" or host == "localhost" or host == "::1"

## Hoort deze host bij GitHub? Pakketten en checksums.txt komen via een redirect van *.githubusercontent.com.
static func is_github_host(host: String) -> bool:
	var h := host.to_lower()
	for c in h:
		if not "abcdefghijklmnopqrstuvwxyz0123456789.-".contains(c):
			return false
	return h == "github.com" or h == "api.github.com" or h.ends_with(".githubusercontent.com")

## Waarom `to` niet bezocht mag worden, "" = mag. `from` is het vorige adres bij een redirect, anders {}.
static func refuse_reason(to: Dictionary, from := {}) -> String:
	if to.is_empty():
		return "ongeldige url"
	if is_local_host(to["host"]):
		return "redirect naar localhost geweigerd" if not from.is_empty() and not is_local_host(from["host"]) else ""
	if not to["tls"]:
		return "alleen https toegestaan"
	if not is_github_host(to["host"]):
		return "host niet toegestaan: %s" % to["host"]
	return ""

## Seconden tot een volgend verzoek mag, volgens het antwoord (Retry-After, of de limiet-headers van de GitHub-API);
## 0 = onbekend. `now` = unix-tijd.
static func retry_seconds(headers: Dictionary, now: int) -> int:
	var h := {}
	for k in headers:
		h[str(k).to_lower()] = str(headers[k]).strip_edges()
	var s := 0
	if str(h.get("retry-after", "")).is_valid_int():
		s = int(h["retry-after"])
	elif h.get("x-ratelimit-remaining", "") == "0" and str(h.get("x-ratelimit-reset", "")).is_valid_int():
		s = int(h["x-ratelimit-reset"]) - now
	return s if s > 0 and s <= 86400 else 0

static func resolve_location(base: Dictionary, loc: String) -> String:
	if loc.begins_with("http://") or loc.begins_with("https://"):
		return loc
	var scheme := "https" if base["tls"] else "http"
	var hp := "%s://%s:%d" % [scheme, base["host"], base["port"]]
	if loc.begins_with("/"):
		return hp + loc
	var dir := str(base["path"]).get_base_dir()
	return hp + dir.path_join(loc)

func get_text(url: String, timeout_s: float) -> Dictionary:
	var r := _fetch(url, timeout_s, "", 1 << 20, true)
	return {"ok": r["ok"], "code": r["code"], "body": r.get("body", ""), "error": r["error"], "retry_s": r.get("retry_s", 0)}

func download(url: String, dest: String, timeout_s: float, max_bytes: int) -> Dictionary:
	var r := _fetch(url, timeout_s, dest, max_bytes, false)
	return {"ok": r["ok"], "code": r["code"], "error": r["error"], "retry_s": r.get("retry_s", 0)}

func _fetch(url: String, timeout_s: float, dest: String, max_bytes: int, as_text: bool) -> Dictionary:
	var cur := url
	var from := {}
	var redirects := 0
	# Voor een download is timeout_s een "geen data"-limiet die bij elk blokje verlengd wordt.
	var deadline := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while true:
		var p := parse_url(cur)
		var no := refuse_reason(p, from)
		if no != "":
			return _fail(0, no)
		var client := HTTPClient.new()
		var err := client.connect_to_host(p["host"], p["port"], TLSOptions.client() if p["tls"] else null)
		if err != OK:
			return _fail(0, "verbinden mislukt (%d)" % err)
		while client.get_status() in [HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_RESOLVING]:
			if cancelled or Time.get_ticks_msec() > deadline:
				return _fail(0, "time-out bij verbinden" if not cancelled else "geannuleerd")
			client.poll()
			OS.delay_msec(5)
		if client.get_status() != HTTPClient.STATUS_CONNECTED:
			return _fail(0, "verbinding mislukt (status %d)" % client.get_status())
		var headers := ["User-Agent: %s" % USER_AGENT, "Accept: %s" % ("application/vnd.github+json" if as_text else "application/octet-stream"), "Accept-Encoding: identity"]
		err = client.request(HTTPClient.METHOD_GET, p["path"], headers)
		if err != OK:
			return _fail(0, "verzoek mislukt (%d)" % err)
		while client.get_status() == HTTPClient.STATUS_REQUESTING:
			if cancelled or Time.get_ticks_msec() > deadline:
				return _fail(0, "time-out bij verzoek" if not cancelled else "geannuleerd")
			client.poll()
			OS.delay_msec(5)
		if not client.has_response():
			return _fail(0, "geen antwoord")
		var code := client.get_response_code()
		var rh := client.get_response_headers_as_dictionary()
		if code in [301, 302, 303, 307, 308]:
			var loc := ""
			for k in rh:
				if str(k).to_lower() == "location":
					loc = str(rh[k])
			redirects += 1
			if loc == "" or redirects > MAX_REDIRECTS:
				return _fail(code, "te veel of lege redirect")
			cur = resolve_location(p, loc)
			from = p
			client.close()
			continue
		if code != 200:
			client.close()
			var e := _fail(code, "HTTP %d" % code)
			if code in [403, 429]:
				e["retry_s"] = retry_seconds(rh, int(Time.get_unix_time_from_system()))
			return e
		var f: FileAccess = null
		if dest != "":
			f = FileAccess.open(dest, FileAccess.WRITE)
			if f == null:
				return _fail(code, "kan %s niet schrijven" % dest)
		var body := PackedByteArray()
		var total := 0
		if dest != "":
			bytes_done = 0
			bytes_total = maxi(client.get_response_body_length(), 0)
		while client.get_status() == HTTPClient.STATUS_BODY:
			if cancelled:
				return _fail(code, "geannuleerd")
			if Time.get_ticks_msec() > deadline:
				return _fail(code, "time-out tijdens ontvangen")
			client.poll()
			var chunk := client.read_response_body_chunk()
			if chunk.size() == 0:
				OS.delay_msec(2)
				continue
			total += chunk.size()
			if dest != "":
				bytes_done = total
			if total > max_bytes:
				return _fail(code, "antwoord te groot")
			deadline = Time.get_ticks_msec() + int(timeout_s * 1000.0) if dest != "" else deadline
			if f != null:
				f.store_buffer(chunk)
			else:
				body.append_array(chunk)
		if f != null:
			f.close()
		if client.get_status() != HTTPClient.STATUS_DISCONNECTED and client.get_status() != HTTPClient.STATUS_CONNECTED:
			return _fail(code, "verbinding verbroken (status %d)" % client.get_status())
		return {"ok": true, "code": code, "error": "", "body": body.get_string_from_utf8() if as_text else ""}
	return _fail(0, "onbereikbaar")

func _fail(code: int, msg: String) -> Dictionary:
	return {"ok": false, "code": code, "error": msg, "body": "", "retry_s": 0}
