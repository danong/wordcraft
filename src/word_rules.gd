extends RefCounted

const POINTS := {
	"A": 1, "B": 3, "C": 3, "D": 2, "E": 1, "F": 4, "G": 2, "H": 4, "I": 1,
	"J": 8, "K": 5, "L": 1, "M": 3, "N": 1, "O": 1, "P": 3, "Q": 10, "R": 1,
	"S": 1, "T": 1, "U": 1, "V": 4, "W": 4, "X": 8, "Y": 4, "Z": 10,
}

static func normalize(raw: String) -> String:
	var word := raw.strip_edges()
	if word.length() < 3:
		return ""
	for index: int in word.length():
		var code := word.unicode_at(index)
		if not ((code >= 65 and code <= 90) or (code >= 97 and code <= 122)):
			return ""
	return word.to_upper()

static func score(raw: String) -> int:
	var total := 0
	for letter: String in normalize(raw):
		total += int(POINTS[letter])
	return total
