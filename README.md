# Velvet Table

Een realistisch 3D-pokerspel met speelgeld (geen echt geld), gebouwd in Godot 4.
Texas Hold'em tegen bots, via LAN en later online via Steam, met VR-ondersteuning (OpenXR) als doel.

Status: prototype in ontwikkeling.

## Starten

- Spelen: `godot --path .` (hoofdmenu: "Speel tegen bots", Instellingen, Afsluiten).
- Besturing aan tafel: knoppen of F (fold), C (check/call), R (bet/raise), A (all-in), Tab (camera), Esc (menu).
- Tests: `godot_console --headless --path . --script tests/run_tests.gd`
- Testmodus (na `--`): `--test --windowed --mute --no-input-capture --autoplay N [--bots K --stack S --seed N --fast --screenshot pad]`
- Instellingen en logs: `Documenten\My Games\Velvet Table\{config,logs}\`.
