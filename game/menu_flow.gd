extends RefCounted
## Het spelmenu (Esc of menu-icoon) en het sluiten van het venster. Puur gedrag (geen scene), zodat elke route te testen is.
##
##   CLOSED    gewoon spelen
##   MENU      spelmenu over de tafel: Resume (standaard), Settings, Leave table
##   SETTINGS  instellingen tijdens het potje; je blijft aan tafel
##   CONFIRM   "Leave table?" met Keep playing als standaard. Alleen hier kun je echt vertrekken.
##
## Esc gaat altijd een stap terug richting het spel, nooit richting vertrek. Enter of spatie activeert alleen de knop met
## focus: Resume in het menu, Keep playing in de bevestiging (de knop Leave table in de bevestiging is niet met het
## toetsenbord te kiezen). Na "Session over" (eindscherm) gaat Esc of het menu-icoon meteen naar het hoofdmenu.
## Het venster sluiten (kruisje, Alt+F4) vraagt tijdens een potje eerst om bevestiging; de tweede keer sluit het spel.

enum State { CLOSED, MENU, SETTINGS, CONFIRM }
enum Out { NONE, SHOW_MENU, HIDE_MENU, SHOW_SETTINGS, SHOW_CONFIRM, LEAVE, QUIT }

var state := State.CLOSED
var confirm_from_close := false      # de bevestiging kwam van het sluiten van het venster (dan is er geen menu om naar terug te gaan)

func is_open() -> bool:
	return state != State.CLOSED

## Esc.
func escape(session_over: bool) -> int:
	match state:
		State.CLOSED:
			return _open(session_over)
		State.MENU:
			state = State.CLOSED
			return Out.HIDE_MENU
		State.SETTINGS:
			state = State.MENU
			return Out.SHOW_MENU
		State.CONFIRM:
			if confirm_from_close:
				confirm_from_close = false
				state = State.CLOSED
				return Out.HIDE_MENU
			state = State.MENU
			return Out.SHOW_MENU
	return Out.NONE

## Menu-icoon: opent het menu, of sluit het weer.
func menu_icon(session_over: bool) -> int:
	if state == State.CLOSED:
		return _open(session_over)
	return escape(session_over)

func _open(session_over: bool) -> int:
	if session_over:
		return Out.LEAVE
	state = State.MENU
	return Out.SHOW_MENU

func choose_resume() -> int:
	if state != State.MENU:
		return Out.NONE
	state = State.CLOSED
	return Out.HIDE_MENU

func choose_settings() -> int:
	if state != State.MENU:
		return Out.NONE
	state = State.SETTINGS
	return Out.SHOW_SETTINGS

func choose_leave() -> int:
	if state != State.MENU:
		return Out.NONE
	state = State.CONFIRM
	confirm_from_close = false
	return Out.SHOW_CONFIRM

## Terug uit de instellingen naar het menu (knop "Back").
func settings_back() -> int:
	if state != State.SETTINGS:
		return Out.NONE
	state = State.MENU
	return Out.SHOW_MENU

## Keuze in de bevestiging: true = echt vertrekken, false = Keep playing.
func confirm(leave: bool) -> int:
	if state != State.CONFIRM:
		return Out.NONE
	confirm_from_close = false
	if leave:
		state = State.CLOSED
		return Out.LEAVE
	state = State.CLOSED
	return Out.HIDE_MENU

## Sluitverzoek van het venster (kruisje, Alt+F4). Na "Session over" of buiten een potje meteen sluiten; anders eerst de
## bevestiging, en een tweede sluitverzoek terwijl die open staat sluit echt.
func close_request(session_over: bool) -> int:
	if session_over:
		return Out.QUIT
	if state == State.CONFIRM:
		return Out.QUIT
	state = State.CONFIRM
	confirm_from_close = true
	return Out.SHOW_CONFIRM

## Enter of spatie: activeert de knop met focus. Dat is altijd de veilige standaard (Resume, Back, Keep playing); de knop
## Leave table in de bevestiging is niet met het toetsenbord te kiezen. Dus nooit vertrekken met Enter of spatie.
func accept_default() -> int:
	match state:
		State.MENU:
			return choose_resume()
		State.SETTINGS:
			return settings_back()
		State.CONFIRM:
			return confirm(false)
	return Out.NONE

## Naam van de knop die in deze stand de focus krijgt.
static func default_button(s: int) -> String:
	match s:
		State.MENU:
			return "resume"
		State.SETTINGS:
			return "back"
		State.CONFIRM:
			return "keep"
	return ""
