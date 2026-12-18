extends RefCounted
## Indeling en schaal van de tafel-HUD. Puur rekenwerk (geen nodes), zodat het te testen is.
##
## De HUD ontwerpt in een virtueel 1920x1080-vlak (bij 16:9) en schaalt dat met de viewporthoogte:
##   - 720p  -> factor 0.67 (kleine, goedkope letters, niets te groot)
##   - 1080p -> factor 1.00
##   - 1440p -> factor 1.33
## Zo blijft de HUD op elke resolutie even tenger ten opzichte van het spelbeeld, en nooit groter dan nodig.
## Alle panelen houden minstens SAFE_MARGIN van de rand van het veilige HUD-vlak (en dus van het scherm).

const UiTheme = preload("ui_theme.gd")

const BASE_H := 1080.0
const SAFE_MARGIN := 18.0      # ontwerp-marge in virtuele pixels (>= 12 px fysiek, ook op 720p)
const MIN_SCALE := 0.5
const MAX_SCALE := 2.2
## Vaste veilige zones in het virtuele 1920x1080-vlak (16:9). Moderne breedtes (21:9, 32:9) houden
## dezelfde hoeken aan binnen het veilige vlak van UiTheme.safe_rect.
const ZONE_TOP := 18.0
const ZONE_SIDE := 18.0

static func scale_for(viewport_h: float) -> float:
	return clampf(viewport_h / BASE_H, MIN_SCALE, MAX_SCALE)

## Virtuele ontwerpmaat (1920x1080 bij 16:9) voor een fysieke/logische viewportmaat.
static func virtual_size(vp: Vector2) -> Vector2:
	var s := scale_for(vp.y)
	return vp / maxf(s, 0.01)

## Veilig HUD-vlak in virtuele ontwerp-coördinaten (gecentreerd, begrensd door hud_width-instelling).
static func safe_rect(vp: Vector2) -> Rect2:
	return UiTheme.safe_rect(virtual_size(vp))

## Ligt een rechthoek volledig binnen het veilige vlak met minstens `margin` aan elke kant?
static func inside(rect: Rect2, vp: Vector2, margin := 12.0) -> bool:
	var r := safe_rect(vp).grow(-margin)
	return r.encloses(rect)

## Hebben twee zones overlap (met een kleine marge)? Voor de layouttest (D97).
static func overlaps(a: Rect2, b: Rect2, gap := 0.0) -> bool:
	return a.grow(gap).intersects(b)

## Eén paneelstijl voor de hele tafel-HUD: donker glas, dunne gouden hairline, vaste radius en padding (A30).
static func panel_style(alpha := 0.86, pad_x := 12, pad_y := 8) -> StyleBoxFlat:
	var sb := UiTheme.glow_box(Color(0.016, 0.038, 0.031, alpha), Color(UiTheme.GOLD_DIM, 0.55), Color(0, 0, 0, 0.38), 10, 1, 12, 0)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.shadow_size = 10
	sb.shadow_color = Color(0, 0, 0, 0.38)
	sb.anti_aliasing = true
	return sb

## Knoppen in de HUD krijgen één duidelijke gouden focusring (D89), ook als ze een eigen stijl hebben.
static func focus_box() -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.bg_color = Color(0, 0, 0, 0)
	f.border_color = UiTheme.GOLD_BRIGHT
	f.set_border_width_all(2)
	f.set_corner_radius_all(10)
	f.set_expand_margin_all(2.0)
	f.anti_aliasing = true
	f.draw_center = false
	return f

## Moet de cursor verstopt zijn? Na 2 s geen muisbeweging/klik tijdens het spel (D90).
static func cursor_should_hide(idle_secs: float, playing: bool) -> bool:
	return playing and idle_secs >= 2.0

## R2-017: uitleg bij Call met dezelfde waarden als de potbalk: het bedrag dat je bijlegt, de pot NU en de pot NA de klik.
## "Call 10 · Pot 35 → 45" (nooit "into a pot of 45" dat het totaal na de call als huidige pot presenteert).
static func call_explain(call_amt: int, pot_before: int, fmt: Callable, can_check := false, pot_after := -1) -> String:
	if can_check or call_amt <= 0:
		return TranslationServer.translate("Check")
	var after: int = pot_after if pot_after >= 0 else pot_before + call_amt
	return TranslationServer.translate("Call %s · Pot %s → %s") % [fmt.call(call_amt), fmt.call(pot_before), fmt.call(after)]

## R2-021/R2-022: voor-actie-labels met eigen taal per situatie. Leeg = deze combinatie is in deze situatie gelijk aan
## een andere en hoort niet getoond te worden. Toestanden: 1 Check/Fold, 2 Check, 3 Call any, 4 Fold to any bet.
const PRE_CHECK_FOLD := 1
const PRE_CHECK := 2
const PRE_CALL_ANY := 3
const PRE_FOLD_ANY := 4

