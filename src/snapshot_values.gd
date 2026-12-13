extends RefCounted

# JSON numbers are decoded as doubles. Large integers use canonical decimal strings.
static func integer(value: Variant, minimum: int, maximum: int) -> bool:
	return number(value, minimum, maximum) and value == floorf(value)

static func number(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= minimum and value <= maximum

static func int64_string(value: Variant) -> bool:
	if not value is String or value.length() > 20:
		return false
	var negative: bool = value.begins_with("-")
	var digits: String = value.substr(1) if negative else value
	if not digits.is_valid_int() or digits.begins_with("-") or digits.begins_with("+"):
		return false
	if digits.begins_with("0"):
		return value == "0"
	var limit := "9223372036854775808" if negative else "9223372036854775807"
	return digits.length() < limit.length() or (digits.length() == limit.length() and digits <= limit)

static func letters(value: Variant, capacity: int, wildcards := false) -> bool:
	if not value is String or value.length() > capacity:
		return false
	for letter: String in value:
		if wildcards and letter == "?":
			continue
		if letter < "A" or letter > "Z":
			return false
	return true

static func cell(value: Variant, size: Vector2i) -> bool:
	return value is Array and value.size() == 2 \
		and integer(value[0], 0, size.x - 1) and integer(value[1], 0, size.y - 1)

# Godot's JSON number parser can round even full-precision decimal output.
static func encode_float(value: float) -> String:
	var bytes := PackedByteArray()
	bytes.resize(8)
	bytes.encode_double(0, value)
	return bytes.hex_encode()

static func decode_float(value: Variant) -> float:
	if not value is String or value.length() != 16:
		return NAN
	for digit: String in value:
		if not digit in "0123456789abcdef":
			return NAN
	return value.hex_decode().decode_double(0)
