## NK-10 ledger fixture: the shapes instrument.py must wrap. Not part of the app.
extends RefCounted

var trace: Array[String] = []


## Doc comment above the tick root; default argument and typed return.
func root(count: int, scale := 2.0) -> float:
	var total := 0.0
	for i in count:
		total += child(i,
				scale)
	busy(200)
	untyped_nothing()
	return total + float(static_child(count))


func child(value: int,
		scale: float = 1.0) -> float: # multi-line signature with a trailing comment
	busy(100)
	leaf()
	return value * scale


@warning_ignore("unused_parameter")
func leaf(unused := "x(,)") -> void:
	busy(50)
	trace.append("leaf")


static func static_child(value: int, label: String = "a,b)") -> int:
	busy_static(30)
	return value + label.length()


func untyped_nothing():
	busy(10)


func untyped_value(x):
	return x * 2


func threaded() -> int:
	busy(20)
	return 7


func busy(usec: int) -> void:
	var end := Time.get_ticks_usec() + usec
	while Time.get_ticks_usec() < end:
		pass


static func busy_static(usec: int) -> void:
	var end := Time.get_ticks_usec() + usec
	while Time.get_ticks_usec() < end:
		pass