static func pre_label(mode: int, to_call: int, stack: int, fmt: Callable, limit := -1) -> String:
	var free: bool = to_call <= 0
	match mode:
		PRE_CHECK_FOLD:
			if free:
				return ""        # gratis: gelijk aan "Check"
			return TranslationServer.translate("Check, otherwise fold")
		PRE_CHECK:
			return TranslationServer.translate("Check") if free else ""
		PRE_CALL_ANY:
			if free:
				return ""        # gratis: gelijk aan "Check"
			var cap: int = limit if limit >= 0 else to_call
			if stack >= 0 and cap >= stack:
				return TranslationServer.translate("Call up to %s (all-in)") % fmt.call(stack)
			return TranslationServer.translate("Call up to %s") % fmt.call(cap)
		PRE_FOLD_ANY:
			if free:
				return TranslationServer.translate("Check, otherwise fold")
			return TranslationServer.translate("Fold to any bet (rest of hand)")
	return ""

## R2-024: totaal en meerkosten naast elkaar: "To 25 · 15 more".
static func bet_summary(to: int, already_in: int, fmt: Callable) -> String:
	var extra: int = maxi(0, to - already_in)
	return TranslationServer.translate("To %s · %s more") % [fmt.call(to), fmt.call(extra)]

## R2-026: een beurtindicatie en de knoppen beginnen tegelijk; de knoplaag hoort nooit gedimd te zijn.
static func turn_dim(_locked: bool) -> float:
	return 1.0

## R2-032: welke straatnaam hoort bij het aantal open bordkaarten? Zolang een straat nog niet compleet is maar de eerste
## kaart al zichtbaar, noemt de kop wat er gebeurt ("Dealing flop") in plaats van de vorige straat.
static func street_text(street_idx: int, open_now: int, complete: bool) -> String:
	var names: Array = ["Flop", "Turn", "River"]
	var dealing: Array = ["Dealing flop", "Dealing turn", "Dealing river"]
	if street_idx < 1 or street_idx > 3:
		return ""
	if complete:
		return TranslationServer.translate(str(names[street_idx - 1]))
	return TranslationServer.translate(str(dealing[street_idx - 1]))

## R2-041: eigen verandering in de uitslag, op één vaste plek: "You −45 · 945 left".
static func own_result_line(delta: int, stack_after: int, fmt: Callable) -> String:
	var sign := ("+" if delta > 0 else ("" if delta == 0 else "−"))
	var amt: String = fmt.call(absi(delta))
	return TranslationServer.translate("You %s%s · %s left") % [sign, amt, fmt.call(stack_after)]

## R2-040: groepeer een handnaam in de winnende delen ("Jacks ×2 · Sevens ×2 · Ace kicker") zodat paren en kicker
## rustiger te lezen zijn dan één lange regel.
static func hand_groups(desc: String) -> String:
	if desc == "":
		return ""
	var s := desc
	var kicker := ""
	var last := s.rfind(",")
	if last >= 0 and s.substr(last).to_lower().contains("kicker"):
		kicker = s.substr(last + 1).strip_edges()
		s = s.substr(0, last).strip_edges()
	var ci := s.find(",")
	var head := ""
	var rest := s
	if ci >= 0:
		head = s.substr(0, ci).strip_edges()
		rest = s.substr(ci + 1).strip_edges()
	var out: Array = []
	if head != "" and rest != "":
		var lower := head.to_lower()
		var mult := 0
		if lower.contains("pair"):
			mult = 2
		elif lower.contains("three") or lower.contains("trips"):
			mult = 3
		elif lower.contains("four"):
			mult = 4
		if mult > 0:
			for p in rest.split(" and "):
				var nm := String(p).strip_edges()
				if nm != "":
					out.append("%s ×%d" % [nm, mult])
		else:
			out.append(rest)
	else:
		out.append(s)
	if kicker != "":
		out.append(kicker)
	return " · ".join(out)

## R2-009: de linkermarge van een optioneel paneel (het log) hangt aan de echte vensterbreedte, niet aan het
## 16:9-veilige vlak in het midden. Op 16:9 is dat gewoon SAFE_MARGIN; op ultrawide schuift het log naar de rand.
static func window_side_x(vp: Vector2, margin := SAFE_MARGIN) -> float:
	var safe := safe_rect(vp)
	return -safe.position.x + margin

## R2-002/R2-003/R2-004: schuif een paneel horizontaal (binnen `bounds`) naar de dichtstbijzijnde plek waar het geen
## obstakel raakt. Puur rekenwerk zodat de plaatsing te testen is: `want_x` is de voorkeursplek, `obstacles` zijn
## rechthoeken in dezelfde coördinaten als `bounds`. Alleen horizontaal schuiven houdt de HUD rustig.
static func clear_x(size: Vector2, want_x: float, y: float, obstacles: Array, bounds: Rect2, gap := 8.0) -> float:
	var lo := bounds.position.x
	var hi := maxf(lo, bounds.end.x - size.x)
	var x0 := clampf(want_x, lo, hi)
	var cands: Array = [x0]
	for o in obstacles:
		var r: Rect2 = o
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		if y + size.y + gap <= r.position.y or y >= r.end.y + gap:
			continue
		cands.append(r.position.x - size.x - gap)
		cands.append(r.end.x + gap)
	var best := x0
	var best_cost := INF
	for cx in cands:
		var x := clampf(float(cx), lo, hi)
		var rr := Rect2(x, y, size.x, size.y)
		var cost := 0.0
		for o in obstacles:
			cost += rr.grow(gap).intersection(o as Rect2).get_area()
		if cost < 0.5:
			return x
		var d := absf(x - x0)
		if cost < best_cost - 0.5 or (absf(cost - best_cost) <= 0.5 and d < absf(best - x0)):
			best_cost = cost
			best = x
	return best
