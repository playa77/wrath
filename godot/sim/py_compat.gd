# Version: 0.2.0 | 2026-12-31
## Python-semantics compatibility helpers for the Godot engine port.
## Each static function reproduces exactly the CPython behavior that the
## original engine (src/cradle/engine/) relies on, wherever GDScript's
## native operators differ. Nothing here touches the scene tree.
class_name PyCompat
extends RefCounted


## Python true division: int/int promotes to float and never truncates.
static func py_div(a: int, b: int) -> float:
	return float(a) / float(b)


## Python floor division: rounds toward -infinity. GDScript's `/` truncates
## toward zero, so it differs exactly when the signs differ and the
## division is inexact — decrement the truncated quotient in that case.
static func py_floor_div(a: int, b: int) -> int:
	@warning_ignore("integer_division")
	var q: int = a / b
	if (a % b != 0) and ((a < 0) != (b < 0)):
		q -= 1
	return q


## Python round(): exact .5 ties go to the even neighbor. Both CPython and
## this port decide on the stored binary value, so a "tie" means the
## fractional part is exactly 0.5. Note GDScript % keeps the dividend's
## sign, so odd negative floors (e.g. -3 % 2 == -1) correctly fail == 0.
static func banker_round(x: float) -> int:
	var f := floorf(x)
	var d := x - f
	if d > 0.5:
		return int(f) + 1
	if d < 0.5:
		return int(f)
	return int(f) if (int(f) % 2 == 0) else int(f) + 1


## Python tuple `<`: lexicographic — the first differing element decides,
## and a proper prefix compares less. Elements are assumed to share a type
## at each index (ints and Strings compare naturally within a type).
static func cmp_tuples(a: Array, b: Array) -> bool:
	var n := mini(a.size(), b.size())
	for i in n:
		if a[i] < b[i]:
			return true
		if b[i] < a[i]:
			return false
	return a.size() < b.size()


## Port of the engine's dice-string parse (combat.py dice_string:
## re.match(r"(\d+)d(\d+)", value)): anchored at the start with greedy
## digit runs, so trailing content after the matched "NdM" is ignored and
## any leading junk fails. Malformed specs return the ["ERR", spec]
## sentinel; the n >= 1 / d >= 1 check happens at roll time in the dice
## roller, exactly as in Python (rng.dice raises, the parser does not).
## Digits are ASCII like every spec in the game data — Python's \d would
## also take Unicode digits, which no data file uses.
static func parse_dice(spec: String) -> Array:
	var i := 0
	while i < spec.length() and spec[i] >= "0" and spec[i] <= "9":
		i += 1
	if i == 0 or i >= spec.length() or spec[i] != "d":
		return ["ERR", spec]
	var j := i + 1
	while j < spec.length() and spec[j] >= "0" and spec[j] <= "9":
		j += 1
	if j == i + 1:
		return ["ERR", spec]
	return [int(spec.substr(0, i)), int(spec.substr(i + 1, j - i - 1))]


## Python int.bit_length(): bits needed for the absolute value; 0 -> 0.
static func bit_length(n: int) -> int:
	if n < 0:
		n = -n
	var bits := 0
	while n > 0:
		n >>= 1
		bits += 1
	return bits
