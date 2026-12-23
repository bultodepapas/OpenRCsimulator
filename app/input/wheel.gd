extends RefCounted
## Mouse-wheel travel of one wheel button event. Trackpads and high-resolution wheels send many events that each carry
## a fraction of a notch in `factor`; an ordinary wheel, or a platform that reports nothing, counts as one notch.


static func notches(event: InputEventMouseButton) -> float:
	return event.factor if event.factor > 0.0 else 1.0
