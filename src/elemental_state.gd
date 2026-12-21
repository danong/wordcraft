extends RefCounted

const REACTIONS := {
	"fire/water": "steam", "fire/ice": "melt", "fire/lightning": "overload",
	"fire/nature": "wildfire", "ice/water": "freeze", "lightning/water": "conduct",
	"nature/water": "growth", "earth/water": "mud", "earth/wind": "dust",
	"earth/physical": "fracture",
}
const PERSISTENCE := {"water": 1.5, "earth": 1.5, "nature": 1.5, "wind": 0.5, "lightning": 0.5}

var element := ""
var gauge := 0.0
var duration_scale := 1.0
var freeze_left := 0.0

func tick(delta: float) -> void:
	freeze_left = maxf(0.0, freeze_left - delta)
	_consume(delta / (duration_scale * float(PERSISTENCE.get(element, 1.0))))

func _consume(units: float) -> void:
	gauge = maxf(0.0, gauge - units)
	if gauge < 0.000001:
		element = ""
		gauge = 0.0

func apply(incoming: String, affinity: float) -> String:
	if incoming == "physical":
		if freeze_left > 0.0:
			freeze_left = 0.0
			return "shatter"
		if element != "earth":
			return ""
	if element == incoming:
		gauge = maxf(gauge, affinity)
		return ""
	if element != "":
		var pair := [element, incoming]
		pair.sort()
		var reaction: String = REACTIONS.get("/".join(pair), "")
		if reaction == "" and "wind" in pair:
			reaction = "swirl"
		if reaction != "":
			_consume(maxf(1.0, affinity))
			if reaction == "freeze":
				freeze_left = 0.85
			return reaction
	element = incoming
	gauge = affinity
	return ""
