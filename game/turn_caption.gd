extends RefCounted
## Wie er volgens het scherm aan de beurt is ("Malik to act" / "Your turn"). Puur gedrag, zodat het te testen is.
## De tekst staat er alleen zolang die speler nog moet handelen: zodra zijn beurt eindigt (hij heeft gehandeld), of de
## hand voorbij is, is hij leeg. Zo blijft er geen "Bruno to act" staan terwijl Bruno net ingezet heeft en de dealer of
## de volgende speler nog even moet wachten.

var seat := -1
var human := false

func started(s: int, is_human: bool) -> void:
	seat = s
	human = is_human

## De beurt van `s` is voorbij. Een late melding over een eerdere speler laat de huidige beurt ongemoeid.
func ended(s: int) -> void:
	if s == seat:
		seat = -1
		human = false

func clear() -> void:
	seat = -1
	human = false

## `name_of`: stoel -> naam.
func text(name_of: Callable) -> String:
	if seat < 0:
		return ""
	if human:
		return TranslationServer.translate("Your turn")
	return TranslationServer.translate("%s to act") % name_of.call(seat)
