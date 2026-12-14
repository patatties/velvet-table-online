extends RefCounted
## Basisklasse voor tests: eenvoudige asserties.

var failures: Array = []
var assertions := 0

func assert_true(cond: bool, msg := "") -> void:
	assertions += 1
	if not cond:
		failures.append("verwacht true. " + msg)

func assert_eq(actual, expected, msg := "") -> void:
	assertions += 1
	if actual != expected:
		failures.append("verwacht %s, kreeg %s. %s" % [str(expected), str(actual), msg])

func assert_gt(a, b, msg := "") -> void:
	assertions += 1
	if not (a > b):
		failures.append("verwacht %s > %s. %s" % [str(a), str(b), msg])
