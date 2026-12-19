extends SceneTree
## Driver voor test_pkr_env: controleert in een schone processtart de standaardstage (terrace) en het
## terugvallen op terrace bij een onbekende/lege id. Drukt "PKR ENV DEFAULT OK" bij succes.

const Stages = preload("res://game/stages.gd")
const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")

func _initialize() -> void:
	var ok := true
	if Session.stage_id != "terrace":
		print("FOUT Session.stage_id = ", Session.stage_id)
		ok = false
	if Settings.last_stage != "terrace":
		print("FOUT Settings.last_stage = ", Settings.last_stage)
		ok = false
	if Stages.resolve("") != "terrace" or Stages.resolve("bestaat-niet") != "terrace":
		print("FOUT resolve-terugval")
		ok = false
	if Stages.ids()[0] != "terrace" or Stages.title("terrace") != "Seaside Terrace":
		print("FOUT stage-registratie")
		ok = false
	if ok:
		print("PKR ENV DEFAULT OK")
	quit(0 if ok else 1)
