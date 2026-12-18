extends RefCounted
## Accessoires voor bots: per vaste tegenstander een paar dingen die bij hem of haar passen, en niet elke avond alles.

const Items = preload("res://game/store/item_catalog.gd")
const DressCode = preload("res://game/store/dresscode.gd")
const Settings = preload("res://game/settings.gd")

const STYLE := {
	"Marlène": ["ear_pearl", "necklace_pearls"], "Victor": ["watch_steel", "guard_coin"], "Isa": ["ear_hoops", "bracelet_bangle"],
	"Bruno": ["hat_visor", "guard_stone"], "Dolores": ["ear_emerald", "ring_emerald"], "Casper": ["hat_fedora", "gloves_black"],
	"Yara": ["bracelet_tennis", "ring_band"], "Kenji": ["shades_classic", "watch_steel"], "Charlotte": ["ear_pearl", "brooch_laurel"],
	"Malik": ["watch_gold", "ring_signet"], "Elena": ["glasses_browline", "ring_solitaire"], "Henri": ["watch_dress", "guard_anchor"],
}
const CHANCE := 0.55

## Geeft `app` (een preset) per stuk met kans CHANCE zijn spullen. Wat hij al draagt blijft.
## `stage_id` leeg = de laatst gekozen locatie (Settings.last_stage): daar hoort de dresscode bij (review VT-139).
static func dress(app, rng: RandomNumberGenerator, stage_id := ""):
	app = DressCode.apply(app, rng, stage_id if stage_id != "" else Settings.last_stage)
	for id in STYLE.get(app.name, []):
		var it: Dictionary = Items.by_id(id)
		if rng.randf() < CHANCE and not it.is_empty() and app.extra(it["kind"]) == 0:
			app.set_extra(it["kind"], it["n"])
	return app
